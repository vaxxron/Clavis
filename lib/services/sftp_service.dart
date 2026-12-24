import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:dartssh2/dartssh2.dart';
import 'package:path/path.dart' as p;
import '../models/ssh_host.dart';
import 'known_hosts_service.dart';

part 'sftp_worker.dart';

class SftpEntry {
  final String name;
  final String fullPath;
  final bool isDirectory;
  final bool isSymbolicLink;
  final int size;
  final DateTime? modified;

  SftpEntry({
    required this.name,
    required this.fullPath,
    required this.isDirectory,
    this.isSymbolicLink = false,
    required this.size,
    this.modified,
  });

  String get formattedSize {
    if (isDirectory) return 'Папка';
    if (isSymbolicLink) return 'Ссылка';
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    if (size < 1024 * 1024 * 1024) {
      return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

/// Token to reliably abort and cancel SFTP transfers in real time
class SftpCancellationToken {
  bool _isCancelled = false;
  bool get isCancelled => _isCancelled;

  final List<void Function()> _listeners = [];

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    for (final listener in List.of(_listeners)) {
      try {
        listener();
      } catch (_) {}
    }
    _listeners.clear();
  }

  void removeListener(void Function() callback) => _listeners.remove(callback);

  void onCancel(void Function() callback) {
    if (_isCancelled) {
      callback();
    } else {
      _listeners.add(callback);
    }
  }
}

class SftpService {
  final SendPort? _owner;
  SftpService() : _owner = null;
  SftpService._background(this._owner);

  SSHClient? _client;
  SftpClient? _sftp;
  bool _ownsClient = false;
  int _connectionId = 0;

  bool get isConnected => _sftp != null;

  Future<void> connect(SshHost host, {SSHClient? existingClient}) async {
    disconnect();
    final connectionId = _connectionId;
    void ensureCurrent() {
      if (_connectionId != connectionId) throw StateError('SFTP session closed');
    }
    if (existingClient != null) {
      _client = existingClient;
      _ownsClient = false;
    } else {
      SSHSocket? socket;
      SSHClient? client;
      try {
        socket = await SSHSocket.connect(
          host.host,
          host.port,
          timeout: const Duration(seconds: 10),
        );
        ensureCurrent();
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
            if (connectionId != _connectionId) return false;
            final owner = _owner;
            if (owner != null) {
              // Vault access and the trust dialog stay on the main isolate.
              final reply = ReceivePort();
              try {
                owner.send((type, fingerprint, reply.sendPort));
                final trusted = await reply.first;
                return trusted == true && connectionId == _connectionId;
              } finally {
                reply.close();
              }
            }
            return await KnownHostsService.verifyHostKey(
              host: host.host,
              port: host.port,
              type: type,
              fingerprint: fingerprint,
            );
          },
          identities: host.authType == SshAuthType.privateKey &&
                  host.privateKey != null &&
                  host.privateKey!.isNotEmpty
              ? SSHKeyPair.fromPem(host.privateKey!, host.passphrase)
              : null,
        );
        _client = client;
        _ownsClient = true;
        await client.authenticated.timeout(const Duration(seconds: 15));
      } catch (e) {
        try {
          socket?.close();
        } catch (_) {}
        try {
          client?.close();
        } catch (_) {}
        if (connectionId == _connectionId) {
          _client = null;
          _ownsClient = false;
        }
        rethrow;
      }
    }

    try {
      ensureCurrent();
      final channel = await _client!.sftp().timeout(const Duration(seconds: 15));
      if (connectionId != _connectionId) {
        channel.close();
        throw StateError('SFTP session closed');
      }
      _sftp = channel;
      void handleClose() {
        if (connectionId != _connectionId) return;
        disconnect();
        _owner?.send(null);
      }
      _client!.done.then<void>((_) => handleClose(), onError: (Object _) => handleClose());
    } catch (_) {
      if (connectionId == _connectionId) disconnect();
      rethrow;
    }
  }

  Future<List<SftpEntry>> listDirectory(String remotePath) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (remotePath.contains('\u0000')) {
      throw ArgumentError('Некорректный путь каталога');
    }
    final items = await _sftp!.listdir(remotePath).timeout(const Duration(seconds: 15));

