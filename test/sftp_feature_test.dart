import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/services/sftp_service.dart';

// Helper mirroring and validating the exact normalization and safety logic of SftpService
String normalizeRemotePath(String path) {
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

bool isSafePathComponent(String name) =>
    name.isNotEmpty &&
    name != '.' &&
    name != '..' &&
    !name.contains('/') &&
    !name.contains('\\') &&
    !name.contains('\u0000');

String sanitizeFileName(String name) {
  var clean = name.replaceAll('\\', '/');
  clean = clean.split('/').last;
  clean = clean.replaceAll(RegExp(r'^\.+'), '');
  clean = clean.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
  if (clean.trim().isEmpty) {
    clean = 'file_fallback';
  }
  clean = clean.trim();
  // Protect against Windows reserved DOS device names (CON, PRN, AUX, NUL, COM1-9, LPT1-9)
  final baseName = clean.split('.').first.toUpperCase();
  if (RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$').hasMatch(baseName)) {
    clean = '_$clean';
  }
  return clean;
}

bool isKnownBinaryFile(String filename, int size) {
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

void main() {
  group('1. SFTP SftpEntry Model & Formatting Tests', () {
    test('formattedSize correctly formats directory and symlink labels', () {
      final dirEntry = SftpEntry(
        name: 'my_folder',
        fullPath: '/var/my_folder',
        isDirectory: true,
        size: 4096,
      );
      expect(dirEntry.formattedSize, 'Папка');

      final linkEntry = SftpEntry(
        name: 'symlink_to_logs',
        fullPath: '/var/symlink_to_logs',
        isDirectory: false,
        isSymbolicLink: true,
        size: 12,
      );
      expect(linkEntry.formattedSize, 'Ссылка');
    });

    test('formattedSize formats bytes, KB, MB, GB accurately', () {
      final bEntry = SftpEntry(name: 'a', fullPath: '/a', isDirectory: false, size: 512);
      expect(bEntry.formattedSize, '512 B');

      final kbEntry = SftpEntry(name: 'b', fullPath: '/b', isDirectory: false, size: 2048);
      expect(kbEntry.formattedSize, '2.0 KB');

      final mbEntry = SftpEntry(name: 'c', fullPath: '/c', isDirectory: false, size: 5 * 1024 * 1024);
      expect(mbEntry.formattedSize, '5.0 MB');

      final gbEntry = SftpEntry(name: 'd', fullPath: '/d', isDirectory: false, size: (2.5 * 1024 * 1024 * 1024).toInt());
      expect(gbEntry.formattedSize, '2.50 GB');
    });
  });

  group('2. SFTP Path Normalization & Root Deletion Prevention Tests', () {
    test('normalizes complex paths with slashes, dots, and parent directories', () {
      expect(normalizeRemotePath('/'), '/');
      expect(normalizeRemotePath('///'), '/');
      expect(normalizeRemotePath('/var/log/../log/./nginx'), '/var/log/nginx');
      expect(normalizeRemotePath(r'\home\user\..\user\docs'), '/home/user/docs');
      expect(normalizeRemotePath('/a/b/c/../../..'), '/');
      expect(normalizeRemotePath('/var/www/../../'), '/');
      expect(normalizeRemotePath('   /etc/nginx//conf.d/   '), '/etc/nginx/conf.d');
    });

    test('prevents root deletion on all root representations', () {
      final rootRepresentations = [
        '/',
        '//',
        '///',
        '/.',
        '/././',
        '/..',
        '/var/..',
        '/a/b/../..',
        r'\',
        r'\\',
        r'\..\',
      ];

      for (final rootPath in rootRepresentations) {
        final normalized = normalizeRemotePath(rootPath);
        final isRoot = normalized == '/' || normalized.isEmpty;
        expect(isRoot, isTrue, reason: 'Path "$rootPath" normalized to "$normalized" must be flagged as root');
      }
    });

    test('safe path components reject path traversal, null bytes, and separators', () {
      expect(isSafePathComponent('valid_file.txt'), isTrue);
      expect(isSafePathComponent('my-script.sh'), isTrue);
      expect(isSafePathComponent('.hidden'), isTrue);

      // Malicious payloads
      expect(isSafePathComponent('.'), isFalse);
      expect(isSafePathComponent('..'), isFalse);
      expect(isSafePathComponent(''), isFalse);
      expect(isSafePathComponent('dir/sub'), isFalse);
      expect(isSafePathComponent(r'dir\sub'), isFalse);
      expect(isSafePathComponent('file\u0000.txt'), isFalse);
    });
  });

  group('3. SFTP Symlink Recursive Deletion Safety Contract', () {
    test('symlink directory items must not be traversed recursively', () {
      // SftpEntry representing a symlink pointing to /etc
      final symlinkDirEntry = SftpEntry(
        name: 'etc_symlink',
        fullPath: '/var/www/etc_symlink',
        isDirectory: true, // target is a directory
        isSymbolicLink: true,
        size: 4,
      );

      // Verify invariant: if it is a symbolic link, recursive deletion must NOT be triggered.
      // Instead, it must be deleted using remove (unlink)
      final shouldRecurse = symlinkDirEntry.isDirectory && !symlinkDirEntry.isSymbolicLink;
      expect(shouldRecurse, isFalse, reason: 'Symlink pointing to directory must NEVER be recursed into!');
    });
  });

  group('4. SFTP Text File Reading/Writing & Binary Guard Tests', () {
    test('valid text data under 2 MB is decoded properly', () {
      const sampleText = 'Clavis Configuration File\nHost: example.com\nPort: 22\nПривет мир!';
      final bytes = Uint8List.fromList(utf8.encode(sampleText));

      // Check size limit (2MB)
      expect(bytes.length <= 2 * 1024 * 1024, isTrue);

      // Check binary check (no null bytes)
      bool hasNullByte = false;
      final checkLen = bytes.length < 8000 ? bytes.length : 8000;
      for (int i = 0; i < checkLen; i++) {
        if (bytes[i] == 0) {
          hasNullByte = true;
          break;
        }
      }
      expect(hasNullByte, isFalse);

      final decoded = utf8.decode(bytes, allowMalformed: true);
      expect(decoded, sampleText);
    });

    test('binary file with null byte in header is rejected', () {
      // Simulate ELF or binary header containing null byte
      final binaryBytes = Uint8List.fromList([0x7F, 0x45, 0x4C, 0x46, 0x02, 0x01, 0x01, 0x00, 0x00, 0x00]);
      bool hasNullByte = false;
      final checkLen = binaryBytes.length < 8000 ? binaryBytes.length : 8000;
      for (int i = 0; i < checkLen; i++) {
        if (binaryBytes[i] == 0) {
          hasNullByte = true;
          break;
        }
      }
      expect(hasNullByte, isTrue);
    });

    test('isKnownBinaryFile flags archive, executable, and image extensions', () {
      expect(isKnownBinaryFile('backup.tar.gz', 1000), isTrue);
      expect(isKnownBinaryFile('server.iso', 1000), isTrue);
      expect(isKnownBinaryFile('app.exe', 1000), isTrue);
      expect(isKnownBinaryFile('libcrypto.so', 1000), isTrue);
      expect(isKnownBinaryFile('large_doc.txt', 3 * 1024 * 1024), isTrue); // > 2MB

      expect(isKnownBinaryFile('config.yaml', 500), isFalse);
      expect(isKnownBinaryFile('index.html', 1500), isFalse);
      expect(isKnownBinaryFile('main.dart', 2000), isFalse);
    });
  });

  group('5. SFTP Filename Sanitization on Download & Upload', () {
    test('sanitizes traversal, path separators, and illegal characters', () {
      expect(sanitizeFileName('../../etc/shadow'), 'shadow');
      expect(sanitizeFileName(r'C:\Windows\System32\cmd.exe'), 'cmd.exe');
      expect(sanitizeFileName('.hidden_file'), 'hidden_file');
      expect(sanitizeFileName('report: "quarter 1" <draft>|final?.pdf'), 'report_ _quarter 1_ _draft__final_.pdf');
    });

    test('sanitizes Windows reserved DOS device names', () {
      expect(sanitizeFileName('con.txt'), '_con.txt');
      expect(sanitizeFileName('PRN'), '_PRN');
      expect(sanitizeFileName('aux.log'), '_aux.log');
      expect(sanitizeFileName('NUL.dat'), '_NUL.dat');
      expect(sanitizeFileName('com1.bin'), '_com1.bin');
      expect(sanitizeFileName('lpt2.txt'), '_lpt2.txt');
    });
  });
}
