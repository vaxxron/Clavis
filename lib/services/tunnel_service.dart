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

  ActiveTunnelInstance({
    required this.tunnel,
    required this.serverSocket,
    required this.client,
    required this.ownsClient,
  });

  Future<void> stop() async {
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

  final Map<String, ActiveTunnelInstance> _activeTunnels = {};
  final Map<String, ({Object token, String hostId})> _pending = {};

  bool isTunnelActive(String tunnelId) => _activeTunnels.containsKey(tunnelId);

  Future<void> startTunnel(SshTunnel tunnel, {SSHClient? existingClient}) async {
    if (_activeTunnels.containsKey(tunnel.id) || _pending.containsKey(tunnel.id)) return;

    if (tunnel.localPort < 1 || tunnel.localPort > 65535) {
      throw ArgumentError('Локальный порт должен быть в диапазоне 1–65535');
    }
    if (tunnel.remotePort < 1 || tunnel.remotePort > 65535) {
      throw ArgumentError('Удаленный порт должен быть в диапазоне 1–65535');
    }

    if (_activeTunnels.values.any((t) => t.tunnel.localPort == tunnel.localPort)) {
      throw StateError('Локальный порт ${tunnel.localPort} уже занят другим туннелем');
    }

    final token = Object();
    _pending[tunnel.id] = (token: token, hostId: tunnel.hostId);
    bool cancelled() => _pending[tunnel.id]?.token != token;
    try {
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
            identities: host.privateKey != null && host.privateKey!.isNotEmpty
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
          if (_activeTunnels[tunnel.id] != activeInstance || activeInstance.clientSockets.length >= 64) {
            try {
              clientSocket.destroy();
            } catch (_) {}
            return;
          }
          activeInstance.clientSockets.add(clientSocket);
          try {
            final forward = await client.forwardLocal(tunnel.remoteHost, tunnel.remotePort);
            if (_activeTunnels[tunnel.id] != activeInstance) {
              clientSocket.destroy();
              forward.sink.close();
              return;
            }
            activeInstance.forwardChannels.add(forward);

            StreamSubscription? subForward;
            StreamSubscription? subClient;

            void cleanup() {
              subForward?.cancel();
              subClient?.cancel();
              try {
                clientSocket.destroy();
              } catch (_) {}
              try {
                forward.sink.close();
              } catch (_) {}
              activeInstance.clientSockets.remove(clientSocket);
              activeInstance.forwardChannels.remove(forward);
            }

            subForward = forward.stream.listen(
              (data) {
                try {
                  clientSocket.add(data);
                } catch (_) {
                  cleanup();
                }
              },
              onError: (_) => cleanup(),
              onDone: () => cleanup(),
              cancelOnError: true,
            );
            subClient = clientSocket.listen(
              (data) {
                try {
                  forward.sink.add(data);
                } catch (_) {
                  cleanup();
                }
              },
              onError: (_) => cleanup(),
              onDone: () => cleanup(),
              cancelOnError: true,
            );
          } catch (err) {
            activeInstance.clientSockets.remove(clientSocket);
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

  void stopTunnel(String tunnelId) {
    _pending.remove(tunnelId);
    final active = _activeTunnels.remove(tunnelId);
    active?.stop();
    notifyListeners();
  }

  void stopTunnelsForHost(String hostId) {
    _pending.removeWhere((_, entry) => entry.hostId == hostId);
    final toStop = _activeTunnels.values.where((t) => t.tunnel.hostId == hostId).map((t) => t.tunnel.id).toList();
    for (final id in toStop) {
      stopTunnel(id);
    }
  }

  void stopAll() {
    _pending.clear();
    for (final active in _activeTunnels.values) {
      active.stop();
    }
    _activeTunnels.clear();
    notifyListeners();
  }
}
