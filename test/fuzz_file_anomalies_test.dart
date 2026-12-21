import 'package:flutter_test/flutter_test.dart';

// Pure logic mirror to verify storage_view sanitization invariants
String sanitizeFileName(String name) {
  var clean = name.replaceAll('\\', '/');
  clean = clean.split('/').last;
  clean = clean.replaceAll(RegExp(r'^\.+'), '');
  clean = clean.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
  if (clean.trim().isEmpty) {
    clean = 'file_${DateTime.now().millisecondsSinceEpoch}';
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

bool isRootDeletionPrevented(String remotePath) {
  final cleanPath = remotePath.trim();
  if (cleanPath == '/' || cleanPath.isEmpty) {
    return true; // prevented
  }
  return false; // NOT prevented!
}

void main() {
  group('Fuzz 3.1 - Root Deletion Bypass & Canonical Path Flaws', () {
    test('Bypass of cleanPath == "/" check via alternative root representations', () {
      final bypassCandidates = [
        '//',
        '///',
        '////',
        '/..',
        '/./',
        '/.',
        '/root/..',
        '/etc/..',
        '// ',
      ];

      for (final path in bypassCandidates) {
        final prevented = isRootDeletionPrevented(path);
        expect(prevented, isFalse, reason: 'Path "$path" should bypass the naive check');
      }
    });
  });

  group('Fuzz 3.2 - Null Byte (\\u0000) Injection', () {
    test('sanitizeFileName fails to strip null bytes', () {
      const maliciousName = 'malicious.exe\u0000.pdf';
      final sanitized = sanitizeFileName(maliciousName);
      expect(sanitized.contains('\u0000'), isTrue, reason: 'Null byte is NOT filtered by sanitizeFileName!');
    });
  });

  group('Fuzz 3.3 - BiDi RTL Override (\\u202E) Trojan Filenames', () {
    test('sanitizeFileName preserves BiDi override characters allowing extension spoofing', () {
      const bidiPayload = 'invoice_\u202Efdp.exe';
      final sanitized = sanitizeFileName(bidiPayload);
      expect(sanitized.contains('\u202E'), isTrue, reason: 'BiDi character was not removed!');

      final isBinary = isKnownBinaryFile(sanitized, 1024);
      expect(isBinary, isTrue, reason: 'Ends with .exe, but UI displays as .pdf!');
    });

    test('BiDi with Pop Directional Formatting bypasses isKnownBinaryFile', () {
      const stealthPayload = 'malicious.exe\u202C';
      final isBinary = isKnownBinaryFile(stealthPayload, 1024);
      expect(isBinary, isFalse, reason: 'Trailing formatting char bypasses endsWith detection!');
    });
  });

  group('Fuzz 3.4 - Special Files (/dev/zero, /dev/urandom) & Infinite Streams', () {
    test('Progress calculation crashes with UnsupportedError (Infinity to int) when stat.size == 0', () {
      const totalBytes = 0;
      const sentBytes = 65536;

      final transferProgress = sentBytes / totalBytes;
      expect(transferProgress, equals(double.infinity));
      expect(() => (transferProgress * 100).toInt(), throwsA(isA<UnsupportedError>()));
    });
  });

  group('Fuzz 3.5 - Windows DOS Reserved Devices and Trailing Dots/Spaces', () {
    test(r'sanitizeFileName misses CONIN$, CONOUT$, CLOCK$', () {
      final unhandledDosDevices = [r'CONIN$', r'CONOUT$', r'CLOCK$'];
      for (final dev in unhandledDosDevices) {
        final sanitized = sanitizeFileName(dev);
        expect(sanitized.startsWith('_'), isFalse, reason: 'DOS device $dev was not sanitized!');
      }
    });

    test('sanitizeFileName allows trailing dots and spaces that strip on Windows', () {
      const dangerousTrailing = 'secret.txt. . . ';
      final sanitized = sanitizeFileName(dangerousTrailing);
      expect(sanitized.endsWith('.'), isTrue, reason: 'Trailing dots are preserved and will be collapsed by Windows Win32 API!');
    });
  });
}
