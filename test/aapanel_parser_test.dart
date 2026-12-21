import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/services/aapanel_parser.dart';

void main() {
  group('aaPanel output parser tests', () {
    test('parses typical aaPanel output with ANSI color sequences', () {
      const output = '''
\x1B[1;32m==================================================================\x1B[0m
\x1B[1;33maaPanel default info\x1B[0m
\x1B[1;32m==================================================================\x1B[0m
aaPanel Internet Address: https://198.51.100.24:8888/a4b8c9d0
aaPanel Internal Address: http://192.168.1.55:8888/a4b8c9d0
\x1B[0;36musername:\x1B[0m my_admin_user
\x1B[0;36mpassword:\x1B[0m SecretP@ss123!
\x1B[1;32m==================================================================\x1B[0m
''';

      final parsed = parseAaPanelOutput(output);
      expect(parsed, isNotNull);
      expect(parsed!.scheme, 'http'); // Prefers Internal Address
      expect(parsed.port, 8888);
      expect(parsed.entryPath, '/a4b8c9d0');
      expect(parsed.username, 'my_admin_user');
      expect(parsed.password, 'SecretP@ss123!');
    });

    test('parses clean output without colors and with https', () {
      const output = '''
aaPanel Internet Address: https://example.com:7800/login_secret
username: panel_operator
password: operator_pass
''';

      final parsed = parseAaPanelOutput(output);
      expect(parsed, isNotNull);
      expect(parsed!.scheme, 'https');
      expect(parsed.port, 7800);
      expect(parsed.entryPath, '/login_secret');
      expect(parsed.username, 'panel_operator');
      expect(parsed.password, 'operator_pass');
    });

    test('parses output when password is missing', () {
      const output = '''
aaPanel Internet Address: http://10.0.0.5:8888/admin
username: root_panel
''';

      final parsed = parseAaPanelOutput(output);
      expect(parsed, isNotNull);
      expect(parsed!.scheme, 'http');
      expect(parsed.port, 8888);
      expect(parsed.entryPath, '/admin');
      expect(parsed.username, 'root_panel');
      expect(parsed.password, isNull);
    });

    test('returns null for garbage or unrelated terminal text', () {
      const output = '''
Linux vps-server 5.15.0-89-generic #99-Ubuntu SMP
Last login: Mon Nov 9 12:00:00 2026 from 1.2.3.4
root@vps:~# ls -la /var/log
total 128
drwxr-xr-x 2 root root 4096 Nov 9 12:00 .
''';

      final parsed = parseAaPanelOutput(output);
      expect(parsed, isNull);
    });

    test('handles empty input cleanly', () {
      expect(parseAaPanelOutput(''), isNull);
      expect(parseAaPanelOutput('   \n  \r\n '), isNull);
    });

    test('sniffing condition check: matches URL but detects missing credentials for random links', () {
      const curlOutput = 'Downloading from https://example.com/releases/app.tar.gz... 100%';
      final parsed = parseAaPanelOutput(curlOutput);
      expect(parsed, isNotNull);
      // Sniffing rule specifies triggering ONLY when URL AND (username OR password) are found
      final triggersSniff = parsed != null && (parsed.username != null || parsed.password != null);
      expect(triggersSniff, isFalse);
    });
  });
}
