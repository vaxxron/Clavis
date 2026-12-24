import 'dart:async';
import 'dart:io';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import '../models/ssh_host.dart';
import '../models/ssh_tunnel.dart';
import 'known_hosts_service.dart';
import 'storage_service.dart';

class ActiveTunnelInstance {
  final SshTunnel tunnel;
  final ServerSocket serverSocket;
  final SSHClient client;
  final bool ownsClient;
  final List<Socket> clientSockets = [];
  final List<SSHForwardChannel> forwardChannels = [];
  final List<void Function()> _cancelCallbacks = [];
  Future<void>? _stopFuture;

  ActiveTunnelInstance({
    required this.tunnel,
    required this.serverSocket,
    required this.client,
    required this.ownsClient,
  });

  void addCancelCallback(void Function() cb) => _cancelCallbacks.add(cb);

  void removeCancelCallback(void Function() cb) => _cancelCallbacks.remove(cb);

  Future<void> stop() {
    return _stopFuture ??= _doStop();
  }

  Future<void> _doStop() async {
    for (final cb in List.of(_cancelCallbacks)) {
      try {
        cb();
      } catch (_) {}
    }
    _cancelCallbacks.clear();

    try {
      await serverSocket.close();
    } catch (_) {}

    for (final s in List.of(clientSockets)) {
      try {
        s.destroy();
      } catch (_) {}
    }
    clientSockets.clear();

    for (final f in List.of(forwardChannels)) {
      try {
        f.sink.close();
      } catch (_) {}
    }
    forwardChannels.clear();

    if (ownsClient) {
      try {
        client.close();
      } catch (_) {}
    }
  }
}

class TunnelManager extends ChangeNotifier {
  static final TunnelManager instance = TunnelManager._();
  TunnelManager._();

  static const Duration _forwardTimeout = Duration(seconds: 10);
  static const int _maxConcurrentConnections = 64;

  final Map<String, ActiveTunnelInstance> _activeTunnels = {};
  final Map<String, ({Object token, String hostId, int localPort})> _pending = {};
  final Map<int, Future<void>> _closingByPort = {};

  bool isTunnelActive(String tunnelId) => _activeTunnels.containsKey(tunnelId);

  static String _validateRemoteHost(String raw) {
    final host = raw.trim();
    if (host.isEmpty) {
      throw ArgumentError('Удалённый хост не может быть пустым');
    }
    if (RegExp(r'[\s\x00-\x1F\x7F]').hasMatch(host)) {
      throw ArgumentError('Недопустимые символы в удалённом хосте');
    }
    return host;
  }

