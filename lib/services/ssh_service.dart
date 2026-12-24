import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:xterm/xterm.dart';
import '../models/ssh_host.dart';
import '../theme/clavis_theme.dart';
import 'key_service.dart';
import 'known_hosts_service.dart';
import 'storage_service.dart';

enum SshSessionState { disconnected, connecting, connected, error }

/// Single source of truth for host connection status across the application.
/// Sidebar, session tabs, headers, and recent cards all read from this registry.
class HostStatusRegistry {
  static final Map<String, ValueNotifier<ClavisHostStatus>> _notifiers = {};

  static ValueNotifier<ClavisHostStatus> notifierFor(String hostId) {
    return _notifiers.putIfAbsent(
      hostId,
      () => ValueNotifier<ClavisHostStatus>(ClavisHostStatus.disconnected),
    );
  }

  static ClavisHostStatus getStatus(String hostId) {
    return notifierFor(hostId).value;
  }

  static void setStatus(String hostId, ClavisHostStatus status) {
    notifierFor(hostId).value = status;
  }

  static void reset(String hostId) {
    notifierFor(hostId).value = ClavisHostStatus.disconnected;
  }
}

/// Echo short interactive responses immediately. Drain large output in bounded
/// turns, pausing both streams when xterm falls behind instead of dropping data.
class TerminalThrottledBuffer {
  final Terminal terminal;
  final void Function(bool paused)? onBackpressure;
  final SchedulerBinding? scheduler;
  final _chunks = Queue<String>();
  final _lastWrite = Stopwatch();
  int _head = 0;
  int _queued = 0;
  bool _paused = false;
  Timer? _timer;
  int? _frameCallback;
  String _tail = '';
  static const _slice = 4096;
  static const _highWater = 64 * 1024;
  static const _lowWater = 16 * 1024;

  TerminalThrottledBuffer(this.terminal, {this.onBackpressure, this.scheduler});

  /// Strips xterm 4.0.0 DoS / parser-crash CSI sequences & dangerous OSC 52 before buffering:
  /// - CSI Ps b (REP) with count >= 100 (UI thread freeze DoS)
  /// - CSI 8 ; rows ; cols t (unbounded remote buffer resize OOM DoS)
  /// - OSC 52 clipboard read/write sequences
  /// - Incomplete SGR 38;2 / 48;2 / 38;5 / 48;5 sequences (RangeError in xterm 4.0.0)
  static String sanitizeTerminalOutput(String input) {
    var out = input
        .replaceAll(RegExp(r'(?:\x1B\[|\x9B)\d{3,}b'), '')
        .replaceAll(RegExp(r'(?:\x1B\[|\x9B)8;[0-9;]*t'), '')
        .replaceAll(RegExp(r'(?:\x1B\]|\x9D)52;[^\x07\x1B\x9C]*(?:\x07|\x1B\\|\x9C)'), '');
    out = out.replaceAllMapped(RegExp(r'(?:\x1B\[|\x9B)([0-9;]*)m'), (m) {
      final params = m.group(1) ?? '';
      if (params.contains('38;') || params.contains('48;')) {
        final parts = params.split(';');
        for (int i = 0; i < parts.length; i++) {
          if ((parts[i] == '38' || parts[i] == '48') && i + 1 < parts.length) {
            if (parts[i + 1] == '2') {
              if (i + 4 >= parts.length) return '';
              i += 4;
            } else if (parts[i + 1] == '5') {
              if (i + 2 >= parts.length) return '';
              i += 2;
            }
          }
        }
      }
      return m.group(0)!;
    });
    return out;
  }

  void write(String chunk) {
    if (chunk.isEmpty) return;
    _chunks.addLast(chunk);
    _queued += chunk.length;
    if (!_paused && _queued >= _highWater) {
      _paused = true;
      onBackpressure?.call(true);
    }
    if (_timer != null || _frameCallback != null) return;
    if (_queued <= 256 && (!_lastWrite.isRunning || _lastWrite.elapsedMicroseconds >= 2000)) {
      _drain();
    } else {
      _scheduleDrain();
    }
  }

