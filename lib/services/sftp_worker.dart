part of 'sftp_service.dart';

enum _Operation { list, read, write, rename, delete, mkdir, upload, download, folder }

typedef _Job = (int, _Operation, String, String, bool);
typedef _Progress = (String, int, int, int, int);

class _Pending {
  final done = Completer<Object?>();
  final void Function(_Progress)? progress;
  _Pending(this.progress);
}

/// One isolate per storage connection. File contents never cross the port
/// except for bounded text-editor requests. No additional SSH login is needed.
class SftpWorker {
  final _pending = <int, _Pending>{};
  final _ready = Completer<void>();
  ReceivePort? _events;
  SendPort? _commands;
  Isolate? _isolate;
  int _nextId = 0;
  bool _closed = false;
  late final String _address;
  late final int _port;

  bool get isConnected => _commands != null;

  Future<void> connect(SshHost host) {
    if (_closed || _events != null) {
      throw StateError('SFTP worker is single-use');
    }
    _address = host.host;
    _port = host.port;
    final events = _events = ReceivePort();
    events.listen(_receive);
    unawaited(_start(host, events.sendPort));
    return _ready.future;
  }

  Future<void> _start(SshHost host, SendPort events) async {
    try {
      final worker = await Isolate.spawn(
        _serve,
        (host, events),
        onExit: events,
        onError: events,
        debugName: 'Clavis SFTP',
      );
      if (_closed) {
        worker.kill(priority: Isolate.immediate);
      } else {
        _isolate = worker;
      }
    } catch (_) {
      disconnect();
    }
  }

  void _receive(dynamic event) {
    if (_closed) return;
    switch (event) {
      case SendPort port:
        _commands = port;
        _ready.complete();
      case (String type, Uint8List fingerprint, SendPort reply):
        unawaited(_verify(type, fingerprint, reply));
      case (int id, _Progress report):
        _pending[id]?.progress?.call(report);
      case (int id, bool ok, Object? result):
        final request = _pending.remove(id);
        if (ok) {
          request?.done.complete(result);
        } else {
          request?.done.completeError(Exception(result));
        }
      case String failure:
        if (!_ready.isCompleted) _ready.completeError(Exception(failure));
        disconnect();
      default:
        // Includes unhandled isolate errors and an unexpected SSH close.
        disconnect();
    }
  }

  Future<void> _verify(String type, Uint8List fingerprint, SendPort reply) async {
    var trusted = false;
    try {
      trusted = await KnownHostsService.verifyHostKey(
        host: _address,
        port: _port,
        type: type,
        fingerprint: fingerprint,
      );
    } on KnownHostsUnavailable {
      trusted = false;
    } catch (_) {
      // A locked or unavailable trust store must never grant access.
      trusted = false;
    }
    reply.send(!_closed && trusted);
  }

  Future<T> _run<T>(
    _Operation op,
    String path, {
    String target = '',
    bool directory = false,
    SftpCancellationToken? token,
    void Function(_Progress)? progress,
  }) async {
    final commands = _commands;
    if (commands == null) throw StateError('SFTP не подключен');
    if (token?.isCancelled == true) throw StateError('Передача отменена');
    final id = ++_nextId;
    final request = _pending[id] = _Pending(progress);
    void cancel() => commands.send(id);
    try {
      commands.send((id, op, path, target, directory));
      token?.onCancel(cancel);
      return await request.done.future as T;
    } finally {
      token?.removeListener(cancel);
      _pending.remove(id);
    }
  }

  Future<List<SftpEntry>> listDirectory(String path) => _run(_Operation.list, path);
  Future<String> readTextFile(String path) => _run(_Operation.read, path);
  Future<void> writeTextFile(String path, String content) => _run(_Operation.write, path, target: content);
  Future<void> renameItem(String path, String dest) => _run(_Operation.rename, path, target: dest);
  Future<void> createFolder(String path) => _run(_Operation.mkdir, path);
  Future<void> deleteItem(String path, bool directory) => _run(_Operation.delete, path, directory: directory);

