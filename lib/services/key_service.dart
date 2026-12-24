import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dartssh2/dartssh2.dart';
import 'package:uuid/uuid.dart';
import '../models/ssh_key.dart';
import 'storage_service.dart';

class DiscoveredKey {
  final String name;
  final String path;
  final String type;
  final String privateKey;
  final String publicKey;

  const DiscoveredKey({
    required this.name,
    required this.path,
    required this.type,
    required this.privateKey,
    required this.publicKey,
  });
}

class KeyService {
  static const _validKeyTypes = {'ed25519', 'rsa', 'ecdsa'};

  /// Generates a new SSH key pair using standard OpenSSH ssh-keygen.
  static Future<SshKey> generateKey({
    required String name,
    String type = 'ed25519',
    String? passphrase,
  }) async {
    final cleanType = type.toLowerCase().trim();
    if (!_validKeyTypes.contains(cleanType)) {
      throw ArgumentError('Неподдерживаемый тип ключа: $type');
    }

    // Sanitize key name to prevent control characters or newlines in key comments
    var cleanName = name.replaceAll(RegExp(r'[\r\n\t\x00-\x1F]'), '').trim();
    if (cleanName.isEmpty) cleanName = 'id_$cleanType';

    if (passphrase != null && passphrase.contains('\x00')) {
      throw ArgumentError('Парольная фраза содержит недопустимый нулевой символ');
    }

    final hasPassphrase = passphrase != null && passphrase.isNotEmpty;
    if (hasPassphrase &&
        (passphrase.contains(RegExp(r'[\r\n]')) || utf8.encode(passphrase).length > 1023)) {
      throw ArgumentError('Парольная фраза должна быть одной строкой до 1023 байт.');
    }
    final pipeSecret = Platform.isLinux && hasPassphrase;

    final tempDir = await Directory.systemTemp.createTemp('clavis_key_');
    final keyPath = '${tempDir.path}${Platform.pathSeparator}key_${DateTime.now().millisecondsSinceEpoch}';

    String resolveSshKeygen() {
      if (Platform.isWindows) {
        final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
        final sysExe = '$sysRoot\\System32\\OpenSSH\\ssh-keygen.exe';
        if (File(sysExe).existsSync()) return sysExe;
      } else {
        for (final p in const ['/usr/bin/ssh-keygen', '/bin/ssh-keygen', '/usr/local/bin/ssh-keygen']) {
          if (File(p).existsSync()) return p;
        }
      }
      throw const ProcessException('ssh-keygen', [], 'Системная утилита ssh-keygen не найдена');
    }

    try {
      final args = [
        '-t',
        cleanType,
        if (cleanType == 'rsa') ...['-b', '4096'],
        if (!pipeSecret) ...['-N', passphrase ?? ''],
        '-C',
        '$cleanName@clavis',
        '-f',
        keyPath,
        '-q',
      ];

      final int exitCode;
      try {
        final executable = resolveSshKeygen();
        if (pipeSecret) {
          // Avoid placing the passphrase in /proc/.../cmdline. Detach from
          // the terminal so OpenSSH uses the pipe for both prompts.
          final setsidPath = File('/usr/bin/setsid').existsSync()
              ? '/usr/bin/setsid'
              : (File('/bin/setsid').existsSync() ? '/bin/setsid' : null);
          if (setsidPath == null) {
            throw const ProcessException('setsid', [], 'Утилита setsid не найдена');
          }
          final child = await Process.start(
            setsidPath,
            ['--wait', executable, ...args],
            environment: const {'SSH_ASKPASS_REQUIRE': 'never', 'DISPLAY': '', 'WAYLAND_DISPLAY': ''},
          );
          try {
            final drained = Future.wait([child.stdout.drain<void>(), child.stderr.drain<void>()]);
            child.stdin.add(utf8.encode('$passphrase\n$passphrase\n'));
            await child.stdin.close();
            exitCode = await child.exitCode.timeout(const Duration(seconds: 60));
            await drained;
          } catch (_) {
            child.kill();
            rethrow;
          }
        } else {
          exitCode = (await Process.run(executable, args).timeout(const Duration(seconds: 60))).exitCode;
        }
      } on ProcessException catch (pe) {
        if (pe.executable == 'setsid') {
          throw Exception('Для безопасной генерации ключа с паролем требуется утилита setsid (util-linux).');
        }
        throw Exception('Утилита ssh-keygen не найдена. Убедитесь, что OpenSSH установлен и добавлен в PATH.');
      }

      if (exitCode != 0) {
        // Do not include stderr directly as it could leak temp paths or sensitive arguments.
        throw Exception('Не удалось сгенерировать SSH-ключ (код завершения: $exitCode)');
      }

      final privateKey = await File(keyPath).readAsString();
      if (hasPassphrase && !SSHKeyPair.isEncryptedPem(privateKey)) {
        throw StateError('Не удалось защитить ключ парольной фразой.');
      }
      final publicKey = await File('$keyPath.pub').readAsString();

      return SshKey(
        id: const Uuid().v4(),
        name: cleanName,
        type: cleanType,
        publicKey: publicKey.trim(),
        privateKey: privateKey.trim(),
        passphrase: passphrase,
      );
    } finally {
      // Securely wipe each sensitive key file independently before removing tempDir.
      try {
        final privFile = File(keyPath);
        if (await privFile.exists()) {
          final len = await privFile.length();
          await privFile.writeAsBytes(Uint8List(len), flush: true);
        }
      } catch (_) {}
      try {
        final pubFile = File('$keyPath.pub');
        if (await pubFile.exists()) {
          final len = await pubFile.length();
          await pubFile.writeAsBytes(Uint8List(len), flush: true);
        }
      } catch (_) {}
      try {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }

  static bool _isUncPath(String path) =>
      path.startsWith(r'\\') ||
      path.startsWith('//') ||
      path.startsWith(r'\/') ||
      path.startsWith(r'/\');

  /// Discovers existing OpenSSH keys in ~/.ssh
  static Future<List<File>> discoverExistingKeys() async {
    final userHome = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (userHome == null || userHome.isEmpty || _isUncPath(userHome)) return [];

    final sshDirPath = '$userHome${Platform.pathSeparator}.ssh';
    if (FileSystemEntity.typeSync(sshDirPath, followLinks: false) != FileSystemEntityType.directory) {
      return [];
    }
    final sshDir = Directory(sshDirPath);

    final List<File> keys = [];
    try {
      final files = sshDir.listSync(followLinks: false);
      for (final f in files) {
        if (f is File &&
            f.path.toLowerCase().endsWith('.pub') &&
            FileSystemEntity.typeSync(f.path, followLinks: false) == FileSystemEntityType.file) {
          keys.add(f);
        }
      }
    } catch (_) {}
    return keys;
  }

  /// Locates the system .ssh directory.
  static Directory? getSshDirectory() {
    final userHome = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (userHome == null || userHome.isEmpty || _isUncPath(userHome)) return null;
    final sshDirPath = '$userHome${Platform.pathSeparator}.ssh';
    if (FileSystemEntity.typeSync(sshDirPath, followLinks: false) != FileSystemEntityType.directory) {
      return null;
    }
    return Directory(sshDirPath);
  }

  /// Discovers local SSH private keys from ~/.ssh along with their public counterparts synchronously.
  static List<DiscoveredKey> discoverLocalSshKeysSync() {
    final sshDir = getSshDirectory();
    if (sshDir == null) return [];

    final results = <DiscoveredKey>[];
    try {
      final entities = sshDir.listSync(followLinks: false);
      final ignoredNames = {
        'config',
        'known_hosts',
        'known_hosts.old',
        'authorized_keys',
        'environment',
      };

      for (final entity in entities) {
        if (entity is! File) continue;
        if (FileSystemEntity.typeSync(entity.path, followLinks: false) !=
            FileSystemEntityType.file) {
          continue;
        }
        final fileName = entity.uri.pathSegments.lastWhere(
          (s) => s.isNotEmpty,
          orElse: () => '',
        );
        if (fileName.isEmpty) continue;
        if (fileName.endsWith('.pub') ||
            fileName.endsWith('.bak') ||
            fileName.endsWith('.old') ||
            fileName.endsWith('.tmp')) {
          continue;
        }
        if (ignoredNames.contains(fileName.toLowerCase())) continue;

        try {
          if (entity.lengthSync() > 65536) continue;
          final content = entity.readAsStringSync();
          final trimmed = content.trim();
          final headerMatch = RegExp(
            r'^-----BEGIN ([A-Z0-9 ]+PRIVATE KEY)-----[\r\n]+[\s\S]+[\r\n]+-----END \1-----$',
          ).firstMatch(trimmed);
          if (headerMatch == null) {
            continue;
          }

          String pubKey = '';
          final pubPath = '${entity.path}.pub';
          final pubFile = File(pubPath);
          if (FileSystemEntity.typeSync(pubPath, followLinks: false) ==
                  FileSystemEntityType.file &&
              pubFile.lengthSync() <= 16384) {
            pubKey = pubFile.readAsStringSync().trim();
          }

          final headerLabel = headerMatch.group(1)!.toUpperCase();
          String detectedType = 'ed25519';
          final pubLower = pubKey.toLowerCase();
          if (pubLower.startsWith('ssh-rsa')) {
            detectedType = 'rsa';
          } else if (pubLower.startsWith('ecdsa-')) {
            detectedType = 'ecdsa';
          } else if (pubLower.startsWith('ssh-ed25519')) {
            detectedType = 'ed25519';
          } else if (headerLabel.startsWith('RSA ')) {
            detectedType = 'rsa';
          } else if (headerLabel.startsWith('EC ')) {
            detectedType = 'ecdsa';
          } else if (headerLabel.startsWith('ED25519')) {
            detectedType = 'ed25519';
          } else {
            try {
              final pairs = SSHKeyPair.fromPem(trimmed);
              if (pairs.isNotEmpty) {
                final pairType = pairs.first.runtimeType.toString().toLowerCase();
                if (pairType.contains('rsa')) {
                  detectedType = 'rsa';
                } else if (pairType.contains('ecdsa')) {
                  detectedType = 'ecdsa';
                } else if (pairType.contains('ed25519')) {
                  detectedType = 'ed25519';
                }
              }
            } catch (_) {}
          }

          if (pubKey.isEmpty) {
            pubKey = 'ssh-$detectedType (imported from $fileName)';
          }

          results.add(DiscoveredKey(
            name: fileName,
            path: entity.path,
            type: detectedType,
            privateKey: trimmed,
            publicKey: pubKey,
          ));
        } catch (_) {
          // Ignore unreadable or locked files
        }
      }
    } catch (_) {
      return [];
    }
    return results;
  }

  /// Discovers local SSH private keys from ~/.ssh along with their public counterparts.
  static Future<List<DiscoveredKey>> discoverLocalSshKeys() async =>
      discoverLocalSshKeysSync();

  /// Imports discovered keys into the Clavis encrypted vault.
  /// Deduplicates against already saved keys.
  static Future<int> importDiscoveredKeys([List<DiscoveredKey>? keysToImport]) async {
    final keys = keysToImport ?? await discoverLocalSshKeys();
    if (keys.isEmpty) return 0;

    String normalizePem(String pem) =>
        pem.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();

    final existingKeys = await StorageService.loadKeys();
    final existingPrivateSet = existingKeys.map((k) => normalizePem(k.privateKey)).toSet();
    final existingNames = existingKeys.map((k) => k.name.toLowerCase()).toSet();

    int importedCount = 0;
    for (final disc in keys) {
      final normPriv = normalizePem(disc.privateKey);
      if (existingPrivateSet.contains(normPriv)) {
        continue;
      }
      existingPrivateSet.add(normPriv);
      String targetName = disc.name;
      int suffix = 1;
      while (existingNames.contains(targetName.toLowerCase())) {
        targetName = '${disc.name}_$suffix';
        suffix++;
      }
      existingNames.add(targetName.toLowerCase());

      final newKey = SshKey(
        id: const Uuid().v4(),
        name: targetName,
        type: disc.type,
        publicKey: disc.publicKey,
        privateKey: disc.privateKey,
      );
      await StorageService.addKey(newKey);
      importedCount++;
    }
    return importedCount;
  }

  /// Loads available identities for SSHClient fallback (both saved Clavis keys and ~/.ssh keys).
  static Future<List<SSHKeyPair>> loadDefaultIdentities() async {
    final list = <SSHKeyPair>[];

    // 1. Saved keys from Clavis vault
    try {
      final savedKeys = await StorageService.loadKeys();
      for (final k in savedKeys) {
        if (k.privateKey.isNotEmpty) {
          try {
            final keyPairs = SSHKeyPair.fromPem(k.privateKey, k.passphrase);
            list.addAll(keyPairs);
          } catch (_) {}
        }
      }
    } catch (_) {}

    // 2. Discovered local keys from ~/.ssh (only when SSH config/local key integration is enabled)
    try {
      if (await StorageService.loadSshConfigIntegrationEnabled()) {
        final localKeys = await discoverLocalSshKeys();
        for (final lk in localKeys) {
          try {
            final keyPairs = SSHKeyPair.fromPem(lk.privateKey);
            list.addAll(keyPairs);
          } catch (_) {}
        }
      }
    } catch (_) {}

    return list;
  }
}
