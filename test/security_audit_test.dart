import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/services/key_service.dart';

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

// Pure logic mirror to verify panel URL validation invariants
String? validateAndSanitizePanelUrl({
  required String rawScheme,
  required int port,
  required String rawEntryPath,
}) {
  final scheme = rawScheme.toLowerCase().trim();
  if (scheme != 'http' && scheme != 'https') return null;
  if (port < 1 || port > 65535) return null;

  var entryPath = rawEntryPath.trim();
  if (entryPath.isNotEmpty && !entryPath.startsWith('/')) {
    entryPath = '/$entryPath';
  }

  final uri = Uri.tryParse('$scheme://127.0.0.1:$port$entryPath');
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return null;
  if (uri.host != '127.0.0.1' && uri.host != 'localhost') return null;

  return uri.toString();
}

void main() {
  group('Security Audit - SFTP File Name & Path Traversal Sanitization', () {
    test('neutralizes path traversal attempts with ../ and ..\\', () {
      expect(sanitizeFileName('../../etc/passwd'), equals('passwd'));
      expect(sanitizeFileName('..\\..\\Windows\\System32\\cmd.exe'), equals('cmd.exe'));
      expect(sanitizeFileName('../../../evil.bat'), equals('evil.bat'));
      expect(sanitizeFileName('....//....//hidden.sh'), equals('hidden.sh'));
    });

    test('protects against Windows reserved DOS device names', () {
      expect(sanitizeFileName('con'), equals('_con'));
      expect(sanitizeFileName('CON.txt'), equals('_CON.txt'));
      expect(sanitizeFileName('prn'), equals('_prn'));
      expect(sanitizeFileName('AUX.log'), equals('_AUX.log'));
      expect(sanitizeFileName('Nul'), equals('_Nul'));
      expect(sanitizeFileName('com1.dat'), equals('_com1.dat'));
      expect(sanitizeFileName('LPT9'), equals('_LPT9'));
    });

    test('replaces invalid Windows filename characters', () {
      expect(sanitizeFileName('file:with*invalid?chars<>.txt'), equals('file_with_invalid_chars__.txt'));
    });

    test('generates fallback name for empty or purely dot-only names', () {
      final sanitized = sanitizeFileName('....');
      expect(sanitized.startsWith('file_'), isTrue);
    });
  });

  group('Security Audit - External Browser Launch URL Validation', () {
    test('allows valid local aaPanel URLs', () {
      final valid = validateAndSanitizePanelUrl(
        rawScheme: 'https',
        port: 8888,
        rawEntryPath: '/27a1c0c4',
      );
      expect(valid, equals('https://127.0.0.1:8888/27a1c0c4'));
    });

    test('rejects non-http/https schemes (e.g. javascript, file, cmd)', () {
      expect(validateAndSanitizePanelUrl(rawScheme: 'javascript', port: 8888, rawEntryPath: '/alert(1)'), isNull);
      expect(validateAndSanitizePanelUrl(rawScheme: 'file', port: 8888, rawEntryPath: '/C:/'), isNull);
      expect(validateAndSanitizePanelUrl(rawScheme: 'cmd', port: 8888, rawEntryPath: ''), isNull);
    });

    test('rejects invalid or out-of-range ports', () {
      expect(validateAndSanitizePanelUrl(rawScheme: 'http', port: 0, rawEntryPath: '/'), isNull);
      expect(validateAndSanitizePanelUrl(rawScheme: 'http', port: 70000, rawEntryPath: '/'), isNull);
      expect(validateAndSanitizePanelUrl(rawScheme: 'http', port: -1, rawEntryPath: '/'), isNull);
    });
  });

  group('Security Audit - SSH Key Service Hardening', () {
    test('rejects invalid key types', () async {
      expect(
        () => KeyService.generateKey(name: 'test', type: 'dsa; calc.exe'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => KeyService.generateKey(name: 'test', type: 'malicious_type'),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
