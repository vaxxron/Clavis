import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dartssh2/dartssh2.dart';
import '../models/ssh_host.dart';
import '../services/known_hosts_service.dart';

/// Manages a local SSH port-forwarding tunnel for aaPanel on 127.0.0.1
class PanelTunnelService {
  static const int _maxBtOutputBytes = 65536;
  static const int _maxConcurrentConnections = 64;
  static const Duration _connectTimeout = Duration(seconds: 10);
  static const Duration _authTimeout = Duration(seconds: 15);
  static const Duration _execTimeout = Duration(seconds: 10);
  static const Duration _forwardTimeout = Duration(seconds: 10);

  ServerSocket? _serverSocket;
  SSHClient? _client;
  bool _ownsClient = false;
  int _startGeneration = 0;
  final List<Socket> _clientSockets = [];
  final List<SSHForwardChannel> _forwardChannels = [];

  bool get isActive => _serverSocket != null;
  int? get localPort => _serverSocket?.port;

  void Function()? onTunnelError;
  void Function()? onTunnelClosed;
  void Function(int port, String details)? onForwardError;

  /// Establishes an SSHClient connection for the given host.
  static Future<SSHClient> createClientForHost(SshHost host) async {
    SSHSocket? socket;
    SSHClient? client;
    try {
      socket = await SSHSocket.connect(
        host.host,
        host.port,
        timeout: _connectTimeout,
      );
      final hasExplicitKey = host.authType == SshAuthType.privateKey &&
          host.privateKey != null &&
          host.privateKey!.isNotEmpty;
      client = SSHClient(
        socket,
        username: host.username,
        keepAliveInterval: const Duration(seconds: 15),
        onPasswordRequest: host.authType == SshAuthType.password &&
                host.password != null &&
                host.password!.isNotEmpty
            ? () => host.password!
            : null,
        onVerifyHostKey: (type, fingerprint) async {
          return await KnownHostsService.verifyHostKey(
            host: host.host,
            port: host.port,
            type: type,
            fingerprint: fingerprint,
          );
        },
        identities: hasExplicitKey
            ? [
                ...SSHKeyPair.fromPem(
                  host.privateKey!,
                  host.passphrase,
                ),
              ]
            : null,
      );
      await client.authenticated.timeout(_authTimeout);
      return client;
    } catch (_) {
      try {
        client?.close();
      } catch (_) {}
      try {
        socket?.close();
      } catch (_) {}
      rethrow;
    }
  }

  /// Runs `bt default 2>&1` in a separate exec channel with a 10s timeout.
  /// Never logs or prints credentials or raw output.
  static Future<String> executeBtDefault(
    SshHost host, {
    SSHClient? existingClient,
  }) async {
    SSHClient? client;
    bool ownsClient = false;
    if (existingClient != null && !existingClient.isClosed) {
      client = existingClient;
    } else {
      client = await createClientForHost(host);
      ownsClient = true;
    }

    StreamSubscription<List<int>>? sub;
    StreamSubscription<List<int>>? errSub;
    try {
      final session = await client.execute('bt default 2>&1').timeout(_execTimeout);
      final bytes = <int>[];
      errSub = session.stderr.listen((_) {});
      sub = session.stdout.listen((data) {
        if (bytes.length < _maxBtOutputBytes) {
          final remaining = _maxBtOutputBytes - bytes.length;
          if (data.length > remaining) {
            bytes.addAll(data.take(remaining));
          } else {
            bytes.addAll(data);
          }
          if (bytes.length >= _maxBtOutputBytes) {
            try {
              session.close();
            } catch (_) {}
          }
        }
      });

      await session.done.timeout(_execTimeout, onTimeout: () {
        session.close();
      });
      return utf8.decode(bytes, allowMalformed: true);
    } finally {
      try {
        await sub?.cancel();
      } catch (_) {}
      try {
        await errSub?.cancel();
      } catch (_) {}
      if (ownsClient) {
        try {
          client.close();
        } catch (_) {}
      }
    }
  }