    final List<SftpEntry> entries = [];
    int symlinkStatCount = 0;
    for (final item in items) {
      if (item.filename == '.' || item.filename == '..') continue;
      if (!_isSafePathComponent(item.filename)) {
        // Reject traversal/separator names returned by an untrusted SFTP server
        continue;
      }

      var isDir = item.attr.isDirectory;
      final isSymlink = item.attr.isSymbolicLink;
      final normalizedPath = remotePath.endsWith('/')
          ? '$remotePath${item.filename}'
          : '$remotePath/${item.filename}';

      // Follow symlinks to check if target is a directory (bounded count & timeout to prevent DoS)
      if (!isDir && isSymlink && symlinkStatCount < 100) {
        symlinkStatCount++;
        try {
          final targetStat = await _sftp!.stat(normalizedPath).timeout(const Duration(seconds: 2));
          if (targetStat.isDirectory) {
            isDir = true;
          }
        } catch (_) {}
      }

      final size = item.attr.size ?? 0;
      final modTime = item.attr.modifyTime != null
          ? DateTime.fromMillisecondsSinceEpoch(item.attr.modifyTime! * 1000)
          : null;

      entries.add(
        SftpEntry(
          name: item.filename,
          fullPath: normalizedPath,
          isDirectory: isDir,
          isSymbolicLink: isSymlink,
          size: size,
          modified: modTime,
        ),
      );
    }