  void _scheduleDrain() {
    final binding = scheduler;
    if (binding != null && binding.framesEnabled) {
      _frameCallback = binding.scheduleFrameCallback((_) => _drain());
      // Keep reading if the window becomes occluded or frames stop.
      _timer = Timer(const Duration(milliseconds: 50), _drain);
    } else {
      _timer = Timer(const Duration(milliseconds: 8), _drain);
    }
  }

  void _cancelDrain() {
    _timer?.cancel();
    _timer = null;
    final callback = _frameCallback;
    _frameCallback = null;
    if (callback != null) scheduler!.cancelFrameCallbackWithId(callback);
  }

  String _take() {
    final part = StringBuffer();
    while (_chunks.isNotEmpty && part.length < _slice) {
      final first = _chunks.first;
      final end = (_head + _slice - part.length).clamp(0, first.length);
      part.write(first.substring(_head, end));
      _queued -= end - _head;
      _head = end;
      if (_head == first.length) {
        _chunks.removeFirst();
        _head = 0;
      }
    }
    return part.toString();
  }

  // A cut between network packets or render slices must not split a Unicode
  // pair or let a partial control sequence pass the existing output filter.
  static final _partial = RegExp(
    r'(?:\x1b|(?:\x1b\[|\x9b)[0-?]*[ -/]*|(?:\x1b\]|\x9d)(?:5(?:2(?:;[^\x07\x1b\x9c]*\x1b?)?)?)?|[\ud800-\udbff])$',
  );
  static final _controls = RegExp(r'[\x1b\x9b\x9d]');

  void _render(String chunk) {
    var text = _tail.isEmpty ? chunk : _tail + chunk;
    _tail = '';
    final controls = _controls.hasMatch(text);
    if (controls || (text.codeUnitAt(text.length - 1) & 0xfc00) == 0xd800) {
      final match = _partial.firstMatch(text);
      if (match != null) {
        _tail = text.substring(match.start);
        text = text.substring(0, match.start);
        // Keep only the introducer of an oversized clipboard control.
        if (_tail.length > _slice) {
          _tail = _tail.startsWith('\x1b]52;') || _tail.startsWith('\x9d52;')
              ? '\x1b]52;'
              : '';
        }
      }
      if (controls) text = sanitizeTerminalOutput(text);
    }
    if (text.isEmpty) return;
    try {
      terminal.write(text);
    } catch (e) {
      debugPrint('[TerminalThrottledBuffer] Terminal write error: ${e.runtimeType}');
    }
  }

  void _drain() {
    _cancelDrain();
    if (_chunks.isEmpty) return;
    _lastWrite
      ..reset()
      ..start();
    // Let layout and paint run even when the SSH stream never goes idle.
    for (var slices = 0; slices < 4 && _chunks.isNotEmpty; slices++) {
      _render(_take());
      if (_lastWrite.elapsedMicroseconds >= 3000) break;
    }
    if (_chunks.isNotEmpty && _timer == null && _frameCallback == null) _scheduleDrain();
    if (_paused && _queued <= _lowWater) {
      _paused = false;
      onBackpressure?.call(false);
    }
  }

  void flush() {
    _cancelDrain();
    while (_chunks.isNotEmpty) {
      _render(_take());
    }
    if (_paused) {
      _paused = false;
      onBackpressure?.call(false);
    }
  }

  void dispose() {
    _cancelDrain();
    _chunks.clear();
    _head = 0;
    _queued = 0;
    _tail = '';
    if (_paused) {
      _paused = false;
      onBackpressure?.call(false);
    }
  }
}

class SshSession {
  final SshHost host;
  final Terminal terminal;
  late final TerminalThrottledBuffer _throttledBuffer;

  SSHClient? _client;
  SSHSession? _shell;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;

  bool _isConnecting = false;
  bool _isDisconnecting = false;

  SshSessionState state = SshSessionState.disconnected;
  String? errorDetails;