  Future<void> startTunnel(SshTunnel tunnel, {SSHClient? existingClient}) async {
    if (_activeTunnels.containsKey(tunnel.id) || _pending.containsKey(tunnel.id)) return;

    if (tunnel.localPort < 1 || tunnel.localPort > 65535) {
      throw ArgumentError('Локальный порт должен быть в диапазоне 1–65535');
    }
    if (tunnel.remotePort < 1 || tunnel.remotePort > 65535) {
      throw ArgumentError('Удаленный порт должен быть в диапазоне 1–65535');
    }
    final remoteHost = _validateRemoteHost(tunnel.remoteHost);

    if (_activeTunnels.values.any((t) => t.tunnel.localPort == tunnel.localPort) ||
        _pending.values.any((p) => p.localPort == tunnel.localPort)) {
      throw StateError('Локальный порт ${tunnel.localPort} уже занят другим туннелем');
    }

    final token = Object();
    _pending[tunnel.id] = (token: token, hostId: tunnel.hostId, localPort: tunnel.localPort);
    bool cancelled() => _pending[tunnel.id]?.token != token;
    try {
      final pendingClose = _closingByPort[tunnel.localPort];
      if (pendingClose != null) {
        await pendingClose;
        if (cancelled()) return;
      }

      // Load host info
      final hosts = await StorageService.loadHosts();
      if (cancelled()) return;
      final host = hosts.firstWhere(
        (h) => h.id == tunnel.hostId,
        orElse: () => throw Exception('Хост не найден в сохранённых'),
      );

      SSHClient? ownedClient;
      SSHSocket? ownedSocket;
      SSHClient client;
      bool ownsClient = false;

      if (existingClient != null) {
        client = existingClient;
      } else {
        try {
          ownedSocket = await SSHSocket.connect(
            host.host,
            host.port,
            timeout: const Duration(seconds: 10),
          );
          if (cancelled()) {
            ownedSocket.close();
            return;
          }
          final hasExplicitKey = host.authType == SshAuthType.privateKey &&
              host.privateKey != null &&
              host.privateKey!.isNotEmpty;
          ownedClient = SSHClient(
            ownedSocket,
            username: host.username,
            keepAliveInterval: const Duration(seconds: 15),
            onPasswordRequest: host.authType == SshAuthType.password &&
                    host.password != null &&
                    host.password!.isNotEmpty
                ? () => host.password!
                : null,
            onVerifyHostKey: (type, fingerprint) async {
              if (cancelled()) return false;
              final trusted = await KnownHostsService.verifyHostKey(
                host: host.host,
                port: host.port,
                type: type,
                fingerprint: fingerprint,
              );
              return trusted && !cancelled();
            },
            identities: hasExplicitKey
                ? SSHKeyPair.fromPem(host.privateKey!, host.passphrase)
                : null,
          );
          await ownedClient.authenticated.timeout(const Duration(seconds: 15));
          client = ownedClient;
          ownsClient = true;
        } catch (_) {
          try {
            ownedClient?.close();
          } catch (_) {}
          try {
            ownedSocket?.close();
          } catch (_) {}
          rethrow;
        }
      }

      // Check if cancelled while connecting
      if (cancelled()) {
        if (ownsClient) client.close();
        return;
      }

      ServerSocket server;
      try {
        server = await ServerSocket.bind(InternetAddress.loopbackIPv4, tunnel.localPort);
      } catch (e) {
        if (ownsClient) {
          client.close();
        }
        rethrow;
      }

      if (cancelled() || client.isClosed) {
        if (ownsClient) client.close();
        await server.close();
        if (client.isClosed && !cancelled()) {
          throw StateError('SSH-соединение закрыто до запуска туннеля');
        }
        return;
      }
      final activeInstance = ActiveTunnelInstance(
        tunnel: tunnel,
        serverSocket: server,
        client: client,
        ownsClient: ownsClient,
      );

      // Watch for client disconnect to automatically mark tunnel stopped
      client.done.then((_) {
        if (_activeTunnels[tunnel.id] == activeInstance) {
          stopTunnel(tunnel.id);
        }
      }).catchError((_) {
        if (_activeTunnels[tunnel.id] == activeInstance) {
          stopTunnel(tunnel.id);
        }
      });

      server.listen(
        (clientSocket) async {
          if (_activeTunnels[tunnel.id] != activeInstance ||
              activeInstance.clientSockets.length >= _maxConcurrentConnections) {
            try {
              clientSocket.destroy();
            } catch (_) {}
            return;
          }
          activeInstance.clientSockets.add(clientSocket);
          SSHForwardChannel? forward;
          try {
            forward = await client
                .forwardLocal(remoteHost, tunnel.remotePort)
                .timeout(_forwardTimeout);
            if (_activeTunnels[tunnel.id] != activeInstance) {
              activeInstance.clientSockets.remove(clientSocket);
              try {
                clientSocket.destroy();
              } catch (_) {}
              try {
                forward.sink.close();
              } catch (_) {}
              return;
            }
            activeInstance.forwardChannels.add(forward);

            bool cleaned = false;
            void cleanup() {
              if (cleaned) return;
              cleaned = true;
              activeInstance.removeCancelCallback(cleanup);
              try {
                clientSocket.destroy();
              } catch (_) {}
              try {
                forward?.sink.close();
              } catch (_) {}
              activeInstance.clientSockets.remove(clientSocket);
              activeInstance.forwardChannels.remove(forward);
            }

            activeInstance.addCancelCallback(cleanup);

            // addStream provides native pause/resume backpressure on both directions.
            final outPipe = clientSocket
                .addStream(forward.stream)
                .then((_) {}, onError: (_) {})
                .whenComplete(cleanup);
            final inPipe = forward.sink
                .addStream(clientSocket)
                .then((_) {}, onError: (_) {})
                .whenComplete(cleanup);
            await Future.wait([outPipe, inPipe]);
          } catch (err) {
            debugPrint('[TunnelManager] Forward failed: ${err.runtimeType}');
            activeInstance.clientSockets.remove(clientSocket);
            if (forward != null) {
              activeInstance.forwardChannels.remove(forward);
              try {
                forward.sink.close();
              } catch (_) {}
            }
            try {
              clientSocket.destroy();
            } catch (_) {}
          }
        },
        onError: (_) {
          if (_activeTunnels[tunnel.id] == activeInstance) stopTunnel(tunnel.id);
        },
        onDone: () {
          if (_activeTunnels[tunnel.id] == activeInstance) stopTunnel(tunnel.id);
        },
      );

      _activeTunnels[tunnel.id] = activeInstance;
      notifyListeners();
    } finally {
      if (!cancelled()) _pending.remove(tunnel.id);
    }
  }

  void _trackClosing(ActiveTunnelInstance active) {
    final port = active.tunnel.localPort;
    final stopFuture = active.stop();
    _closingByPort[port] = stopFuture;
    stopFuture.whenComplete(() {
      if (identical(_closingByPort[port], stopFuture)) {
        _closingByPort.remove(port);
      }
    });
  }

  void stopTunnel(String tunnelId) {
    final removedPending = _pending.remove(tunnelId) != null;
    final active = _activeTunnels.remove(tunnelId);
    if (active != null) {
      _trackClosing(active);
    }
    if (removedPending || active != null) {
      notifyListeners();
    }
  }

  void stopTunnelsForHost(String hostId) {
    final hadPending = _pending.values.any((entry) => entry.hostId == hostId);
    _pending.removeWhere((_, entry) => entry.hostId == hostId);
    final toStop = _activeTunnels.values
        .where((t) => t.tunnel.hostId == hostId)
        .map((t) => t.tunnel.id)
        .toList();
    for (final id in toStop) {
      stopTunnel(id);
    }
    if (hadPending && toStop.isEmpty) {
      notifyListeners();
    }
  }

  void stopAll() {
    final hadAny = _pending.isNotEmpty || _activeTunnels.isNotEmpty;
    _pending.clear();
    for (final active in List.of(_activeTunnels.values)) {
      _trackClosing(active);
    }
    _activeTunnels.clear();
    if (hadAny) {
      notifyListeners();
    }
  }
}
