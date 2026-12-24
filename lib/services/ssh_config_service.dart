import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../models/ssh_host.dart';
import 'known_hosts_service.dart';
import 'storage_service.dart';

class SshConfigEntry {
  final String hostAlias;
  final String hostName;
  final String username;
  final int port;
  final String? identityFile;
  final String? privateKey;
  final String? publicKey;

  const SshConfigEntry({
    required this.hostAlias,
    required this.hostName,
    this.username = 'root',
    this.port = 22,
    this.identityFile,
    this.privateKey,
    this.publicKey,
  });

  SshHost toDraftHost({String? id}) {
    final hasKey = privateKey != null && privateKey!.isNotEmpty;
    return SshHost(
      id: id ?? 'ssh_config_$hostAlias',
      name: hostAlias,
      host: hostName,
      port: port,
      username: username,
      authType: hasKey ? SshAuthType.privateKey : SshAuthType.password,
      privateKey: privateKey,
    );
  }

  SshHost toSshHost({String? id}) => toDraftHost(id: id);
}

class SshConfigService {
  static String get _home => (Platform.isWindows
      ? Platform.environment['USERPROFILE'] ?? Platform.environment['HOME']
      : Platform.environment['HOME']) ?? '';

  /// Expands ~ or %USERPROFILE% in file paths.
  static String expandHomePath(String path) {
    var clean = path.trim();
    if ((clean.startsWith('"') && clean.endsWith('"')) ||
        (clean.startsWith("'") && clean.endsWith("'"))) {
      clean = clean.substring(1, clean.length - 1).trim();
    }
    final userProfile = _home;
    if (userProfile.isNotEmpty) {
      clean = clean
          .replaceAll('%USERPROFILE%', userProfile)
          .replaceAll('%HOME%', userProfile);
      if (clean.startsWith('~/') || clean.startsWith(r'~\')) {
        return '$userProfile${Platform.pathSeparator}${clean.substring(2)}';
      }
      if (clean == '~') return userProfile;
    }
    return clean;
  }

  static bool _isUncPath(String path) =>
      path.startsWith(r'\\') ||
      path.startsWith('//') ||
      path.startsWith(r'\/') ||
      path.startsWith(r'/\');

  static bool _isSafeLocalKeyFile(String fullPath, {int maxBytes = 65536}) {
    if (fullPath.isEmpty ||
        fullPath.contains('\u0000') ||
        _isUncPath(fullPath)) {
      return false;
    }
    try {
      final type = FileSystemEntity.typeSync(fullPath, followLinks: false);
      if (type != FileSystemEntityType.file) return false;
      final file = File(fullPath);
      final len = file.lengthSync();
      return len > 0 && len <= maxBytes;
    } catch (_) {
      return false;
    }
  }

  /// Reads and parses %USERPROFILE%\.ssh\config (Windows) or ~/.ssh/config synchronously.
  static List<SshConfigEntry> loadConfigEntriesSync() {
    try {
      final userProfile = _home;
      if (userProfile.isEmpty || _isUncPath(userProfile)) return [];

      final chosenPath = p.join(userProfile, '.ssh', 'config');
      if (!_isSafeLocalKeyFile(chosenPath, maxBytes: 1024 * 1024)) return [];
      final configFile = File(chosenPath);

      final content = configFile.readAsStringSync();
      final entries = parseConfigContent(content);

      // Resolve identity files safely (no symlinks, no UNC paths, bounded size)
      final resolved = <SshConfigEntry>[];
      for (final e in entries) {
        String? privKey = e.privateKey;
        String? pubKey = e.publicKey;

        if (e.identityFile != null && e.identityFile!.isNotEmpty) {
          try {
            final fullPath = expandHomePath(e.identityFile!);
            if (_isSafeLocalKeyFile(fullPath)) {
              final raw = File(fullPath).readAsStringSync().trim();
              if (raw.contains('PRIVATE KEY-----')) {
                privKey = raw;
                final pubPath = '$fullPath.pub';
                if (_isSafeLocalKeyFile(pubPath, maxBytes: 16384)) {
                  pubKey = File(pubPath).readAsStringSync().trim();
                }
              }
            }
          } catch (_) {}
        }

        resolved.add(SshConfigEntry(
          hostAlias: e.hostAlias,
          hostName: e.hostName,
          username: e.username,
          port: e.port,
          identityFile: e.identityFile,
          privateKey: privKey,
          publicKey: pubKey,
        ));
      }

      return resolved;
    } catch (_) {
      return [];
    }
  }

  /// Reads and parses %USERPROFILE%\.ssh\config (Windows) or ~/.ssh/config.
  /// Resolves IdentityFile paths and loads private keys into entries.
  /// Silently returns empty list on any IO or parsing error.
  static Future<List<SshConfigEntry>> loadConfigEntries() async {
    try {
      final isEnabled = await StorageService.loadSshConfigIntegrationEnabled();
      if (!isEnabled) return [];
      return loadConfigEntriesSync();
    } catch (_) {
      // Per instructions: If file is missing or corrupted, silently ignore without errors.
      return [];
    }
  }

  static String _stripInlineComment(String line) {
    bool inSingle = false;
    bool inDouble = false;
    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '\'' && !inDouble) {
        inSingle = !inSingle;
      } else if (ch == '"' && !inSingle) {
        inDouble = !inDouble;
      } else if (ch == '#' && !inSingle && !inDouble) {
        return line.substring(0, i).trim();
      }
    }
    return line.trim();
  }

