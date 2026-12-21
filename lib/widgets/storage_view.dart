import 'dart:io';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../l10n/app_localizations.dart';
import '../models/ssh_host.dart';
import '../services/sftp_service.dart';
import '../theme/clavis_theme.dart';
import 'workspace_components.dart';

class StorageView extends StatefulWidget {
  final List<SshHost> hosts;

  final VoidCallback? onAddHost;

  const StorageView({super.key, required this.hosts, this.onAddHost});

  @override
  State<StorageView> createState() => StorageViewState();
}

class StorageViewState extends State<StorageView> with SingleTickerProviderStateMixin {
  SftpWorker _sftp = SftpWorker();
  int _listingId = 0;
  final TextEditingController _pathController = TextEditingController(text: '/');
  String? _selectedHostId;
  String _currentPath = '/';
  List<SftpEntry> _entries = [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _isCopiedPath = false;
  bool _isDragging = false;

  // Sorting
  String _sortColumn = 'name'; // 'name', 'size', 'modified'
  bool _sortAscending = true;

  // Selection mode state
  bool _isSelectionMode = false;
  final Set<String> _selectedPaths = <String>{};

  // Transfer / Download state (isolated ValueNotifier to prevent whole-screen rebuilds)
  final ValueNotifier<_StorageTransferState?> _transferNotifier = ValueNotifier(null);
  SftpCancellationToken? _currentTransferCancelToken;
  bool _isTransferActive = false;

  void _updateTransfer(String? message, double? progress) {
    if (!mounted) return;
    if (message == null) {
      _transferNotifier.value = null;
    } else {
      _transferNotifier.value = _StorageTransferState(message: message, progress: progress);
    }
  }

  void _cancelCurrentTransfer() {
    if (_currentTransferCancelToken != null && !_currentTransferCancelToken!.isCancelled) {
      _currentTransferCancelToken!.cancel();
      _updateTransfer('Отмена переноса...', null);
    } else {
      _updateTransfer(null, null);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.hosts.isNotEmpty) {
      _selectedHostId = widget.hosts.first.id;
      _currentPath = '/';
      _connectAndLoad();
    }
  }

  @override
  void didUpdateWidget(covariant StorageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hosts.isEmpty) {
      _currentTransferCancelToken?.cancel();
      _listingId++;
      _sftp.disconnect();
      _selectedHostId = null;
      _currentPath = '/';
      _entries = [];
      _selectedPaths.clear();
      _errorMessage = null;
      return;
    }
    final hasCurrent = widget.hosts.any((h) => h.id == _selectedHostId);
    if (!hasCurrent && widget.hosts.isNotEmpty) {
      _selectedHostId = widget.hosts.first.id;
      _currentPath = '/';
      _connectAndLoad();
    }
  }