    // Sort: directories first, then alphabetical
    entries.sort((a, b) {
      if (a.isDirectory && !b.isDirectory) return -1;
      if (!a.isDirectory && b.isDirectory) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return entries;
  }

  Future<Uint8List> readBytes(
    String remotePath, {
    int maxBytes = 64 * 1024 * 1024,
  }) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (remotePath.contains('\u0000')) {
      throw ArgumentError('Некорректный путь файла');
    }
    final file = await _sftp!
        .open(remotePath, mode: SftpFileOpenMode.read)
        .timeout(const Duration(seconds: 15));
    try {
      final stat = await file.stat().timeout(const Duration(seconds: 10));
      if ((stat.size ?? 0) > maxBytes) {
        throw Exception(
          'Файл слишком велик для загрузки в память. Максимум: ${maxBytes ~/ (1024 * 1024)} МБ.',
        );
      }
      final bytes = await file.readBytes(length: maxBytes + 1).timeout(const Duration(seconds: 30));
      if (bytes.length > maxBytes) {
        throw Exception(
          'Размер файла превышает допустимый максимум (${maxBytes ~/ (1024 * 1024)} МБ).',
        );
      }
      return bytes;
    } finally {
      try {
        await file.close().timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  Future<String> readTextFile(
    String remotePath, {
    int maxBytes = 2 * 1024 * 1024,
  }) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (remotePath.contains('\u0000')) {
      throw ArgumentError('Некорректный путь файла');
    }
    final limitMb = (maxBytes / (1024 * 1024)).toStringAsFixed(maxBytes % (1024 * 1024) == 0 ? 0 : 1);
    final file = await _sftp!
        .open(remotePath, mode: SftpFileOpenMode.read)
        .timeout(const Duration(seconds: 15));
    try {
      final stat = await file.stat().timeout(const Duration(seconds: 10));
      if ((stat.size ?? 0) > maxBytes) {
        throw Exception(
          'Файл слишком велик (${(stat.size! / (1024 * 1024)).toStringAsFixed(1)} МБ). Текстовый редактор поддерживает файлы до $limitMb МБ.',
        );
      }

      final bytes = await file.readBytes(length: maxBytes + 1).timeout(const Duration(seconds: 20));
      if (bytes.length > maxBytes) {
        throw Exception(
          'Файл превышает лимит текстового редактора ($limitMb МБ).',
        );
      }

      // Check for null bytes (typical for binary files like .img, .old, .bin, .tar)
      final checkLen = bytes.length < 8000 ? bytes.length : 8000;
      for (int i = 0; i < checkLen; i++) {
        if (bytes[i] == 0) {
          throw Exception(
            'Файл является бинарным и не может быть открыт в текстовом редакторе.',
          );
        }
      }

      return utf8.decode(bytes, allowMalformed: true);
    } finally {
      try {
        await file.close().timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  static String _randomToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(8, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static bool _isNoSuchFileError(Object e) =>
      e is SftpStatusError && e.code == 2; // SSH_FX_NO_SUCH_FILE

  Future<void> _atomicReplaceRemote(
    String tempPath,
    String targetPath,
    bool existedBefore,
  ) async {
    if (!existedBefore) {
      await _sftp!.rename(tempPath, targetPath).timeout(const Duration(seconds: 10));
      return;
    }
    // Try direct rename first (supported by OpenSSH posix-rename / some SFTP servers)
    try {
      await _sftp!.rename(tempPath, targetPath).timeout(const Duration(seconds: 10));
      return;
    } on SftpStatusError catch (e) {
      // Do not fall back to backup-and-swap on permission denied (SSH_FX_PERMISSION_DENIED = 3).
      if (e.code == 3) rethrow;
    }

    // Safe backup-and-swap so original file is never deleted before new file is in place
    final backupPath = '$targetPath.clavis_bak_${_randomToken()}';
    await _sftp!.rename(targetPath, backupPath).timeout(const Duration(seconds: 10));
    try {
      await _sftp!.rename(tempPath, targetPath).timeout(const Duration(seconds: 10));
    } catch (_) {
      try {
        await _sftp!.rename(backupPath, targetPath).timeout(const Duration(seconds: 10));
      } catch (_) {}
      rethrow;
    }
    try {
      await _sftp!.remove(backupPath).timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<void> writeTextFile(
    String remotePath,
    String content, {
    int maxBytes = 10 * 1024 * 1024,
  }) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (remotePath.contains('\u0000')) {
      throw ArgumentError('Некорректный путь файла');
    }
    final encoded = Uint8List.fromList(utf8.encode(content));
    if (encoded.length > maxBytes) {
      throw ArgumentError(
        'Размер текста превышает допустимый лимит (${maxBytes ~/ (1024 * 1024)} МБ)',
      );
    }

    bool existedBefore = false;
    SftpFileMode? existingMode;
    try {
      final st = await _sftp!
          .stat(remotePath, followLink: false)
          .timeout(const Duration(seconds: 10));
      if (st.isSymbolicLink) {
        throw StateError('Запись в символическую ссылку запрещена');
      }
      existedBefore = true;
      existingMode = st.mode;
    } catch (e) {
      if (_isNoSuchFileError(e)) {
        existedBefore = false;
      } else {
        rethrow;
      }
    }

    final targetTempPath = '$remotePath.clavis_tmp_${_randomToken()}';
    final file = await _sftp!
        .open(
          targetTempPath,
          mode:
              SftpFileOpenMode.create |
              SftpFileOpenMode.write |
              SftpFileOpenMode.exclusive,
        )
        .timeout(const Duration(seconds: 15));
    bool closed = false;
    try {
      await file.writeBytes(encoded).timeout(const Duration(seconds: 30));
      await file.close().timeout(const Duration(seconds: 5));
      closed = true;
      if (existingMode != null) {
        // Preserve POSIX permissions/executable bit before replacing the original file.
        await _sftp!
            .setStat(targetTempPath, SftpFileAttrs(mode: existingMode))
            .timeout(const Duration(seconds: 10));
      }
      await _atomicReplaceRemote(targetTempPath, remotePath, existedBefore);
    } catch (_) {
      if (!closed) {
        try {
          await file.close().timeout(const Duration(seconds: 5));
        } catch (_) {}
      }
      try {
        await _sftp!.remove(targetTempPath).timeout(const Duration(seconds: 10));
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> uploadFile(
    String localPath,
    String remotePath, {
    void Function(int bytesSent, int totalBytes)? onProgress,
    SftpCancellationToken? cancelToken,
  }) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (cancelToken?.isCancelled == true) throw Exception('Загрузка отменена');
    if (remotePath.contains('\u0000') || localPath.contains('\u0000')) {
      throw ArgumentError('Некорректный удалённый путь');
    }

    final localFile = File(localPath);
    if (await FileSystemEntity.type(localPath, followLinks: false) != FileSystemEntityType.file) {
      throw StateError('Для загрузки нужен обычный файл');
    }
    final totalBytes = await localFile.length();

    bool existedBefore = false;
    SftpFileMode? existingMode;
    try {
      final st = await _sftp!
          .stat(remotePath, followLink: false)
          .timeout(const Duration(seconds: 10));
      if (st.isSymbolicLink) {
        throw StateError('Загрузка поверх символической ссылки запрещена');
      }
      existedBefore = true;
      existingMode = st.mode;
    } catch (e) {
      if (_isNoSuchFileError(e)) {
        existedBefore = false;
      } else {
        rethrow;
      }
    }

    final targetTempPath = '$remotePath.clavis_tmp_${_randomToken()}';

    final file = await _sftp!
        .open(
          targetTempPath,
          mode:
              SftpFileOpenMode.create |
              SftpFileOpenMode.write |
              SftpFileOpenMode.exclusive,
        )
        .timeout(const Duration(seconds: 15));

    SftpFileWriter? writer;
    Future<void>? stopping;
    void abortWriter() {
      // abort completes writer.done before the file stream has stopped reading.
      stopping ??= writer?.abort().catchError((Object _) {});
    }
    cancelToken?.onCancel(abortWriter);

    bool closed = false;
    try {
      int lastReportTime = 0;
      var bytesRead = 0;
      final raf = await localFile.open(mode: FileMode.read);
      try {
        Stream<Uint8List> generateStream() async* {
          while (true) {
            if (cancelToken?.isCancelled == true) break;
            final chunk = await raf.read(32 * 1024);
            if (chunk.isEmpty) break;
            bytesRead += chunk.length;
            yield chunk;
          }
        }

        writer = file.write(
          generateStream(),
          chunkSize: 32 * 1024,
          maxPendingRequests: 8,
          onProgress: (bytesSent) {
            final now = DateTime.now().millisecondsSinceEpoch;
            if (bytesSent == totalBytes || now - lastReportTime >= 50) {
              lastReportTime = now;
              onProgress?.call(bytesSent, totalBytes);
            }
          },
        );

        await writer.done.timeout(const Duration(minutes: 30), onTimeout: () {
          abortWriter();
          throw TimeoutException('Истекло время передачи файла');
        });
      } finally {
        await stopping;
        await raf.close();
      }

      if (cancelToken?.isCancelled == true) {
        throw Exception('Загрузка отменена');
      }
      if (bytesRead != totalBytes) {
        throw StateError('Размер исходного файла изменился во время передачи');
      }

      await file.close().timeout(const Duration(seconds: 5));
      closed = true;

      if (cancelToken?.isCancelled == true) throw Exception('Загрузка отменена');
      if (existingMode != null) {
        // Preserve POSIX permissions/executable bit before replacing the original file.
        await _sftp!
            .setStat(targetTempPath, SftpFileAttrs(mode: existingMode))
            .timeout(const Duration(seconds: 10));
      }
      await _atomicReplaceRemote(targetTempPath, remotePath, existedBefore);
    } catch (e) {
      if (!closed) {
        try {
          await file.close().timeout(const Duration(seconds: 5));
        } catch (_) {}
      }
      try {
        await _sftp!.remove(targetTempPath).timeout(const Duration(seconds: 10));
      } catch (_) {}
      rethrow;
    } finally {
      cancelToken?.removeListener(abortWriter);
    }
  }

  Future<void> uploadDirectory(
    String localDirPath,
    String remoteDirPath, {
    void Function(String currentFile, int fileIndex, int totalFiles, int bytesSent, int totalBytes)? onProgress,
    SftpCancellationToken? cancelToken,
  }) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (cancelToken?.isCancelled == true) throw Exception('Загрузка отменена');
    if (remoteDirPath.trim().isEmpty || remoteDirPath.contains('\u0000')) {
      throw ArgumentError('Некорректный удалённый путь');
    }

    final localDir = Directory(localDirPath);
    if (await FileSystemEntity.type(localDirPath, followLinks: false) != FileSystemEntityType.directory) {
      throw StateError('Для загрузки нужна обычная папка');
    }

    final cleanRemoteRoot = remoteDirPath.endsWith('/') && remoteDirPath.length > 1
        ? remoteDirPath.substring(0, remoteDirPath.length - 1)
        : remoteDirPath;

    // A failed check is not permission to write through an unknown path.
    Future<void> ensureDirectory(String path) async {
      try {
        final stat = await _sftp!.stat(path, followLink: false).timeout(const Duration(seconds: 10));
        if (stat.isSymbolicLink || !stat.isDirectory) {
          throw StateError('Целевой путь не является обычной папкой');
        }
      } catch (e) {
        if (!_isNoSuchFileError(e)) rethrow;
        await createFolder(path);
      }
    }

    await ensureDirectory(cleanRemoteRoot);
    if (cancelToken?.isCancelled == true) throw Exception('Загрузка отменена');
    const maxEntries = 50000;
    final entities = <FileSystemEntity>[];
    await for (final entity in localDir.list(recursive: true, followLinks: false)) {
      if (cancelToken?.isCancelled == true) throw Exception('Загрузка отменена');
      if (entities.length >= maxEntries) {
        throw StateError('Папка содержит слишком много файлов (максимум $maxEntries)');
      }
      entities.add(entity);
    }
    final dirs = entities.whereType<Directory>().toList();
    final files = entities.whereType<File>().toList();

    List<String> relativeSegments(String childPath) {
      final rel = p.relative(childPath, from: localDirPath);
      return p.split(rel).where((s) => s.isNotEmpty).toList();
    }

    // Create remote directories preserving hierarchy
    dirs.sort((a, b) => a.path.length.compareTo(b.path.length));
    for (final dir in dirs) {
      if (cancelToken?.isCancelled == true) throw Exception('Загрузка отменена');
      final segs = relativeSegments(dir.path);
      if (segs.any((s) => s == '..' || s == '.' || s.contains('\u0000') || s.contains('/'))) continue;
      final targetRemoteDir = '$cleanRemoteRoot/${segs.join('/')}';
      await ensureDirectory(targetRemoteDir);
    }

    // Upload each file
    final totalFiles = files.length;
    for (int i = 0; i < files.length; i++) {
      if (cancelToken?.isCancelled == true) throw Exception('Загрузка отменена');
      final f = files[i];
      final segs = relativeSegments(f.path);
      if (segs.any((s) => s == '..' || s == '.' || s.contains('\u0000') || s.contains('/'))) continue;
      final targetRemoteFile = '$cleanRemoteRoot/${segs.join('/')}';
      await uploadFile(
        f.path,
        targetRemoteFile,
        cancelToken: cancelToken,
        onProgress: (sent, total) {
          onProgress?.call(p.basename(f.path), i + 1, totalFiles, sent, total);
        },
      );
    }
  }

  Future<void> downloadFile(
    String remotePath,
    String localPath, {
    void Function(int bytesRead, int totalBytes)? onProgress,
    SftpCancellationToken? cancelToken,
  }) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (cancelToken?.isCancelled == true) throw Exception('Скачивание отменено');
    if (remotePath.contains('\u0000') || localPath.contains('\u0000')) {
      throw ArgumentError('Некорректный путь файла');
    }
    if (FileSystemEntity.typeSync(localPath, followLinks: false) == FileSystemEntityType.link) {
      throw StateError('Локальный путь является символической ссылкой');
    }

    final file = await _sftp!.open(remotePath, mode: SftpFileOpenMode.read).timeout(const Duration(seconds: 15));
    try {
      final stat = await file.stat().timeout(const Duration(seconds: 10));
      final totalBytes = stat.size ?? 0;
      const maxDownloadBytes = 10 * 1024 * 1024 * 1024; // 10 GiB safety cap

      final localTempPath = '$localPath.clavis_tmp_${_randomToken()}';
      final tempFile = File(localTempPath);
      await tempFile.create(exclusive: true);
      RandomAccessFile? raf;

      int bytesRead = 0;
      bool success = false;
      try {
        raf = await tempFile.open(mode: FileMode.writeOnly);
        int lastReportTime = 0;

        await for (final chunk in file
            .read(
              chunkSize: 32 * 1024,
              maxPendingRequests: 8,
            )
            .timeout(const Duration(seconds: 60))) {
          if (cancelToken?.isCancelled == true) {
            throw Exception('Скачивание отменено');
          }
          bytesRead += chunk.length;
          if (bytesRead > maxDownloadBytes || (totalBytes > 0 && bytesRead > totalBytes)) {
            throw Exception('Размер скачиваемого файла превышает допустимый предел');
          }
          await raf.writeFrom(chunk);

          final now = DateTime.now().millisecondsSinceEpoch;
          if (bytesRead == totalBytes || now - lastReportTime >= 50) {
            lastReportTime = now;
            onProgress?.call(bytesRead, totalBytes);
          }
        }
        await raf.flush();
        if (totalBytes > 0 && bytesRead != totalBytes) {
          throw Exception('Неполная загрузка файла ($bytesRead/$totalBytes байт)');
        }
        success = true;
      } finally {
        try {
          await raf?.close();
        } catch (_) {}
        if (!success) {
          try {
            if (await tempFile.exists()) await tempFile.delete();
          } catch (_) {}
        }
      }

      // Atomic replace without touching pre-existing localPath on error/cancel
      if (FileSystemEntity.typeSync(localPath, followLinks: false) == FileSystemEntityType.link) {
        try {
          await tempFile.delete();
        } catch (_) {}
        throw StateError('Локальный путь является символической ссылкой');
      }
      await tempFile.rename(localPath);
    } finally {
      try {
        await file.close().timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
  }

  Future<void> renameItem(String oldPath, String newPath) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (oldPath.contains('\u0000') || newPath.contains('\u0000')) {
      throw ArgumentError('Некорректный путь файла');
    }
    if (isCriticalOrRootPath(oldPath) || isCriticalOrRootPath(newPath)) {
      throw ArgumentError('Переименование корневой или системной директории запрещено');
    }
    await _sftp!.rename(oldPath, newPath).timeout(const Duration(seconds: 15));
  }

  Future<SftpFileAttrs> getFileStat(String remotePath) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (remotePath.contains('\u0000')) {
      throw ArgumentError('Некорректный путь файла');
    }
    return await _sftp!.stat(remotePath).timeout(const Duration(seconds: 10));
  }

  Future<void> createFolder(String remotePath) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (remotePath.contains('\u0000')) {
      throw ArgumentError('Некорректный путь каталога');
    }
    await _sftp!.mkdir(remotePath).timeout(const Duration(seconds: 15));
  }

  static String sanitizeFileName(String name) {
    var clean = name.replaceAll(_unsafeComponentChars, '');
    clean = clean.replaceAll('\\', '/');
    clean = clean.split('/').last;
    clean = clean.replaceAll(RegExp(r'^\.+'), '');
    clean = clean.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    clean = clean.replaceAll(RegExp(r'[\. ]+$'), '').trim();
    if (clean.isEmpty) {
      clean = 'file_${DateTime.now().millisecondsSinceEpoch}';
    }
    // Cap length to avoid Windows MAX_PATH failures while preserving extension
    if (clean.length > 200) {
      final dotIdx = clean.lastIndexOf('.');
      if (dotIdx > 0 && clean.length - dotIdx <= 20) {
        final ext = clean.substring(dotIdx);
        clean = '${clean.substring(0, 200 - ext.length)}$ext';
      } else {
        clean = clean.substring(0, 200);
      }
    }
    // Protect against Windows reserved DOS device names (CON, PRN, AUX, NUL, COM0-9, LPT0-9, CONIN$, CONOUT$)
    final baseName = clean.split('.').first.trim().toUpperCase();
    if (RegExp(r'^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9]|CONIN\$|CONOUT\$)$').hasMatch(baseName)) {
      clean = '_$clean';
    }
    return clean;
  }

  static String renamedPath(String path, String newName) {
    if (!_isSafePathComponent(newName)) {
      throw ArgumentError('Некорректное имя файла');
    }
    final slash = path.lastIndexOf('/');
    return slash < 0 ? newName : '${path.substring(0, slash + 1)}$newName';
  }

  static const Set<String> _criticalSystemPaths = {
    '/',
    '/bin',
    '/boot',
    '/dev',
    '/etc',
    '/home',
    '/lib',
    '/lib64',
    '/media',
    '/mnt',
    '/opt',
    '/proc',
    '/root',
    '/run',
    '/sbin',
    '/srv',
    '/sys',
    '/tmp',
    '/usr',
    '/var',
  };

  static bool isCriticalOrRootPath(String path) {
    final clean = path.trim().replaceAll('\\', '/');
    if (clean == '/' || clean.isEmpty || clean.contains('\u0000')) return true;
    if (RegExp(r'^/?[a-zA-Z]:/?$').hasMatch(clean)) return true;
    final normalized = normalizeRemotePath(clean);
    if (normalized == '/' || normalized.isEmpty) return true;
    if (RegExp(r'^/?[a-zA-Z]:/?$').hasMatch(normalized)) return true;
    if (_criticalSystemPaths.contains(normalized.toLowerCase())) return true;
    if (RegExp(r'^/(?:[a-z]:/(?:windows|users|program files|program files \(x86\)|programdata)|system|users|library)$', caseSensitive: false)
        .hasMatch(normalized)) {
      return true;
    }
    return false;
  }

  static String normalizeRemotePath(String path) {
    var p = path.trim().replaceAll('\\', '/');
    while (p.contains('//')) {
      p = p.replaceAll('//', '/');
    }
    final segments = <String>[];
    for (final seg in p.split('/')) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (segments.isNotEmpty) segments.removeLast();
      } else {
        segments.add(seg);
      }
    }
    return '/${segments.join('/')}';
  }

  Future<void> deleteItem(String remotePath, bool isDirectory) async {
    if (_sftp == null) throw Exception('SFTP не подключен');
    if (isCriticalOrRootPath(remotePath)) {
      throw ArgumentError('Удаление корневой или системной директории запрещено');
    }
    final normalized = normalizeRemotePath(remotePath);
    if (isCriticalOrRootPath(normalized)) {
      throw ArgumentError('Удаление корневой или системной директории запрещено');
    }

    if (isDirectory) {
      // Fail closed if lstat fails so symlinks are never silently traversed
      final stat = await _sftp!.stat(normalized, followLink: false).timeout(const Duration(seconds: 10));
      if (stat.isSymbolicLink) {
        await _sftp!.remove(normalized).timeout(const Duration(seconds: 15));
        return;
      }
      await _deleteDirectoryRecursive(normalized);
    } else {
      await _sftp!.remove(normalized).timeout(const Duration(seconds: 15));
    }
  }

  static final RegExp _unsafeComponentChars = RegExp(
    r'[\x00-\x1F\x7F-\x9F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]',
  );

  static bool _isSafePathComponent(String name) =>
      name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !name.contains('/') &&
      !name.contains('\\') &&
      !_unsafeComponentChars.hasMatch(name);

  Future<void> _deleteDirectoryRecursive(
    String dirPath, {
    Set<String>? visited,
    int depth = 0,
  }) async {
    if (_sftp == null) return;
    if (isCriticalOrRootPath(dirPath)) {
      throw ArgumentError('Удаление корневой директории запрещено');
    }
    final normalized = normalizeRemotePath(dirPath);
    if (isCriticalOrRootPath(normalized)) {
      throw ArgumentError('Удаление корневой директории запрещено');
    }

    final visitedPaths = visited ?? <String>{};
    if (visitedPaths.contains(normalized) || depth > 32) {
      throw StateError('Обнаружена циклическая ссылка или превышена глубина рекурсии');
    }
    visitedPaths.add(normalized);

    final items = await _sftp!.listdir(normalized).timeout(const Duration(seconds: 15));
    for (final item in items) {
      if (item.filename == '.' || item.filename == '..') continue;
      if (!_isSafePathComponent(item.filename)) {
        throw FormatException('Unsafe path component received from SFTP server');
      }
      final fullChildPath = normalized.endsWith('/')
          ? '$normalized${item.filename}'
          : '$normalized/${item.filename}';

      // Fail closed on lstat so symlinks cannot bypass traversal protections
      final lstat = await _sftp!.stat(fullChildPath, followLink: false).timeout(const Duration(seconds: 10));
      if (lstat.isSymbolicLink) {
        await _sftp!.remove(fullChildPath).timeout(const Duration(seconds: 15));
      } else if (lstat.isDirectory) {
        await _deleteDirectoryRecursive(
          fullChildPath,
          visited: visitedPaths,
          depth: depth + 1,
        );
      } else {
        await _sftp!.remove(fullChildPath).timeout(const Duration(seconds: 15));
      }
    }
    await _sftp!.rmdir(normalized).timeout(const Duration(seconds: 15));
  }

  void disconnect() => unawaited(_close());

  Future<void> _close() async {
    _connectionId++;
    final channel = _sftp;
    final client = _ownsClient ? _client : null;
    _sftp = null;
    _client = null;
    _ownsClient = false;
    // Allow the peer to acknowledge EOF before closing the transport.
    try {
      await channel?.close().timeout(const Duration(milliseconds: 500));
    } catch (_) {}
    try {
      await client?.close();
    } catch (_) {}
  }
}
