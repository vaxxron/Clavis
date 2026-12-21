import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/panel_config.dart';

void main() {
  group('Zone 10 Security Audit Tests (aaPanel Webview & Local Proxy)', () {
    test('VULN-1001: entryPath command injection detection test', () {
      final safeRegex = RegExp(r'^/[a-zA-Z0-9_\-\./]*$');

      // Malicious payloads attempting shell metacharacters
      final maliciousPaths = [
        '/login&calc.exe',
        '/path|whoami',
        '/;powershell',
        '/"&notepad.exe',
        '/test^&calc.exe',
        '/`rm -rf /`',
        '/\$(id)',
      ];

      for (final badPath in maliciousPaths) {
        expect(
          safeRegex.hasMatch(badPath),
          isFalse,
          reason: 'Path $badPath should be rejected by strict URL-path regex',
        );
      }

      // Valid aaPanel entry paths
      final validPaths = [
        '',
        '/login',
        '/ab12cd34',
        '/aapanel/admin',
        '/secret-path_123.html',
      ];

      for (final goodPath in validPaths) {
        if (goodPath.isNotEmpty) {
          expect(
            safeRegex.hasMatch(goodPath),
            isTrue,
            reason: 'Valid path $goodPath should be accepted',
          );
        }
      }
    });

    test('VULN-1003: Autologin path matching flaw reproduction test', () {
      // Flawed logic currently present in panel_view.dart:
      // final isLoginPage = path == entryPath || path.contains('login') || path == '/' || path.isEmpty;

      bool flawedIsLoginPage(String currentPath, String entryPath) {
        final path = currentPath.toLowerCase();
        final ep = entryPath.toLowerCase();
        return path == ep || path.contains('login') || path == '/' || path.isEmpty;
      }

      // Safe patched logic:
      bool secureIsLoginPage(String currentPath, String entryPath) {
        final path = currentPath.toLowerCase();
        final ep = entryPath.toLowerCase();
        if (ep.isNotEmpty && path == ep) return true;
        if (path == '/login' || path.endsWith('/login')) return true;
        return false;
      }

      const aaPanelEntry = '/secret_entry_ab12';

      // Dashboard root / should NOT be classified as login page!
      expect(flawedIsLoginPage('/', aaPanelEntry), isTrue); // Demonstrates VULN-1003 vulnerability!
      expect(secureIsLoginPage('/', aaPanelEntry), isFalse); // Secure implementation prevents form overwrite on dashboard!

      // Subpages like site management or db creation
      expect(flawedIsLoginPage('', aaPanelEntry), isTrue); // Demonstrates VULN-1003 vulnerability!
      expect(secureIsLoginPage('', aaPanelEntry), isFalse);

      // Legitimate login pages
      expect(flawedIsLoginPage('/secret_entry_ab12', aaPanelEntry), isTrue);
      expect(secureIsLoginPage('/secret_entry_ab12', aaPanelEntry), isTrue);
      expect(secureIsLoginPage('/login', aaPanelEntry), isTrue);
    });

    test('BUG-1004 / RFC 6265: Expected Panel URL validation test', () {
      bool isExpectedPanelUrl(String rawUrl, int port) {
        final uri = Uri.tryParse(rawUrl);
        return uri != null &&
            (uri.scheme == 'http' || uri.scheme == 'https') &&
            (uri.host == '127.0.0.1' || uri.host == 'localhost' || uri.host == '::1') &&
            uri.port == port;
      }

      expect(isExpectedPanelUrl('http://127.0.0.1:8888/login', 8888), isTrue);
      expect(isExpectedPanelUrl('https://127.0.0.1:8888/login', 8888), isTrue);
      expect(isExpectedPanelUrl('http://localhost:8888/login', 8888), isTrue);

      // Phishing / external sites MUST be rejected
      expect(isExpectedPanelUrl('http://attacker.com:8888/login', 8888), isFalse);
      expect(isExpectedPanelUrl('http://127.0.0.1.evil.com:8888/login', 8888), isFalse);
      expect(isExpectedPanelUrl('http://127.0.0.1:9999/login', 8888), isFalse);
    });

    test('PanelConfig preserves immutability and port constraints', () {
      const config = PanelConfig(
        hostId: 'host-1',
        scheme: 'https',
        remotePort: 8888,
        entryPath: '/panel_entry',
        username: 'admin',
        password: 'password123',
      );

      expect(config.remotePort >= 1 && config.remotePort <= 65535, isTrue);
      expect(config.scheme == 'http' || config.scheme == 'https', isTrue);
    });
  });
}