  @override
  void dispose() {
    _currentTransferCancelToken?.cancel();
    _transferNotifier.dispose();
    _pathController.dispose();
    _sftp.disconnect();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    final loc = AppLocalizations.of(context);
    final b = loc?.storageByteUnitB ?? 'Б';
    final kb = loc?.storageByteUnitKB ?? 'КБ';
    final mb = loc?.storageByteUnitMB ?? 'МБ';
    final gb = loc?.storageByteUnitGB ?? 'ГБ';
    if (bytes < 1024) return '$bytes $b';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} $kb';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} $mb';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} $gb';
  }

  String _formatSftpError(dynamic e, {String action = 'операции'}) {
    final str = e.toString();
    if (str.contains('code 4') || str.contains('Failure')) {
      return 'Ошибка $action: элемент с таким именем уже существует или защищён системой (код 4).';
    }
    if (str.contains('code 3') || str.contains('Permission')) {
      return 'Отказано в доступе: недостаточно прав для $action.';
    }
    if (str.contains('code 2') || str.contains('NoSuchFile')) {
      return 'Файл или директория не найдена на сервере.';
    }
    if (str.contains('code 11') || str.contains('AlreadyExists')) {
      return 'Элемент с таким именем уже существует.';
    }
    return e.toString().replaceFirst('Exception: ', '').replaceFirst('SftpStatusError: ', '');
  }

  List<SftpEntry> get _sortedEntries {
    final list = List<SftpEntry>.from(_entries);
    list.sort((a, b) {
      // Folders always grouped on top
      if (a.isDirectory && !b.isDirectory) return -1;
      if (!a.isDirectory && b.isDirectory) return 1;

      int cmp = 0;
      switch (_sortColumn) {
        case 'size':
          cmp = a.size.compareTo(b.size);
          break;
        case 'modified':
          final aTime = a.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bTime = b.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
          cmp = aTime.compareTo(bTime);
          break;
        case 'name':
        default:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          break;
      }
      return _sortAscending ? cmp : -cmp;
    });
    return list;
  }

  void _toggleSort(String column) {
    setState(() {
      if (_sortColumn == column) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumn = column;
        _sortAscending = true;
      }
    });
  }

  /// Opens a saved server without resetting an existing tab's directory.
  bool openHost(String id, {bool reconnect = false}) {
    if (!widget.hosts.any((host) => host.id == id)) return false;
    if (_selectedHostId == id && !reconnect) return true;
    if (_isTransferActive) {
      final loc = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(loc?.storageBusy ?? 'Дождитесь завершения передачи файлов'),
      ));
      return false;
    }
    _selectedHostId = id;
    _currentPath = '/';
    _pathController.text = _currentPath;
    _connectAndLoad();
    return true;
  }

  Future<void> _connectAndLoad() async {
    final host = widget.hosts.where((h) => h.id == _selectedHostId).firstOrNull ??
        widget.hosts.firstOrNull;
    if (host == null) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Нет доступных серверов';
        _entries = [];
      });
      return;
    }
    _selectedHostId = host.id;
    final listingId = ++_listingId;
    _currentTransferCancelToken?.cancel();
    _sftp.disconnect();
    // Pending operations keep their old, disconnected service instance.
    _sftp = SftpWorker();
    _entries = [];

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _selectedPaths.clear();
      _isSelectionMode = false;
    });

    try {
      await _sftp.connect(host);
      if (!mounted || listingId != _listingId) return;
      final list = await _sftp.listDirectory(_currentPath);
      if (mounted && listingId == _listingId) {
        setState(() {
          _entries = list;
          _isLoading = false;
          _pathController.text = _currentPath;
        });
      }
    } catch (e) {
      if (mounted && listingId == _listingId) {
        setState(() {
          _isLoading = false;
          _errorMessage = _formatSftpError(e, action: 'подключения');
        });
      }
    }
  }

  Future<void> _navigateTo(String path) async {
    if (!mounted) return;
    final listingId = ++_listingId;
    final cleanPath = path.trim().isEmpty ? '/' : path.trim();
    setState(() {
      _isLoading = true;
      _currentPath = cleanPath;
      _pathController.text = cleanPath;
      _errorMessage = null;
      _selectedPaths.clear();
      _isSelectionMode = false;
    });

    try {
      final list = await _sftp.listDirectory(_currentPath);
      if (mounted && listingId == _listingId) {
        setState(() {
          _entries = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted && listingId == _listingId) {
        setState(() {
          _isLoading = false;
          _errorMessage = _formatSftpError(e, action: 'загрузки списка');
        });
      }
    }
  }

  void _navigateUp() {
    if (_currentPath == '/' || _currentPath.isEmpty) return;
    final parts = _currentPath.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isNotEmpty) parts.removeLast();
    final parent = parts.isEmpty ? '/' : '/${parts.join('/')}';
    _navigateTo(parent);
  }

  void _copyPath() {
    final textToCopy = _pathController.text.isNotEmpty ? _pathController.text : _currentPath;
    Clipboard.setData(ClipboardData(text: textToCopy));
    setState(() => _isCopiedPath = true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 1),
          backgroundColor: ClavisTheme.surface2,
          content: Text(
            AppLocalizations.of(context)?.storagePathCopied(textToCopy) ?? 'Путь скопирован: $textToCopy',
            style: TextStyle(color: ClavisTheme.text1, fontSize: 12),
          ),
        ),
      );
    }
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isCopiedPath = false);
    });
  }

  Future<void> _pickAndUploadFiles() async {
    if (_isTransferActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ClavisTheme.surface2,
          content: Text('Уже выполняется передача файлов. Дождитесь завершения или отмените её.', style: TextStyle(color: ClavisTheme.text1)),
        ),
      );
      return;
    }

    final session = _sftp;
    final destination = _currentPath;
    _isTransferActive = true;
    try {
      final files = await FilePicker.pickFiles();
      if (!mounted || session != _sftp || !session.isConnected) return;
      if (files.isEmpty) return;

      final validFiles = files.where((f) => f.path != null && f.path!.isNotEmpty).toList();
      if (validFiles.isEmpty) return;

      _currentTransferCancelToken = SftpCancellationToken();
      _updateTransfer('Подготовка к загрузке...', 0.0);

      final totalFiles = validFiles.length;
      for (int i = 0; i < totalFiles; i++) {
        if (session != _sftp || !session.isConnected || _currentTransferCancelToken!.isCancelled) break;
        final file = validFiles[i];
        final safeName = SftpService.sanitizeFileName(file.name);
        if (safeName.isEmpty || safeName == '.' || safeName == '..') continue;
        final remoteDest = destination.endsWith('/')
            ? '$destination$safeName'
            : '$destination/$safeName';

        _updateTransfer('Загрузка [${i + 1}/$totalFiles]: «$safeName»', i / totalFiles);

        await session.uploadFile(
          file.path!,
          remoteDest,
          cancelToken: _currentTransferCancelToken,
          onProgress: (sent, total) {
            if (total > 0 && !_currentTransferCancelToken!.isCancelled) {
              final overallProg = (i + (sent / total)) / totalFiles;
              _updateTransfer(
                'Загрузка [${i + 1}/$totalFiles]: «$safeName» (${(overallProg * 100).toInt()}%)',
                overallProg,
              );
            }
          },
        );
      }

      if (_currentTransferCancelToken?.isCancelled == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: ClavisTheme.surface2,
              content: Text('Загрузка отменена', style: TextStyle(color: ClavisTheme.text1)),
            ),
          );
        }
      }

      _updateTransfer(null, null);
      if (mounted) {
        _navigateTo(_currentPath);
      }
    } catch (e) {
      _updateTransfer(null, null);
      if (mounted && _currentTransferCancelToken?.isCancelled != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface2,
            content: Text('▲ ${_formatSftpError(e, action: "загрузки")}', style: TextStyle(color: ClavisTheme.text1)),
          ),
        );
      }
    } finally {
      _isTransferActive = false;
      _currentTransferCancelToken = null;
    }
  }

  Future<void> _pickAndUploadFolder() async {
    if (_isTransferActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ClavisTheme.surface2,
          content: Text('Уже выполняется передача файлов. Дождитесь завершения или отмените её.', style: TextStyle(color: ClavisTheme.text1)),
        ),
      );
      return;
    }

    try {
      final session = _sftp;
      final folderPath = await FilePicker.getDirectoryPath();
      if (!mounted || session != _sftp || !session.isConnected || _isTransferActive) return;
      if (folderPath == null || folderPath.isEmpty) return;
      await _uploadDirectory(folderPath);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface2,
            content: Text('▲ ${_formatSftpError(e, action: "загрузки папки")}', style: TextStyle(color: ClavisTheme.text1)),
          ),
        );
      }
    }
  }

  Future<void> _uploadDirectory(String localDirPath) async {
    final folderName = SftpService.sanitizeFileName(p.basename(localDirPath));
    if (folderName.isEmpty || folderName == '.' || folderName == '..') return;
    final remoteDest = _currentPath.endsWith('/')
        ? '$_currentPath$folderName'
        : '$_currentPath/$folderName';

    _isTransferActive = true;
    _currentTransferCancelToken = SftpCancellationToken();
    _updateTransfer('Подготовка папки «$folderName»...', 0.0);

    try {
      await _sftp.uploadDirectory(
        localDirPath,
        remoteDest,
        cancelToken: _currentTransferCancelToken,
        onProgress: (currentFile, fileIndex, totalFiles, sent, total) {
          if (!_currentTransferCancelToken!.isCancelled) {
            final fraction = total > 0 ? sent / total : 1.0;
            final prog = totalFiles > 0 ? (fileIndex - 1 + fraction) / totalFiles : 0.0;
            _updateTransfer('Папка «$folderName» [$fileIndex/$totalFiles]: $currentFile', prog);
          }
        },
      );

      if (_currentTransferCancelToken?.isCancelled == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: ClavisTheme.surface2,
              content: Text('Загрузка папки отменена', style: TextStyle(color: ClavisTheme.text1)),
            ),
          );
        }
      }

      _updateTransfer(null, null);
      if (mounted) {
        _navigateTo(_currentPath);
      }
    } catch (e) {
      _updateTransfer(null, null);
      if (mounted && _currentTransferCancelToken?.isCancelled != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface2,
            content: Text('▲ ${_formatSftpError(e, action: "загрузки папки")}', style: TextStyle(color: ClavisTheme.text1)),
          ),
        );
      }
    } finally {
      _isTransferActive = false;
      _currentTransferCancelToken = null;
    }
  }

  Future<void> _handleDroppedItems(List<dynamic> droppedItems) async {
    if (droppedItems.isEmpty || !_sftp.isConnected) return;
    if (_isTransferActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ClavisTheme.surface2,
          content: Text('Уже выполняется передача файлов. Дождитесь завершения или отмените её.', style: TextStyle(color: ClavisTheme.text1)),
        ),
      );
      return;
    }

    final session = _sftp;
    final destination = _currentPath;
    _isTransferActive = true;
    _currentTransferCancelToken = SftpCancellationToken();
    _updateTransfer('Подготовка к загрузке...', 0.0);

    try {
      final total = droppedItems.length;
      for (int i = 0; i < total; i++) {
        if (session != _sftp || !session.isConnected || _currentTransferCancelToken!.isCancelled) break;
        final item = droppedItems[i];
        final String localPath = item.path ?? '';
        if (localPath.isEmpty) continue;

        final type = await FileSystemEntity.type(localPath, followLinks: false);
        if (!mounted || session != _sftp || !session.isConnected || _currentTransferCancelToken!.isCancelled) break;
        if (type == FileSystemEntityType.directory) {
          final dirName = SftpService.sanitizeFileName(p.basename(localPath));
          if (dirName.isEmpty || dirName == '.' || dirName == '..') continue;
          final targetRemoteDir = destination.endsWith('/')
              ? '$destination$dirName'
              : '$destination/$dirName';

          await session.uploadDirectory(
            localPath,
            targetRemoteDir,
            cancelToken: _currentTransferCancelToken,
            onProgress: (currentFile, fileIndex, totalFiles, sent, totalBytes) {
              if (!_currentTransferCancelToken!.isCancelled) {
                final fraction = totalBytes > 0 ? sent / totalBytes : 1.0;
                final folder = totalFiles > 0 ? (fileIndex - 1 + fraction) / totalFiles : 0.0;
                final prog = (i + folder) / total;
                _updateTransfer('Загрузка [${i + 1}/$total]: $currentFile', prog);
              }
            },
          );
        } else if (type == FileSystemEntityType.file) {
          final fileName = SftpService.sanitizeFileName(p.basename(localPath));
          if (fileName.isEmpty || fileName == '.' || fileName == '..') continue;
          final remoteDest = destination.endsWith('/')
              ? '$destination$fileName'
              : '$destination/$fileName';

          _updateTransfer('Загрузка [${i + 1}/$total]: «$fileName»', i / total);

          await session.uploadFile(
            localPath,
            remoteDest,
            cancelToken: _currentTransferCancelToken,
            onProgress: (sent, totalBytes) {
              if (totalBytes > 0 && !_currentTransferCancelToken!.isCancelled) {
                final overallProg = (i + (sent / totalBytes)) / total;
                _updateTransfer(
                  'Загрузка [${i + 1}/$total]: «$fileName» (${(overallProg * 100).toInt()}%)',
                  overallProg,
                );
              }
            },
          );
        } else {
          throw StateError('Перенос ссылок и специальных файлов не поддерживается');
        }
      }

      if (_currentTransferCancelToken?.isCancelled == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: ClavisTheme.surface2,
              content: Text('Перенос файлов отменён', style: TextStyle(color: ClavisTheme.text1)),
            ),
          );
        }
      }

      _updateTransfer(null, null);
      if (mounted) {
        _navigateTo(_currentPath);
      }
    } catch (e) {
      _updateTransfer(null, null);
      if (mounted && _currentTransferCancelToken?.isCancelled != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface2,
            content: Text('▲ ${_formatSftpError(e, action: "перетаскивания")}', style: TextStyle(color: ClavisTheme.text1)),
          ),
        );
      }
    } finally {
      _isTransferActive = false;
      _currentTransferCancelToken = null;
    }
  }

  Future<void> _downloadSingleFile(SftpEntry entry) async {
    if (_isTransferActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ClavisTheme.surface2,
          content: Text('Уже выполняется передача файлов. Дождитесь завершения или отмените её.', style: TextStyle(color: ClavisTheme.text1)),
        ),
      );
      return;
    }

    final session = _sftp;
    _isTransferActive = true;
    try {
      final targetFolder = await FilePicker.getDirectoryPath();
      if (!mounted || session != _sftp || !session.isConnected || targetFolder == null) return;

      final safeName = SftpService.sanitizeFileName(entry.name);
      var localDest = '$targetFolder/$safeName';
      if (File(localDest).existsSync()) {
        final dotIdx = safeName.lastIndexOf('.');
        final base = dotIdx != -1 ? safeName.substring(0, dotIdx) : safeName;
        final ext = dotIdx != -1 ? safeName.substring(dotIdx) : '';
        int counter = 1;
        while (File('$targetFolder/$base ($counter)$ext').existsSync()) {
          counter++;
        }
        localDest = '$targetFolder/$base ($counter)$ext';
      }

      _currentTransferCancelToken = SftpCancellationToken();

      _updateTransfer(
        AppLocalizations.of(context)?.storageDownloadStatus(safeName) ?? 'Скачивание «$safeName»...',
        0.0,
      );

      await _sftp.downloadFile(
        entry.fullPath,
        localDest,
        cancelToken: _currentTransferCancelToken,
        onProgress: (sent, total) {
          if (total > 0 && !_currentTransferCancelToken!.isCancelled) {
            final prog = sent / total;
            _updateTransfer(
              'Скачивание «$safeName»: ${_formatBytes(sent)} / ${_formatBytes(total)} (${(prog * 100).toInt()}%)',
              prog,
            );
          }
        },
      );

      if (_currentTransferCancelToken?.isCancelled == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: ClavisTheme.surface2,
              content: Text('Скачивание отменено', style: TextStyle(color: ClavisTheme.text1)),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface2,
            content: Text(
              AppLocalizations.of(context)?.storageFileSaved(localDest) ?? 'Файл успешно сохранён: $localDest',
              style: TextStyle(color: ClavisTheme.text1),
            ),
          ),
        );
      }

      _updateTransfer(null, null);
    } catch (e) {
      _updateTransfer(null, null);
      if (mounted && _currentTransferCancelToken?.isCancelled != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface2,
            content: Text('▲ ${_formatSftpError(e, action: "скачивания")}', style: TextStyle(color: ClavisTheme.text1)),
          ),
        );
      }
    } finally {
      _isTransferActive = false;
      _currentTransferCancelToken = null;
    }
  }

  Future<void> _downloadSelectedFiles() async {
    if (_selectedPaths.isEmpty) return;
    if (_isTransferActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ClavisTheme.surface2,
          content: Text('Уже выполняется передача файлов. Дождитесь завершения или отмените её.', style: TextStyle(color: ClavisTheme.text1)),
        ),
      );
      return;
    }

    final session = _sftp;
    _isTransferActive = true;
    try {
      final targetFolder = await FilePicker.getDirectoryPath();
      if (!mounted || session != _sftp || !session.isConnected || targetFolder == null) return;

      final itemsToDownload = _entries
          .where((e) => _selectedPaths.contains(e.fullPath) && !e.isDirectory)
          .toList();

      if (itemsToDownload.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: ClavisTheme.surface2,
              content: Text(
                AppLocalizations.of(context)?.storageErrDirsNotSupported ??
                    'Выбраны только папки. Скачивание каталогов целиком не поддерживается.',
                style: TextStyle(color: ClavisTheme.text1),
              ),
            ),
          );
        }
        return;
      }

      _currentTransferCancelToken = SftpCancellationToken();

      _updateTransfer(
        AppLocalizations.of(context)?.storageBatchPreparing(itemsToDownload.length) ??
            'Подготовка к скачиванию ${itemsToDownload.length} файлов...',
        0.0,
      );

      int successCount = 0;
      int failCount = 0;
      int finished = 0;
      for (final item in itemsToDownload) {
        if (!mounted || session != _sftp) break;
        if (!_sftp.isConnected || _currentTransferCancelToken!.isCancelled) break;
        final safeName = SftpService.sanitizeFileName(item.name);
        var localDest = '$targetFolder/$safeName';
        if (File(localDest).existsSync()) {
          final dotIdx = safeName.lastIndexOf('.');
          final base = dotIdx != -1 ? safeName.substring(0, dotIdx) : safeName;
          final ext = dotIdx != -1 ? safeName.substring(dotIdx) : '';
          int counter = 1;
          while (File('$targetFolder/$base ($counter)$ext').existsSync()) {
            counter++;
          }
          localDest = '$targetFolder/$base ($counter)$ext';
        }

        _updateTransfer(
          AppLocalizations.of(context)?.storageBatchDownloading(
                finished + 1,
                itemsToDownload.length,
                safeName,
              ) ??
              'Скачивание [${finished + 1}/${itemsToDownload.length}]: «$safeName»',
          finished / itemsToDownload.length,
        );

        try {
          await _sftp.downloadFile(
            item.fullPath,
            localDest,
            cancelToken: _currentTransferCancelToken,
            onProgress: (sent, total) {
              if (total > 0 && !_currentTransferCancelToken!.isCancelled) {
                final overallProg = (finished + (sent / total)) / itemsToDownload.length;
                _updateTransfer(
                  'Скачивание [${finished + 1}/${itemsToDownload.length}]: «$safeName» (${(overallProg * 100).toInt()}%)',
                  overallProg,
                );
              }
            },
          );
          successCount++;
        } catch (e) {
          failCount++;
          debugPrint('[StorageView] Error downloading file: ${e.runtimeType}');
        }
        finished++;
      }

      if (_currentTransferCancelToken?.isCancelled == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: ClavisTheme.surface2,
              content: Text('Пакетное скачивание отменено', style: TextStyle(color: ClavisTheme.text1)),
            ),
          );
        }
      }

      _updateTransfer(null, null);
      if (mounted) {
        setState(() {
          _selectedPaths.clear();
          _isSelectionMode = false;
        });
        final loc = AppLocalizations.of(context);
        final msg = failCount > 0
            ? (loc?.storageBatchDone(successCount, failCount) ??
                'Скачивание завершено: сохранено $successCount, с ошибкой: $failCount')
            : (loc?.storageBatchSuccess(successCount, targetFolder) ??
                'Успешно скачано файлов: $successCount в $targetFolder');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface2,
            content: Text(msg, style: TextStyle(color: ClavisTheme.text1)),
          ),
        );
      }
    } catch (e) {
      _updateTransfer(null, null);
      if (mounted && _currentTransferCancelToken?.isCancelled != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ClavisTheme.surface2,
            content: Text('▲ ${_formatSftpError(e, action: "пакетного скачивания")}', style: TextStyle(color: ClavisTheme.text1)),
          ),
        );
      }
    } finally {
      _isTransferActive = false;
      _currentTransferCancelToken = null;
    }
  }

  void _confirmDeleteSelected() {
    if (_selectedPaths.isEmpty) return;
    final count = _selectedPaths.length;
    final confirmCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(ctx);
          final word = (loc?.wordDelete ?? 'УДАЛИТЬ').toUpperCase();
          final input = confirmCtrl.text.trim().toUpperCase();
          final isConfirmed = input == 'УДАЛИТЬ' || input == 'DELETE' || input == word;

          Future<void> executeDelete() async {
            Navigator.of(ctx).pop();
            setState(() => _isLoading = true);
            final itemsToDelete = _entries.where((e) => _selectedPaths.contains(e.fullPath)).toList();
            final session = _sftp;
            int failed = 0;
            for (final item in itemsToDelete) {
              if (!mounted || session != _sftp) return;
              try {
                await _sftp.deleteItem(item.fullPath, item.isDirectory);
              } catch (e) {
                failed++;
                debugPrint('[StorageView] Error deleting item: ${e.runtimeType}');
              }
            }
            if (!mounted || session != _sftp) return;
            if (failed > 0) {
              final ru = Localizations.localeOf(this.context).languageCode == 'ru';
              ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(
                content: Text(ru ? 'Не удалось удалить объектов: $failed' : 'Failed to delete $failed items'),
              ));
            }
            _selectedPaths.clear();
            _isSelectionMode = false;
            _navigateTo(_currentPath);
          }

          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: ClavisTheme.border),
            ),
            child: Container(
              width: 420,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loc?.storageModalDeleteItemsTitle(count) ??
                        'Удалить $count ${count == 1 ? "элемент" : (count < 5 ? "элемента" : "элементов")}?',
                    style: const TextStyle(
                      color: ClavisTheme.text1,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    loc?.storageModalDeleteItemsMsg(count) ??
                        'Вы уверены, что хотите безвозвратно удалить выбранные элементы ($count шт.) с сервера? Это действие нельзя отменить.',
                    style: TextStyle(
                      color: ClavisTheme.text2,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    loc?.storageConfirmPrompt(word) ?? 'Для подтверждения введите слово «$word»:',
                    style: TextStyle(
                      color: ClavisTheme.text3,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: confirmCtrl,
                      autofocus: true,
                      cursorColor: ClavisTheme.fg,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(color: ClavisTheme.text1, fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: word,
                        hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 13),
                      ),
                      onChanged: (_) => setDlgState(() {}),
                      onSubmitted: (val) {
                        final submitted = val.trim().toUpperCase();
                        if (submitted == 'УДАЛИТЬ' || submitted == 'DELETE' || submitted == word) {
                          executeDelete();
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      ClavisPrimaryButton(
                        label: loc?.storageBtnDeleteCount(count) ?? 'Удалить ($count)',
                        onTap: isConfirmed ? executeDelete : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _confirmDelete(SftpEntry entry) {
    final confirmCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final loc = AppLocalizations.of(ctx);
          final word = (loc?.wordDelete ?? 'УДАЛИТЬ').toUpperCase();
          final input = confirmCtrl.text.trim().toUpperCase();
          final isConfirmed = input == 'УДАЛИТЬ' || input == 'DELETE' || input == word;

          Future<void> executeSingleDelete() async {
            Navigator.of(ctx).pop();
            try {
              await _sftp.deleteItem(entry.fullPath, entry.isDirectory);
              _navigateTo(_currentPath);
            } catch (e) {
              if (!mounted) return;
              ScaffoldMessenger.of(this.context).showSnackBar(
                SnackBar(
                  backgroundColor: ClavisTheme.surface2,
                  content: Text('▲ ${_formatSftpError(e, action: "удаления")}', style: TextStyle(color: ClavisTheme.text1)),
                ),
              );
            }
          }

          final itemType = entry.isDirectory
              ? (loc?.storageDeleteFolder ?? 'папку')
              : (loc?.storageDeleteFile ?? 'файл');

          return Dialog(
            backgroundColor: ClavisTheme.surface1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: ClavisTheme.border),
            ),
            child: Container(
              width: 420,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loc?.storageModalDeleteItemTitle(itemType) ??
                        (entry.isDirectory ? 'Удалить папку?' : 'Удалить файл?'),
                    style: const TextStyle(
                      color: ClavisTheme.text1,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    loc?.storageModalDeleteItemMsg(entry.name) ??
                        'Вы уверены, что хотите удалить «${entry.name}» с сервера? Это действие нельзя отменить.',
                    style: TextStyle(
                      color: ClavisTheme.text2,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    loc?.storageConfirmPrompt(word) ?? 'Для подтверждения введите слово «$word»:',
                    style: TextStyle(
                      color: ClavisTheme.text3,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: ClavisTheme.border),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    child: TextField(
                      controller: confirmCtrl,
                      autofocus: true,
                      cursorColor: ClavisTheme.fg,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(color: ClavisTheme.text1, fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: word,
                        hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 13),
                      ),
                      onChanged: (_) => setDlgState(() {}),
                      onSubmitted: (val) {
                        final submitted = val.trim().toUpperCase();
                        if (submitted == 'УДАЛИТЬ' || submitted == 'DELETE' || submitted == word) {
                          executeSingleDelete();
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClavisSecondaryButton(
                        label: loc?.btnCancel ?? 'Отмена',
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: ClavisTheme.space12),
                      ClavisPrimaryButton(
                        label: loc?.btnDelete ?? 'Удалить',
                        onTap: isConfirmed ? executeSingleDelete : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  bool _isKnownBinaryFile(String filename, int size) {
    if (size > 2 * 1024 * 1024) return true;
    final lower = filename.toLowerCase();
    const binaryExts = [
      '.img', '.old', '.iso', '.bin', '.gz', '.tar', '.zip', '.7z',
      '.zst', '.xz', '.bz2', '.so', '.deb', '.rpm', '.exe', '.dll',
      '.dat', '.db', '.sqlite', '.pyc', '.class', '.jar', '.apk'
    ];
    for (final ext in binaryExts) {
      if (lower.endsWith(ext)) return true;
    }
    return false;
  }

  void _showBinaryWarningDialog(SftpEntry entry) {
    showDialog(
      context: context,
      builder: (ctx) {
        final loc = AppLocalizations.of(ctx);
        return Dialog(
          backgroundColor: ClavisTheme.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: ClavisTheme.border),
          ),
          child: Container(
            width: 440,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.shield_outlined, size: 18, color: ClavisTheme.text1),
                    const SizedBox(width: 8),
                    Text(
                      loc?.storageModalBinaryTitle ?? 'Бинарный файл',
                      style: const TextStyle(color: ClavisTheme.text1, fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  loc?.storageModalBinaryMsg1(entry.name, entry.formattedSize) ??
                      'Файл «${entry.name}» (${entry.formattedSize}) является сжатым бинарным файлом или системным образом (не текстовый документ).',
                  style: TextStyle(color: ClavisTheme.text2, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 8),
                Text(
                  loc?.storageModalBinaryMsg2 ??
                      'Попытка открыть его во встроенном редакторе вызовет ошибку декодирования. Рекомендуется скачать файл на компьютер.',
                  style: TextStyle(color: ClavisTheme.text3, fontSize: 12),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ClavisSecondaryButton(
                      label: loc?.storageBtnClose ?? 'Закрыть',
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                    const SizedBox(width: ClavisTheme.space12),
                    ClavisPrimaryButton(
                      label: loc?.storageBtnDownloadToPc ?? 'Скачать на компьютер',
                      icon: Icons.download,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _downloadSingleFile(entry);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openFileEditor(SftpEntry entry) async {
    if (_isKnownBinaryFile(entry.name, entry.size)) {
      _showBinaryWarningDialog(entry);
      return;
    }

    setState(() => _isLoading = true);
    final session = _sftp;
    try {
      final content = await session.readTextFile(entry.fullPath);
      if (!mounted || session != _sftp) return;
      setState(() => _isLoading = false);

      final textCtrl = TextEditingController(text: content);
      bool isSaving = false;
      String? saveError;

      showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (context, setModalState) {
            return Dialog(
              backgroundColor: ClavisTheme.surface1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: ClavisTheme.border),
              ),
              child: Container(
                width: 760,
                height: 540,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.description_outlined, size: 16, color: ClavisTheme.text2),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.name,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ClavisTheme.text1),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => Navigator.of(ctx).pop(),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: ClavisTheme.surface2,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: ClavisTheme.border),
                              ),
                              child: Icon(Icons.close, size: 14, color: ClavisTheme.text2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ClavisTheme.bg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: ClavisTheme.border),
                        ),
                        child: TextField(
                          controller: textCtrl,
                          maxLines: null,
                          expands: true,
                          cursorColor: ClavisTheme.fg,
                          style: const TextStyle(fontSize: 13, color: ClavisTheme.text1, fontFamily: 'Consolas', height: 1.4),
                          decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                        ),
                      ),
                    ),
                    if (saveError != null) ...[
                      const SizedBox(height: 8),
                      Text(saveError!, style: TextStyle(color: ClavisTheme.mix(85), fontSize: 12)),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        ClavisSecondaryButton(
                          label: AppLocalizations.of(ctx)?.storageBtnClose ?? 'Закрыть',
                          onTap: () => Navigator.of(ctx).pop(),
                        ),
                        const SizedBox(width: ClavisTheme.space12),
                        ClavisPrimaryButton(
                          label: isSaving
                              ? (AppLocalizations.of(ctx)?.storageBtnSaving ?? 'Сохранение...')
                              : (AppLocalizations.of(ctx)?.storageBtnSaveToServer ?? 'Сохранить на сервер'),
                          onTap: isSaving
                              ? null
                              : () async {
                                  setModalState(() {
                                    isSaving = true;
                                    saveError = null;
                                  });
                                  try {
                                    await session.writeTextFile(entry.fullPath, textCtrl.text);
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                    _navigateTo(_currentPath);
                                  } catch (e) {
                                    if (!ctx.mounted) return;
                                    setModalState(() {
                                      isSaving = false;
                                      saveError = 'Ошибка сохранения: ${_formatSftpError(e, action: "сохранения")}';
                                    });
                                  }
                                },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ).then((_) {
        textCtrl.clear();
        textCtrl.dispose();
      });
    } catch (e) {
      if (!mounted || session != _sftp) return;
      setState(() => _isLoading = false);
      final errStr = e.toString().toLowerCase();
      if (e is FormatException || errStr.contains('utf') || errStr.contains('бинар')) {
        _showBinaryWarningDialog(entry);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_formatSftpError(e, action: 'чтения файла'))),
        );
      }
    }
  }

  void _showRenameDialog(SftpEntry entry) {
    final renameCtrl = TextEditingController(text: entry.name);
    showDialog(
      context: context,
      builder: (ctx) {
        final loc = AppLocalizations.of(ctx);
        return Dialog(
          backgroundColor: ClavisTheme.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: ClavisTheme.border),
          ),
          child: Container(
            width: 420,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc?.storageModalRenameTitle ?? 'Переименовать',
                  style: const TextStyle(color: ClavisTheme.text1, fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: ClavisTheme.border),
                  ),
                  alignment: Alignment.centerLeft,
                  child: TextField(
                    controller: renameCtrl,
                    cursorColor: ClavisTheme.fg,
                    style: const TextStyle(color: ClavisTheme.text1, fontSize: 13),
                    decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ClavisSecondaryButton(
                      label: loc?.btnCancel ?? 'Отмена',
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                    const SizedBox(width: ClavisTheme.space12),
                    ClavisPrimaryButton(
                      label: loc?.btnSave ?? 'Сохранить',
                      onTap: () async {
                        final newName = renameCtrl.text.trim();
                        if (newName.isNotEmpty && newName != entry.name) {
                          if (newName.contains('/') || newName.contains('\\') || newName.contains('..')) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: ClavisTheme.surface2,
                                content: Text(
                                  loc?.storageRenameNoSlashes ?? '▲ Имя не должно содержать слэшей и относительных путей.',
                                  style: TextStyle(color: ClavisTheme.text1, fontSize: 12),
                                ),
                              ),
                            );
                            return;
                          }
                          final exists = _entries.any((e) => e.name.toLowerCase() == newName.toLowerCase() && e.name != entry.name);
                          if (exists) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: ClavisTheme.surface2,
                                content: Text(
                                  loc?.storageRenameAlreadyExists(newName) ??
                                      '▲ Элемент «$newName» уже существует на сервере в этой папке.',
                                  style: TextStyle(color: ClavisTheme.text1, fontSize: 12),
                                ),
                              ),
                            );
                            return;
                          }
                        Navigator.of(ctx).pop();
                        final newPath = SftpService.renamedPath(entry.fullPath, newName);
                        try {
                          await _sftp.renameItem(entry.fullPath, newPath);
                          _navigateTo(_currentPath);
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(backgroundColor: ClavisTheme.surface2, content: Text('▲ ${_formatSftpError(e, action: "переименования")}', style: TextStyle(color: ClavisTheme.text1))),
                            );
                          }
                        }
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  ).then((_) => renameCtrl.dispose());
  }

  void _showMoveDialog(SftpEntry entry) {
    final moveCtrl = TextEditingController(text: _currentPath);
    showDialog(
      context: context,
      builder: (ctx) {
        final loc = AppLocalizations.of(ctx);
        return Dialog(
          backgroundColor: ClavisTheme.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: ClavisTheme.border),
          ),
          child: Container(
            width: 440,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc?.storageModalMoveTitle(entry.name) ?? 'Переместить «${entry.name}»',
                  style: const TextStyle(color: ClavisTheme.text1, fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Text(
                  loc?.storageModalMoveHint ?? 'Укажите целевую папку на сервере:',
                  style: TextStyle(color: ClavisTheme.text3, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: ClavisTheme.border),
                  ),
                  alignment: Alignment.centerLeft,
                  child: TextField(
                    controller: moveCtrl,
                    cursorColor: ClavisTheme.fg,
                    style: const TextStyle(color: ClavisTheme.text1, fontSize: 13, fontFamily: 'Consolas'),
                    decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ClavisSecondaryButton(
                      label: loc?.btnCancel ?? 'Отмена',
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                    const SizedBox(width: ClavisTheme.space12),
                    ClavisPrimaryButton(
                      label: loc?.storageBtnMove ?? 'Переместить',
                      onTap: () async {
                      final targetDir = moveCtrl.text.trim();
                      if (targetDir.isNotEmpty) {
                        Navigator.of(ctx).pop();
                        final normalized = SftpService.normalizeRemotePath(targetDir);
                        final cleanDir = normalized == '/' ? '' : normalized;
                        final safeEntryName = entry.name.replaceAll('/', '').replaceAll('\\', '');
                        final newPath = '$cleanDir/$safeEntryName';
                        if (entry.isDirectory && (newPath == entry.fullPath || newPath.startsWith('${entry.fullPath}/'))) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(backgroundColor: ClavisTheme.surface2, content: Text('▲ Нельзя переместить папку саму в себя', style: TextStyle(color: ClavisTheme.text1))),
                            );
                          }
                          return;
                        }
                        try {
                          await _sftp.renameItem(entry.fullPath, newPath);
                          _navigateTo(_currentPath);
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(backgroundColor: ClavisTheme.surface2, content: Text('▲ ${_formatSftpError(e, action: "перемещения")}', style: TextStyle(color: ClavisTheme.text1))),
                            );
                          }
                        }
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  ).then((_) => moveCtrl.dispose());
  }

  void _showPropertiesDialog(SftpEntry entry) {
    showDialog(
      context: context,
      builder: (ctx) {
        final loc = AppLocalizations.of(ctx);
        return Dialog(
          backgroundColor: ClavisTheme.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: ClavisTheme.border),
          ),
          child: Container(
            width: 440,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      entry.isDirectory ? Icons.folder_outlined : Icons.insert_drive_file_outlined,
                      size: 18,
                      color: ClavisTheme.text1,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        loc?.storageModalPropertiesTitle(entry.name) ?? 'Свойства: ${entry.name}',
                        style: const TextStyle(color: ClavisTheme.text1, fontSize: 16, fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildPropRow(loc?.storagePropName ?? 'Имя:', entry.name),
                _buildPropRow(loc?.storagePropType ?? 'Тип:', entry.isDirectory ? (loc?.storagePropFolder ?? 'Каталог (Папка)') : (loc?.storagePropFile ?? 'Файл')),
                _buildPropRow(loc?.storagePropSize ?? 'Размер:', entry.isDirectory ? '—' : '${entry.formattedSize} (${entry.size} байт)'),
                _buildPropRow(loc?.storagePropFullPath ?? 'Полный путь:', entry.fullPath),
                if (entry.modified != null)
                  _buildPropRow(loc?.storagePropModified ?? 'Изменён:', '${entry.modified!.toLocal()}'.split('.')[0]),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ClavisSecondaryButton(
                      label: loc?.storageBtnClose ?? 'Закрыть',
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPropRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(label, style: TextStyle(color: ClavisTheme.text3, fontSize: 12)),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: TextStyle(
                color: ClavisTheme.text1,
                fontSize: 12,
                fontFamily: label.contains('путь') || label.contains('Имя') ? 'Consolas' : 'Segoe UI',
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showContextMenu(BuildContext context, Offset globalPos, SftpEntry item) async {
    final RenderBox overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final loc = AppLocalizations.of(context);

    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPos & const Size(40, 40),
        Offset.zero & overlay.size,
      ),
      color: ClavisTheme.surface1,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: ClavisTheme.border),
      ),
      items: [
        if (!item.isDirectory) ...[
          _buildContextMenuItem('download', loc?.storageContextDownload ?? 'Скачать на компьютер', Icons.download_outlined),
          _buildContextMenuItem('edit', loc?.storageContextEdit ?? 'Просмотр / Редактировать', Icons.edit_note),
          PopupMenuDivider(height: 1),
        ],
        _buildContextMenuItem('copy_path', loc?.storageContextCopyPath ?? 'Копировать путь', Icons.copy),
        _buildContextMenuItem('rename', loc?.storageContextRename ?? 'Переименовать', Icons.drive_file_rename_outline),
        _buildContextMenuItem('move', loc?.storageContextMove ?? 'Переместить', Icons.drive_file_move_outlined),
        PopupMenuDivider(height: 1),
        _buildContextMenuItem('properties', loc?.storageContextProperties ?? 'Свойства', Icons.info_outline),
        PopupMenuDivider(height: 1),
        _buildContextMenuItem('delete', loc?.storageContextDelete ?? 'Удалить', Icons.delete_outline),
      ],
    );

    if (selected == null) return;
    switch (selected) {
      case 'download':
        _downloadSingleFile(item);
        break;
      case 'edit':
        _openFileEditor(item);
        break;
      case 'copy_path':
        Clipboard.setData(ClipboardData(text: item.fullPath));
        if (mounted) {
          ScaffoldMessenger.of(this.context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 1),
              backgroundColor: ClavisTheme.surface2,
              content: Text(
                loc?.storagePathCopied(item.fullPath) ?? 'Путь скопирован: ${item.fullPath}',
                style: TextStyle(color: ClavisTheme.text1, fontSize: 12),
              ),
            ),
          );
        }
        break;
      case 'rename':
        _showRenameDialog(item);
        break;
      case 'move':
        _showMoveDialog(item);
        break;
      case 'properties':
        _showPropertiesDialog(item);
        break;
      case 'delete':
        _confirmDelete(item);
        break;
    }
  }

  PopupMenuItem<String> _buildContextMenuItem(
    String value,
    String title,
    IconData icon,
  ) {
    return PopupMenuItem<String>(
      value: value,
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Icon(
            icon,
            size: 14,
            color: ClavisTheme.text2,
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: ClavisTheme.text1,
            ),
          ),
        ],
      ),
    );
  }

  void _showCreateFolderDialog() {
    final folderCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        final loc = AppLocalizations.of(ctx);
        return Dialog(
          backgroundColor: ClavisTheme.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: ClavisTheme.border),
          ),
          child: Container(
            width: 400,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc?.storageModalNewFolderTitle ?? 'Новая папка',
                  style: const TextStyle(color: ClavisTheme.text1, fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: ClavisTheme.border),
                  ),
                  alignment: Alignment.centerLeft,
                  child: TextField(
                    controller: folderCtrl,
                    cursorColor: ClavisTheme.fg,
                    style: const TextStyle(color: ClavisTheme.text1, fontSize: 13),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      hintText: loc?.storageModalNewFolderHint ?? 'Имя папки',
                      hintStyle: TextStyle(color: ClavisTheme.text3, fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ClavisSecondaryButton(
                      label: loc?.btnCancel ?? 'Отмена',
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                    const SizedBox(width: ClavisTheme.space12),
                    ClavisPrimaryButton(
                      label: loc?.btnCreate ?? 'Создать',
                      onTap: () async {
                      final name = folderCtrl.text.trim();
                      if (name.isNotEmpty) {
                        if (name.contains('/') || name.contains('\\') || name.contains('..')) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: ClavisTheme.surface2,
                              content: Text(
                                loc?.storageRenameNoSlashes ?? '▲ Имя не должно содержать слэшей и относительных путей.',
                                style: TextStyle(color: ClavisTheme.text1, fontSize: 12),
                              ),
                            ),
                          );
                          return;
                        }
                        Navigator.of(ctx).pop();
                        final full = _currentPath.endsWith('/') ? '$_currentPath$name' : '$_currentPath/$name';
                        try {
                          await _sftp.createFolder(full);
                          _navigateTo(_currentPath);
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: ClavisTheme.surface2,
                                content: Text('▲ ${_formatSftpError(e, action: "создания папки")}', style: TextStyle(color: ClavisTheme.text1)),
                              ),
                            );
                          }
                        }
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    if (widget.hosts.isEmpty) {
      return WorkspaceEmpty(
        icon: Icons.folder_open_outlined,
        title: loc?.storageNoHostsTitle ?? 'Нет подключённых хостов',
        description: loc?.storageNoHostsSubtitle ?? 'Добавьте сервер в Clavis для доступа к SFTP.',
        actions: [
          if (widget.onAddHost != null)
            ClavisPrimaryButton(label: loc?.addHostTitleNew ?? 'Новый SSH-сервер',
              icon: Icons.add, onTap: widget.onAddHost),
        ],
      );
    }

    final sortedList = _sortedEntries;

    return Container(
      color: ClavisTheme.bg,
      child: Column(
        children: [
          // Storage Main Toolbar (32px controls, 8px radius, strict tokens)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                // Server selector dropdown
                Container(
                  width: 168,
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: ClavisTheme.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: ClavisTheme.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: _selectedHostId,
                      borderRadius: BorderRadius.circular(8),
                      dropdownColor: ClavisTheme.surface2,
                      icon: Icon(Icons.keyboard_arrow_down, size: 16, color: ClavisTheme.text2),
                      items: widget.hosts
                          .map((h) => DropdownMenuItem(
                                value: h.id,
                                child: Text(h.name, overflow: TextOverflow.ellipsis, style: ClavisTheme.body),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) openHost(val, reconnect: true);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                WorkspaceTool(label: loc?.storageUp ?? 'На уровень выше',
                  icon: Icons.arrow_upward_rounded, onTap: _currentPath != '/' ? _navigateUp : null),
                WorkspaceTool(label: loc?.panelBtnRefresh ?? 'Обновить',
                  icon: Icons.refresh_rounded, onTap: () => _navigateTo(_currentPath)),
                const SizedBox(width: 8),

                // Editable & Selectable Path Bar (32px, 8px radius)
                Expanded(
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.only(left: 10, right: 4),
                    decoration: BoxDecoration(
                      color: ClavisTheme.surface2,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.folder_open, size: 14, color: ClavisTheme.text3),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _pathController,
                            cursorColor: ClavisTheme.fg,
                            style: const TextStyle(
                              fontSize: 13,
                              color: ClavisTheme.text1,
                              fontFamily: 'Consolas',
                            ),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 8),
                              hintText: loc?.storagePathPlaceholder ?? 'Введите путь (Enter)...',
                              hintStyle: TextStyle(fontSize: 12, color: ClavisTheme.text3),
                            ),
                            onSubmitted: (newPath) {
                              _navigateTo(newPath);
                            },
                          ),
                        ),
                        // Copy path button
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: _copyPath,
                            child: Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              child: Icon(
                                _isCopiedPath ? Icons.check : Icons.copy,
                                size: 13,
                                color: ClavisTheme.text2,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                WorkspaceTool(
                  label: loc?.storageUploadFiles ?? 'Загрузить файлы',
                  icon: Icons.upload_file_outlined, onTap: _pickAndUploadFiles,
                ),
                WorkspaceTool(
                  label: loc?.storageUploadFolder ?? 'Загрузить папку',
                  icon: Icons.drive_folder_upload_outlined, onTap: _pickAndUploadFolder,
                ),
                WorkspaceTool(
                  label: loc?.storageModalNewFolderTitle ?? 'Новая папка',
                  icon: Icons.create_new_folder_outlined, onTap: _showCreateFolderDialog,
                ),
                const SizedBox(width: 6),
                WorkspaceTool(
                  selected: _isSelectionMode,
                  label: _isSelectionMode
                      ? (loc?.storageBtnCancelSelect ?? 'Отмена')
                      : (loc?.storageBtnSelect ?? 'Выбрать'),
                  icon: _isSelectionMode ? Icons.close : Icons.checklist,
                  onTap: () {
                    setState(() {
                      _isSelectionMode = !_isSelectionMode;
                      if (!_isSelectionMode) {
                        _selectedPaths.clear();
                      }
                    });
                  },
                ),
              ],
            ),
          ),

          // Multi-Selection Action Ribbon (Strictly Uniform 32px Height)
          if (_isSelectionMode && _selectedPaths.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: ClavisTheme.surface2,
                border: Border(bottom: BorderSide(color: ClavisTheme.border)),
              ),
              child: Row(
                children: [
                  ClavisBadge(text: loc?.storageSelectedCount(_selectedPaths.length) ?? 'Выбрано: ${_selectedPaths.length}'),
                  const SizedBox(width: ClavisTheme.space12),
                  ClavisPrimaryButton(
                    label: loc?.storageBtnDownloadSelected(_selectedPaths.length) ?? 'Скачать (${_selectedPaths.length})',
                    icon: Icons.download,
                    onTap: _downloadSelectedFiles,
                  ),
                  const SizedBox(width: ClavisTheme.space12),
                  ClavisSecondaryButton(
                    label: loc?.storageBtnDeleteSelected ?? 'Удалить',
                    icon: Icons.delete_outline,
                    onTap: _confirmDeleteSelected,
                  ),
                  const Spacer(),
                  ClavisTertiaryButton(
                    label: _selectedPaths.length == _entries.length
                        ? (loc?.storageBtnDeselectAll ?? 'Снять выбор')
                        : (loc?.storageBtnSelectAll(_entries.length) ?? 'Выбрать все (${_entries.length})'),
                    onTap: () {
                      setState(() {
                        if (_selectedPaths.length == _entries.length) {
                          _selectedPaths.clear();
                        } else {
                          _selectedPaths.addAll(_entries.map((e) => e.fullPath));
                        }
                      });
                    },
                  ),
                ],
              ),
            ),

          // File List Table Sticky Header (Click to Sort)
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: ClavisTheme.surface1,
              border: Border(bottom: BorderSide(color: ClavisTheme.border)),
            ),
            child: Row(
              children: [
                if (_isSelectionMode) ...[
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          if (_selectedPaths.length == _entries.length && _entries.isNotEmpty) {
                            _selectedPaths.clear();
                          } else {
                            _selectedPaths.addAll(_entries.map((e) => e.fullPath));
                          }
                        });
                      },
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: _selectedPaths.isNotEmpty ? ClavisTheme.fg : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: _selectedPaths.isNotEmpty ? ClavisTheme.fg : ClavisTheme.border,
                          ),
                        ),
                        child: _selectedPaths.isNotEmpty
                            ? Icon(
                                _selectedPaths.length == _entries.length ? Icons.check : Icons.remove,
                                size: 12,
                                color: ClavisTheme.bg,
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                // Sortable Name Header
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => _toggleSort('name'),
                      child: Row(
                        children: [
                          Text(
                            AppLocalizations.of(context)?.storageColName ?? 'ИМЯ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _sortColumn == 'name' ? ClavisTheme.text1 : ClavisTheme.text3,
                              letterSpacing: 0.5,
                            ),
                          ),
                          if (_sortColumn == 'name') ...[
                            const SizedBox(width: 4),
                            Text(
                              _sortAscending ? '↑' : '↓',
                              style: const TextStyle(fontSize: 11, color: ClavisTheme.text1),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                // Sortable Size Header
                SizedBox(
                  width: 100,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => _toggleSort('size'),
                      child: Row(
                        children: [
                          Text(
                            AppLocalizations.of(context)?.storageColSize ?? 'РАЗМЕР',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _sortColumn == 'size' ? ClavisTheme.text1 : ClavisTheme.text3,
                              letterSpacing: 0.5,
                            ),
                          ),
                          if (_sortColumn == 'size') ...[
                            const SizedBox(width: 4),
                            Text(
                              _sortAscending ? '↑' : '↓',
                              style: const TextStyle(fontSize: 11, color: ClavisTheme.text1),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                // Sortable Modified Date Header
                SizedBox(
                  width: 140,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => _toggleSort('modified'),
                      child: Row(
                        children: [
                          Text(
                            AppLocalizations.of(context)?.storageColModified ?? 'ИЗМЕНЁН',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _sortColumn == 'modified' ? ClavisTheme.text1 : ClavisTheme.text3,
                              letterSpacing: 0.5,
                            ),
                          ),
                          if (_sortColumn == 'modified') ...[
                            const SizedBox(width: 4),
                            Text(
                              _sortAscending ? '↑' : '↓',
                              style: const TextStyle(fontSize: 11, color: ClavisTheme.text1),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // File List Table (Strictly 32px height rows) + Drag & Drop Target
          Expanded(
            child: DropTarget(
              onDragEntered: (_) {
                if (_sftp.isConnected) setState(() => _isDragging = true);
              },
              onDragExited: (_) {
                setState(() => _isDragging = false);
              },
              onDragDone: (details) {
                setState(() => _isDragging = false);
                _handleDroppedItems(details.files);
              },
              child: Stack(
                children: [
                  _isLoading
                      ? const Center(child: CircularProgressIndicator(color: ClavisTheme.fg, strokeWidth: 2))
                      : _errorMessage != null
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('▲ $_errorMessage', style: TextStyle(color: ClavisTheme.text2, fontSize: 13)),
                                  const SizedBox(height: 16),
                                  ClavisSecondaryButton(
                                    label: AppLocalizations.of(context)?.storageRetry ?? 'Повторить подключение',
                                    onTap: _connectAndLoad,
                                  ),
                                ],
                              ),
                            )
                          : sortedList.isEmpty
                              ? Center(
                                  child: Text(
                                    AppLocalizations.of(context)?.storageEmpty ?? 'Каталог пуст (перетащите файлы сюда для загрузки)',
                                    style: TextStyle(color: ClavisTheme.text3, fontSize: 13),
                                  ),
                                )
                              : ListView.builder(
                                  padding: EdgeInsets.zero,
                                  itemCount: sortedList.length,
                                  itemBuilder: (context, i) {
                                    final item = sortedList[i];
                                    final isSelected = _selectedPaths.contains(item.fullPath);

                                    return _StorageItemRow(
                                      item: item,
                                      isSelectionMode: _isSelectionMode,
                                      isSelected: isSelected,
                                      onToggleSelect: () {
                                        setState(() {
                                          if (isSelected) {
                                            _selectedPaths.remove(item.fullPath);
                                          } else {
                                            _selectedPaths.add(item.fullPath);
                                          }
                                        });
                                      },
                                      onOpen: () {
                                        if (item.isDirectory) {
                                          _navigateTo(item.fullPath);
                                        } else {
                                          _openFileEditor(item);
                                        }
                                      },
                                      onContextMenu: (pos) => _showContextMenu(context, pos, item),
                                    );
                                  },
                                ),
                  if (_isDragging)
                    Positioned.fill(
                      child: Container(
                        margin: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: ClavisTheme.surface1.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: ClavisTheme.fg,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.6),
                              blurRadius: 18,
                            ),
                          ],
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: ClavisTheme.surface2,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: ClavisTheme.fg.withValues(alpha: 0.4)),
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.cloud_upload_outlined,
                                    size: 30,
                                    color: ClavisTheme.fg,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Отпустите файлы или папки для загрузки',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: ClavisTheme.text1,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'в каталог: $_currentPath',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: ClavisTheme.text3,
                                  fontFamily: ClavisTheme.fontMono,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Non-blocking Transfer Status Dock (isolated ValueListenableBuilder)
          ValueListenableBuilder<_StorageTransferState?>(
            valueListenable: _transferNotifier,
            builder: (context, transfer, _) {
              if (transfer == null) return const SizedBox.shrink();
              return _LinearShimmerStatusDock(
                message: transfer.message,
                progress: transfer.progress,
                onDismiss: _cancelCurrentTransfer,
              );
            },
          ),

          // Security footer
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: ClavisTheme.surface1,
              border: Border(top: BorderSide(color: ClavisTheme.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.shield_outlined, size: 14, color: ClavisTheme.text3),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)?.storageSecurityNote ??
                        'SFTP over SSH — сквозное шифрование. Файлы передаются напрямую без сторонних серверов.',
                    style: TextStyle(fontSize: 12, color: ClavisTheme.text3),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageItemRow extends StatefulWidget {
  final SftpEntry item;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback onToggleSelect;
  final VoidCallback onOpen;
  final void Function(Offset pos) onContextMenu;

  const _StorageItemRow({
    required this.item,
    required this.isSelectionMode,
    required this.isSelected,
    required this.onToggleSelect,
    required this.onOpen,
    required this.onContextMenu,
  });

  @override
  State<_StorageItemRow> createState() => _StorageItemRowState();
}

class _StorageItemRowState extends State<_StorageItemRow> {
  bool _isHovered = false;

  String _formatDate(DateTime? dt) {
    if (dt == null) return '—';
    final loc = dt.toLocal();
    final d = loc.day.toString().padLeft(2, '0');
    final m = loc.month.toString().padLeft(2, '0');
    final y = loc.year.toString();
    final h = loc.hour.toString().padLeft(2, '0');
    final min = loc.minute.toString().padLeft(2, '0');
    return '$d.$m.$y $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isSelected = widget.isSelected;
    final isSelectionMode = widget.isSelectionMode;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: isSelectionMode ? widget.onToggleSelect : null,
        onDoubleTap: widget.onOpen,
        onSecondaryTapDown: (details) => widget.onContextMenu(details.globalPosition),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: isSelected
                ? ClavisTheme.surface3
                : (_isHovered ? ClavisTheme.surface2 : Colors.transparent),
          ),
          child: Row(
            children: [
              // Checkbox only shown in Selection Mode
              if (isSelectionMode) ...[
                GestureDetector(
                  onTap: widget.onToggleSelect,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: isSelected ? ClavisTheme.fg : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: isSelected
                            ? ClavisTheme.fg
                            : (_isHovered ? ClavisTheme.text2 : ClavisTheme.border),
                        width: 1,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(Icons.check, size: 12, color: ClavisTheme.bg)
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
              ],

              // Monochrome single-color muted icons
              Icon(
                item.isDirectory ? Icons.folder_outlined : Icons.insert_drive_file_outlined,
                size: 16,
                color: ClavisTheme.text2,
              ),
              const SizedBox(width: 10),

              // Name
              Expanded(
                child: Text(
                  item.name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: item.isDirectory ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected
                        ? ClavisTheme.text1
                        : (_isHovered ? ClavisTheme.text1 : ClavisTheme.text2),
                    fontFamily: 'Consolas',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Folder size column: dash «—»
              SizedBox(
                width: 100,
                child: Text(
                  item.isDirectory ? '—' : item.formattedSize,
                  style: TextStyle(
                    fontSize: 12,
                    color: ClavisTheme.text2,
                    fontFamily: 'Consolas',
                  ),
                ),
              ),

              // Modified Date
              SizedBox(
                width: 140,
                child: Text(
                  _formatDate(item.modified),
                  style: TextStyle(
                    fontSize: 12,
                    color: ClavisTheme.text2,
                    fontFamily: 'Consolas',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shimmering Linear Progress Dock
class _LinearShimmerStatusDock extends StatefulWidget {
  final String message;
  final double? progress;
  final VoidCallback onDismiss;

  const _LinearShimmerStatusDock({
    required this.message,
    required this.progress,
    required this.onDismiss,
  });

  @override
  State<_LinearShimmerStatusDock> createState() => _LinearShimmerStatusDockState();
}

class _LinearShimmerStatusDockState extends State<_LinearShimmerStatusDock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prog = widget.progress;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: ClavisTheme.surface1,
        border: Border(top: BorderSide(color: ClavisTheme.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedBuilder(
                animation: _anim,
                builder: (context, child) {
                  return Container(
                    width: 14,
                    height: 14,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Color.lerp(ClavisTheme.border, ClavisTheme.fg, _anim.value)!,
                        width: 1.5,
                      ),
                    ),
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: ClavisTheme.fg,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.message,
                  style: const TextStyle(
                    color: ClavisTheme.text1,
                    fontSize: 12,
                    fontFamily: 'Consolas',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (prog != null) ...[
                const SizedBox(width: 8),
                Text(
                  '${(prog * 100).toInt()}%',
                  style: const TextStyle(
                    color: ClavisTheme.text1,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Consolas',
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Tooltip(
                message: 'Отменить передачу',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onDismiss,
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: Icon(Icons.close, size: 16, color: ClavisTheme.text2),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (prog != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: LinearProgressIndicator(
                  value: prog.clamp(0.0, 1.0),
                  backgroundColor: ClavisTheme.surface2,
                  valueColor: const AlwaysStoppedAnimation<Color>(ClavisTheme.fg),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StorageTransferState {
  final String message;
  final double? progress;
  const _StorageTransferState({required this.message, this.progress});
}