  final List<void Function(SshSessionState)> _stateListeners = [];
  void addListener(void Function(SshSessionState) listener) => _stateListeners.add(listener);
  void removeListener(void Function(SshSessionState) listener) => _stateListeners.remove(listener);

  final List<void Function(String)> _outputListeners = [];
  void addOutputListener(void Function(String) listener) => _outputListeners.add(listener);
  void removeOutputListener(void Function(String) listener) => _outputListeners.remove(listener);

  Function(SshSessionState)? onStateChanged;

  SSHClient? get client => _client;

  SshSession({
    required this.host,
    Terminal? terminal,
    SchedulerBinding? scheduler,
    int maxLines = 10000,
  }) : terminal = terminal ?? Terminal(maxLines: maxLines) {
    _throttledBuffer = TerminalThrottledBuffer(this.terminal, scheduler: scheduler, onBackpressure: (paused) {
      if (paused) {
        _stdoutSub?.pause();
        _stderrSub?.pause();
      } else {
        _stdoutSub?.resume();
        _stderrSub?.resume();
      }
    });
  }

  void _notifyState(SshSessionState newState) {
    state = newState;
    ClavisHostStatus hostStatus;
    switch (newState) {
      case SshSessionState.connected:
        hostStatus = ClavisHostStatus.connected;
        break;
      case SshSessionState.connecting:
        hostStatus = ClavisHostStatus.connecting;
        break;
      case SshSessionState.error:
        hostStatus = ClavisHostStatus.error;
        break;
      case SshSessionState.disconnected:
        hostStatus = ClavisHostStatus.disconnected;
        break;
    }
    HostStatusRegistry.setStatus(host.id, hostStatus);
    onStateChanged?.call(newState);
    for (final l in List.of(_stateListeners)) {
      l(newState);
    }
  }

  static String _stripControl(String value) => value.replaceAll(
        RegExp(r'[\x00-\x1F\x7F-\x9F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]'),
        '',
      );

  int _connectGeneration = 0;

  // Each stream owns a separate decoder so split code points survive packets.
  static Stream<String> decodeOutput(Stream<List<int>> bytes) =>
      const Utf8Decoder(allowMalformed: true).bind(bytes);