  Future<void> uploadFile(
    String local,
    String remote, {
    void Function(int, int)? onProgress,
    SftpCancellationToken? cancelToken,
  }) => _run(
    _Operation.upload,
    local,
    target: remote,
    token: cancelToken,
    progress: (p) => onProgress?.call(p.$4, p.$5),
  );

  Future<void> uploadDirectory(
    String local,
    String remote, {
    void Function(String, int, int, int, int)? onProgress,
    SftpCancellationToken? cancelToken,
  }) => _run(
    _Operation.folder,
    local,
    target: remote,
    token: cancelToken,
    progress: (p) => onProgress?.call(p.$1, p.$2, p.$3, p.$4, p.$5),
  );

  Future<void> downloadFile(
    String remote,
    String local, {
    void Function(int, int)? onProgress,
    SftpCancellationToken? cancelToken,
  }) => _run(
    _Operation.download,
    remote,
    target: local,
    token: cancelToken,
    progress: (p) => onProgress?.call(p.$4, p.$5),
  );

  void disconnect() {
    if (_closed) return;
    _closed = true;
    final error = StateError('SFTP session closed');
    if (_events != null && !_ready.isCompleted) _ready.completeError(error);
    for (final request in _pending.values) {
      request.done.completeError(error);
    }
    if (_commands != null && _pending.isEmpty) {
      // Let an idle SSH connection send its close packet. An active transfer
      // or pending authentication must stop immediately on vault lock.
      _commands!.send(null);
    } else {
      _isolate?.kill(priority: Isolate.immediate);
    }
    _pending.clear();
    _events?.close();
    _commands = null;
    _isolate = null;
  }

  static Future<void> _serve((SshHost, SendPort) init) async {
    final (host, owner) = init;
    final service = SftpService._background(owner);
    try {
      await service.connect(host);
    } catch (e) {
      service.disconnect();
      // Connection exceptions can contain key material or authentication data.
      owner.send('SFTP: не удалось установить защищённое соединение (${e.runtimeType})');
      return;
    }
    final commands = ReceivePort();
    final tokens = <int, SftpCancellationToken>{};
    owner.send(commands.sendPort);
    commands.listen((message) async {
      if (message == null) {
        commands.close();
        try {
          await service._close().timeout(const Duration(seconds: 2));
        } finally {
          Isolate.exit();
        }
      }
      if (message is int) {
        tokens[message]?.cancel();
        return;
      }
      final (id, op, path, target, directory) = message as _Job;
      final token = tokens[id] = SftpCancellationToken();
      void report(String name, int index, int count, int sent, int total) {
        if (!token.isCancelled) owner.send((id, (name, index, count, sent, total)));
      }

      void progress(int sent, int total) => report('', 1, 1, sent, total);
      try {
        Object? result;
        switch (op) {
          case _Operation.list:
            result = await service.listDirectory(path);
          case _Operation.read:
            result = await service.readTextFile(path);
          case _Operation.write:
            await service.writeTextFile(path, target);
          case _Operation.rename:
            await service.renameItem(path, target);
          case _Operation.delete:
            await service.deleteItem(path, directory);
          case _Operation.mkdir:
            await service.createFolder(path);
          case _Operation.upload:
            await service.uploadFile(path, target, cancelToken: token, onProgress: progress);
          case _Operation.folder:
            await service.uploadDirectory(path, target, cancelToken: token, onProgress: report);
          case _Operation.download:
            await service.downloadFile(path, target, cancelToken: token, onProgress: progress);
        }
        owner.send((id, true, result));
      } catch (e) {
        final safeMessage = switch (e) {
          ArgumentError err => err.message?.toString() ?? 'Некорректные параметры операции',
          StateError err => err.message,
          FormatException err => err.message,
          TimeoutException _ => 'Превышено время ожидания операции SFTP',
          SftpStatusError err => 'Ошибка SFTP (код ${err.code})',
          _ => 'Ошибка операции SFTP (${e.runtimeType})',
        };
        owner.send((id, false, safeMessage));
      } finally {
        tokens.remove(id);
      }
    });
  }
}