  static String _unquoteValue(String val) {
    final trimmed = val.trim();
    if (trimmed.length >= 2) {
      if ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
          (trimmed.startsWith("'") && trimmed.endsWith("'"))) {
        return trimmed.substring(1, trimmed.length - 1).trim();
      }
    }
    return trimmed;
  }

  static bool _isValidConfigToken(String val) =>
      val.isNotEmpty &&
      !val.startsWith('-') &&
      !RegExp(r'[\s\x00-\x1F\x7F]').hasMatch(val);

  static List<SshConfigEntry> parseConfigContent(String content) {
    final blocks = <String, ({String? hostName, String? user, int? port, String? identityFile})>{};
    final order = <String>[];
    final lines = content.split(RegExp(r'\r?\n'));

    List<String> currentAliases = const [];
    String? currentHostName;
    String? currentUser;
    int? currentPort;
    String? currentIdentityFile;

    void saveCurrent() {
      for (final alias in currentAliases) {
        final prev = blocks[alias];
        if (prev == null) {
          order.add(alias);
          blocks[alias] = (
            hostName: currentHostName,
            user: currentUser,
            port: currentPort,
            identityFile: currentIdentityFile,
          );
        } else {
          // OpenSSH uses first-match-wins across duplicate Host blocks.
          blocks[alias] = (
            hostName: prev.hostName ?? currentHostName,
            user: prev.user ?? currentUser,
            port: prev.port ?? currentPort,
            identityFile: prev.identityFile ?? currentIdentityFile,
          );
        }
      }
      currentAliases = const [];
      currentHostName = null;
      currentUser = null;
      currentPort = null;
      currentIdentityFile = null;
    }

    for (var rawLine in lines) {
      final line = _stripInlineComment(rawLine);
      if (line.isEmpty) continue;

      final match = RegExp(r'^([A-Za-z0-9_]+)[\s=]+(.+)$').firstMatch(line);
      if (match == null) continue;

      final key = match.group(1)!.toLowerCase();
      final val = match.group(2)!.trim();

      if (key == 'host') {
        saveCurrent();
        final aliases = val
            .split(RegExp(r'\s+'))
            .map(_unquoteValue)
            .where((a) =>
                a.isNotEmpty &&
                !a.contains('*') &&
                !a.contains('?') &&
                !a.startsWith('!'))
            .toList();
        currentAliases = aliases;
      } else if (key == 'match') {
        // Terminate previous Host block so Match directives do not bleed into it
        saveCurrent();
      } else if (currentAliases.isNotEmpty) {
        if (key == 'hostname') {
          final parsed = _unquoteValue(val);
          if (currentHostName == null && _isValidConfigToken(parsed)) {
            currentHostName = parsed;
          }
        } else if (key == 'user') {
          final parsed = _unquoteValue(val);
          if (currentUser == null && _isValidConfigToken(parsed)) {
            currentUser = parsed;
          }
        } else if (key == 'port') {
          final parsed = int.tryParse(_unquoteValue(val));
          if (currentPort == null && parsed != null && parsed >= 1 && parsed <= 65535) {
            currentPort = parsed;
          }
        } else if (key == 'identityfile') {
          final parsed = _unquoteValue(val);
          if (currentIdentityFile == null && parsed.isNotEmpty) {
            currentIdentityFile = parsed;
          }
        }
      }
    }

    saveCurrent();
    return order.map((alias) {
      final b = blocks[alias]!;
      return SshConfigEntry(
        hostAlias: alias,
        hostName: b.hostName ?? alias,
        username: b.user ?? 'root',
        port: b.port ?? 22,
        identityFile: b.identityFile,
      );
    }).toList();
  }

  /// Bulk imports config entries into Clavis encrypted storage.
  /// Deduplicates against already saved hosts.
  static Future<int> importEntriesAsHosts([List<SshConfigEntry>? entries]) async {
    final toImport = entries ?? await loadConfigEntries();
    if (toImport.isEmpty) return 0;

    final existingHosts = await StorageService.loadHosts();
    final existingMap = <String, SshHost>{};
    for (final h in existingHosts) {
      final key = '${h.username.trim()}@${KnownHostsService.normalizeHostPortKey(h.host, h.port)}';
      existingMap[key] = h;
    }

    int count = 0;
    for (final entry in toImport) {
      final key = '${entry.username.trim()}@${KnownHostsService.normalizeHostPortKey(entry.hostName, entry.port)}';
      if (!existingMap.containsKey(key)) {
        final host = entry.toDraftHost(id: const Uuid().v4());
        await StorageService.addHost(host);
        existingMap[key] = host;
        count++;
      }
    }
    return count;
  }
}