  Future<void> connect() async {
    if (_isConnecting) return;
    _isConnecting = true;
    final gen = ++_connectGeneration;

    // Clean up any existing connection and subscriptions before connecting again
    await _cleanupOldSession();
    if (gen != _connectGeneration) {
      _isConnecting = false;
      return;
    }
    errorDetails = null;
    _notifyState(SshSessionState.connecting);

    final isEn = StorageService.currentLanguage == 'en';
    final safeUser = _stripControl(host.username);
    final safeHost = _stripControl(host.host);
    terminal.write(
        '\x1b[90m[clavis]\x1b[0m ${isEn ? "Connecting to" : "Подключение к"} \x1b[37m$safeUser@$safeHost:${host.port}\x1b[0m...\r\n');

    try {
      List<SSHKeyPair>? identities;
      final hasExplicitKey = host.authType == SshAuthType.privateKey &&
          host.privateKey != null &&
          host.privateKey!.isNotEmpty;
      if (hasExplicitKey) {
        try {
          identities = SSHKeyPair.fromPem(host.privateKey!, host.passphrase);
        } catch (e) {
          terminal.write(
            '\x1b[31m[clavis]\x1b[0m ${isEn ? "Failed to parse configured SSH key" : "Ошибка чтения настроенного SSH-ключа"}\r\n',
          );
          rethrow;
        }
      }

      // Only try local default SSH keys when configured for privateKey auth (avoid leaking keys on empty password)
      if (host.authType == SshAuthType.privateKey &&
          !hasExplicitKey &&
          (identities == null || identities.isEmpty)) {
        final fallbackIdentities = await KeyService.loadDefaultIdentities();
        if (gen != _connectGeneration || _isDisconnecting) return;
        if (fallbackIdentities.isNotEmpty) {
          identities = fallbackIdentities;
          terminal.write(
            '\x1b[90m[clavis]\x1b[0m ${isEn ? "Trying local SSH keys (${identities.length} loaded)..." : "Попытка входа по локальным SSH-ключам (загружено: ${identities.length})..."}\r\n',
          );
        }
      }

      SSHSocket? socket;
      late final SSHClient currentClient;
      try {
        socket = await SSHSocket.connect(
          host.host,
          host.port,
          timeout: const Duration(seconds: 12),
        );
        if (gen != _connectGeneration || _isDisconnecting) {
          try {
            socket.close();
          } catch (_) {}
          return;
        }

        currentClient = SSHClient(
          socket,
          username: host.username,
          keepAliveInterval: const Duration(seconds: 15),
          onPasswordRequest: host.authType == SshAuthType.password &&
                  host.password != null &&
                  host.password!.isNotEmpty
              ? () => host.password!
              : null,
          onVerifyHostKey: (type, fingerprint) async {
            if (gen != _connectGeneration || _isDisconnecting) return false;
            final trusted = await KnownHostsService.verifyHostKey(
              host: host.host,
              port: host.port,
              type: type,
              fingerprint: fingerprint,
              onLog: (msg) {
                terminal.write('\x1b[90m[clavis]\x1b[0m ${_stripControl(msg)}\r\n');
              },
            );
            return trusted && gen == _connectGeneration && !_isDisconnecting;
          },
          identities: identities,
        );

        _client = currentClient;
      } catch (e) {
        try {
          socket?.close();
        } catch (_) {}
        rethrow;
      }

      // Monitor server-side disconnects or keepalive timeout
      currentClient.done.then((_) {
        if (_client == currentClient) {
          final isEn = StorageService.currentLanguage == 'en';
          final reason = isEn ? 'Server closed connection' : 'Сервер закрыл соединение';
          if (_isConnecting) errorDetails ??= reason;
          disconnect(reason: reason);
        }
      }).catchError((e) {
        if (_client == currentClient) {
          final isEn = StorageService.currentLanguage == 'en';
          final errStr = e.toString().toLowerCase();
          String reason = isEn ? 'Server closed connection' : 'Сервер закрыл соединение';
          if (errStr.contains('timeout')) {
            reason = isEn ? 'Server response timed out' : 'Превышено время ожидания ответа от сервера';
          } else if (errStr.contains('closed') || errStr.contains('reset')) {
            reason = isEn ? 'Connection reset by server' : 'Соединение сброшено сервером';
          }
          if (_isConnecting) errorDetails ??= reason;
          disconnect(reason: reason);
        }
      });
      await currentClient.authenticated.timeout(const Duration(seconds: 15));

      if (gen != _connectGeneration || _isDisconnecting || _client != currentClient) {
        currentClient.close();
        return;
      }

      terminal.write(
        '\x1b[90m[clavis]\x1b[0m ${isEn ? "Session authorized. Starting shell..." : "Сессия авторизована. Запуск оболочки..."}\r\n',
      );

      final currentShell = await currentClient.shell(
        pty: SSHPtyConfig(
          width: terminal.viewWidth > 0 ? terminal.viewWidth : 80,
          height: terminal.viewHeight > 0 ? terminal.viewHeight : 24,
        ),
      ).timeout(const Duration(seconds: 15));
      if (gen != _connectGeneration || _isDisconnecting || _client != currentClient) {
        try {
          currentShell.close();
        } catch (_) {}
        try {
          currentClient.close();
        } catch (_) {}
        return;
      }
      _shell = currentShell;

      _notifyState(SshSessionState.connected);

      void onText(String text) {
        if (_client != currentClient) return;
        _throttledBuffer.write(text);
        for (final listener in List.of(_outputListeners)) {
          listener(text);
        }
      }

      void onStreamError(Object _) {
        if (_client == currentClient) {
          disconnect(reason: isEn ? 'SSH stream closed' : 'Поток SSH закрыт');
        }
      }

      _stdoutSub = decodeOutput(currentShell.stdout).listen(
        onText,
        onError: onStreamError,
        onDone: () {
          if (_client == currentClient) disconnect();
        },
      );
      _stderrSub = decodeOutput(currentShell.stderr).listen(
        onText,
        onError: onStreamError,
      );

      // Terminal input to SSH
      terminal.onOutput = (data) {
        if (_shell == currentShell) {
          try {
            currentShell.write(Uint8List.fromList(utf8.encode(data)));
          } catch (_) {}
        }
      };

      // Terminal resize sync
      terminal.onResize = (width, height, pixelWidth, pixelHeight) {
        if (_shell == currentShell) {
          try {
            currentShell.resizeTerminal(width, height);
          } catch (_) {}
        }
      };
    } catch (e) {
      if (gen != _connectGeneration || _isDisconnecting) return;
      final isEn = StorageService.currentLanguage == 'en';
      final errStr = e.toString().toLowerCase();
      String friendlyError = isEn ? 'Failed to connect to server' : 'Не удалось подключиться к серверу';
      if (e is KnownHostsUnavailable || errStr.contains('доверенных серверов') || errStr.contains('trusted servers')) {
        friendlyError = isEn ? 'Failed to read trusted servers list' : 'Не удалось прочитать список доверенных серверов';
      } else if (e is SSHAuthFailError || errStr.contains('authentication failed')) {
        friendlyError = isEn ? 'Authentication failed (invalid password or key)' : 'Ошибка авторизации (неверный пароль или ключ)';
      } else if (errStr.contains('timeout')) {
        friendlyError = isEn ? 'Connection timed out' : 'Превышено время ожидания подключения (таймаут)';
      } else if (errStr.contains('refused') ||
          (e is SocketException && e.osError?.errorCode == 10061)) {
        friendlyError = isEn ? 'Connection refused (port ${host.port} closed or unavailable)' : 'В подключении отказано (порт ${host.port} закрыт или недоступен)';
      } else if (errStr.contains('hostkey') || errStr.contains('fingerprint') || errStr.contains('отпечаток') || errStr.contains('отклонено')) {
        friendlyError = isEn ? 'Connection rejected: host key not verified' : 'Подключение отклонено: ключ сервера не подтверждён';
      } else if (e is SSHAuthAbortError || errStr.contains('connection closed') ||
          errStr.contains('connection reset')) {
        friendlyError = isEn ? 'Connection interrupted' : 'Соединение прервано';
      }
      errorDetails = friendlyError;
      _notifyState(SshSessionState.error);
      terminal.write('\r\n\x1b[31m[clavis ${isEn ? "error" : "ошибка"}]\x1b[0m $friendlyError\r\n');
      disconnect(reason: friendlyError);
    } finally {
      _isConnecting = false;
    }
  }