  /// Starts the local tunnel on 127.0.0.1:0 forwarding to remotePort.
  Future<int> startTunnel({
    required SshHost host,
    required int remotePort,
    SSHClient? existingClient,
  }) async {
    if (remotePort < 1 || remotePort > 65535) {
      throw ArgumentError('Недопустимый порт панели: $remotePort');
    }

    final closing = stop();
    final currentGen = _startGeneration;
    await closing;
    if (currentGen != _startGeneration) throw StateError('Запуск туннеля отменён');

    SSHClient localClient;
    bool localOwnsClient = false;
    if (existingClient != null && !existingClient.isClosed) {
      localClient = existingClient;
    } else {
      localClient = await createClientForHost(host);
      localOwnsClient = true;
    }

    if (_startGeneration != currentGen) {
      if (localOwnsClient) {
        try {
          localClient.close();
        } catch (_) {}
      }
      throw StateError('Запуск туннеля отменён');
    }

    _client = localClient;
    _ownsClient = localOwnsClient;

    // Monitor client disconnect
    localClient.done.then((_) async {
      if (currentGen == _startGeneration && _client == localClient) {
        final cb = onTunnelError;
        await stop();
        cb?.call();
      }
    }).catchError((_) async {
      if (currentGen == _startGeneration && _client == localClient) {
        final cb = onTunnelError;
        await stop();
        cb?.call();
      }
    });

    final ServerSocket server;
    try {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    } catch (_) {
      if (localOwnsClient) {
        try {
          localClient.close();
        } catch (_) {}
      }
      if (currentGen == _startGeneration) {
        _client = null;
        _ownsClient = false;
      }
      rethrow;
    }
    if (currentGen != _startGeneration) {
      await server.close();
      throw StateError('Запуск туннеля отменён');
    }
    _serverSocket = server;

    server.listen(
      (clientSocket) async {
        if (_clientSockets.length >= _maxConcurrentConnections) {
          try {
            clientSocket.destroy();
          } catch (_) {}
          return;
        }
        _clientSockets.add(clientSocket);
        SSHForwardChannel? forward;
        try {
          if (_client == null || _client!.isClosed || _startGeneration != currentGen) {
            _clientSockets.remove(clientSocket);
            clientSocket.destroy();
            return;
          }

          try {
            forward = await _client!
                .forwardLocal('127.0.0.1', remotePort)
                .timeout(_forwardTimeout);
          } catch (firstErr) {
            if (_startGeneration != currentGen || firstErr is TimeoutException) {
              onForwardError?.call(remotePort, firstErr.runtimeType.toString());
              rethrow;
            }
            // Fallback to localhost only when 127.0.0.1 is explicitly rejected by remote sshd.
            try {
              forward = await _client!
                  .forwardLocal('localhost', remotePort)
                  .timeout(_forwardTimeout);
            } catch (err) {
              onForwardError?.call(remotePort, err.runtimeType.toString());
              rethrow;
            }
          }
          if (_startGeneration != currentGen || _client != localClient) {
            try {
              forward.sink.close();
            } catch (_) {}
            _clientSockets.remove(clientSocket);
            try {
              clientSocket.destroy();
            } catch (_) {}
            return;
          }
          _forwardChannels.add(forward);

          bool cleaned = false;
          void cleanup() {
            if (cleaned) return;
            cleaned = true;
            try {
              clientSocket.destroy();
            } catch (_) {}
            try {
              forward?.sink.close();
            } catch (_) {}
            _clientSockets.remove(clientSocket);
            _forwardChannels.remove(forward);
          }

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
        } catch (_) {
          _clientSockets.remove(clientSocket);
          if (forward != null) {
            _forwardChannels.remove(forward);
            try {
              forward.sink.close();
            } catch (_) {}
          }
          try {
            clientSocket.destroy();
          } catch (_) {}
        }
      },
      onError: (_) async {
        if (currentGen != _startGeneration) return;
        final cb = onTunnelError;
        await stop();
        cb?.call();
      },
      onDone: () async {
        if (currentGen != _startGeneration) return;
        final cb = onTunnelClosed;
        await stop();
        cb?.call();
      },
    );

    return server.port;
  }

  /// Cleanly closes all client sockets, forwarded channels, server sockets,
  /// and any client connection owned by this service.
  Future<void> stop({bool clearCallbacks = false}) async {
    _startGeneration++;
    if (clearCallbacks) {
      onTunnelError = null;
      onTunnelClosed = null;
      onForwardError = null;
    }
    for (final s in List.of(_clientSockets)) {
      try {
        s.destroy();
      } catch (_) {}
    }
    _clientSockets.clear();

    for (final f in List.of(_forwardChannels)) {
      try {
        f.sink.close();
      } catch (_) {}
    }
    _forwardChannels.clear();

    final server = _serverSocket;
    _serverSocket = null;

    if (_ownsClient && _client != null) {
      try {
        _client!.close();
      } catch (_) {}
    }
    _client = null;
    _ownsClient = false;
    try {
      await server?.close();
    } catch (_) {}
  }
}