  Future<void> _cleanupOldSession() async {
    _stdoutSub?.cancel();
    _stdoutSub = null;
    _stderrSub?.cancel();
    _stderrSub = null;
    terminal.onOutput = null;
    terminal.onResize = null;
    _throttledBuffer.dispose();
    final shell = _shell;
    final client = _client;
    _shell = null;
    _client = null;
    // Detach synchronously, then allow EOF to finish without blocking the UI.
    try {
      await shell?.channel.close().timeout(const Duration(milliseconds: 500));
    } catch (_) {}
    try {
      await client?.close();
    } catch (_) {}
  }

  void disconnect({String? reason}) {
    if (_isDisconnecting) return;
    _isDisconnecting = true;
    _connectGeneration++;
    _cleanupOldSession();
    _notifyState(SshSessionState.disconnected);
    final isEn = StorageService.currentLanguage == 'en';
    if (reason != null && reason.isNotEmpty) {
      terminal.write('\r\n\x1b[90m[clavis]\x1b[0m ${isEn ? "Connection closed" : "Соединение закрыто"}: ${_stripControl(reason)}\r\n');
    } else {
      terminal.write('\r\n\x1b[90m[clavis]\x1b[0m ${isEn ? "Connection closed." : "Соединение закрыто."}\r\n');
    }
    _isDisconnecting = false;
  }
}
