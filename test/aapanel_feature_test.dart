import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/panel_config.dart';
import 'package:clavis/services/aapanel_parser.dart';

void main() {
  group('1. aaPanel Console Output Parsing & IPv6 Support', () {
    test('parses IPv6 address in aaPanel URL correctly', () {
      const output = '''
==================================================================
aaPanel default info
==================================================================
aaPanel Internet Address: https://[2001:db8:85a3::8a2e:370:7334]:8888/a4b8c9d0
username: admin_v6
password: PasswordV6!
==================================================================
''';
      final parsed = parseAaPanelOutput(output);
      expect(parsed, isNotNull);
      expect(parsed!.scheme, 'https');
      expect(parsed.port, 8888);
      expect(parsed.entryPath, '/a4b8c9d0');
      expect(parsed.username, 'admin_v6');
      expect(parsed.password, 'PasswordV6!');
    });

    test('parses localhost IPv6 [::1] loopback address', () {
      const output = '''
aaPanel Internal Address: http://[::1]:7800/login_safe
username: local_v6
password: local_password
''';
      final parsed = parseAaPanelOutput(output);
      expect(parsed, isNotNull);
      expect(parsed!.scheme, 'http');
      expect(parsed.port, 7800);
      expect(parsed.entryPath, '/login_safe');
      expect(parsed.username, 'local_v6');
      expect(parsed.password, 'local_password');
    });

    test('prefers Internal Address over External/Internet Address even with IPv6', () {
      const output = '''
aaPanel Internet Address: https://[2001:db8::1]:8888/ext_path
aaPanel Internal Address: http://192.168.1.100:8888/int_path
username: my_user
password: my_password
''';
      final parsed = parseAaPanelOutput(output);
      expect(parsed, isNotNull);
      expect(parsed!.scheme, 'http');
      expect(parsed.entryPath, '/int_path');
    });
  });

  group('2. aaPanel Multilingual Credentials & ANSI Stripping', () {
    test('parses Russian console prompts (логин, пароль, пользователь)', () {
      const outputRu1 = '''
aaPanel Internet Address: http://10.0.0.1:8888/panel_ru
логин: ru_admin
пароль: ru_secret_pass
''';
      final parsed1 = parseAaPanelOutput(outputRu1);
      expect(parsed1, isNotNull);
      expect(parsed1!.username, 'ru_admin');
      expect(parsed1.password, 'ru_secret_pass');

      const outputRu2 = '''
aaPanel Internet Address: http://10.0.0.1:8888/panel_ru2
пользователь: ru_admin_2
пароль: ru_pass_2
''';
      final parsed2 = parseAaPanelOutput(outputRu2);
      expect(parsed2, isNotNull);
      expect(parsed2!.username, 'ru_admin_2');
      expect(parsed2.password, 'ru_pass_2');
    });

    test('parses Chinese console prompts (用户名, 密码)', () {
      const outputCn = '''
aaPanel Internet Address: http://10.0.0.2:8888/panel_cn
用户名: cn_admin
密码: cn_secret_123
''';
      final parsed = parseAaPanelOutput(outputCn);
      expect(parsed, isNotNull);
      expect(parsed!.username, 'cn_admin');
      expect(parsed.password, 'cn_secret_123');
    });

    test('strips intense ANSI color sequences without mangling credentials', () {
      const ansiColored = '''
\x1B[38;5;196m==================================================================\x1B[0m
\x1B[1;34m\x1B[4maaPanel default info\x1B[0m
\x1B[38;5;196m==================================================================\x1B[0m
\x1B[32maaPanel Internet Address:\x1B[0m \x1B[4mhttp://192.168.1.50:8888/secure_entry\x1B[0m
\x1B[33musername:\x1B[0m \x1B[1madmin_colored\x1B[0m
\x1B[33mpassword:\x1B[0m \x1B[1mPass#Colored\$123\x1B[0m
''';
      final parsed = parseAaPanelOutput(ansiColored);
      expect(parsed, isNotNull);
      expect(parsed!.scheme, 'http');
      expect(parsed.port, 8888);
      expect(parsed.entryPath, '/secure_entry');
      expect(parsed.username, 'admin_colored');
      expect(parsed.password, 'Pass#Colored\$123');
    });
  });

  group('3. aaPanel URL Path & Port Fallback Normalization', () {
    test('normalizes root path, trailing slashes, and missing leading slash', () {
      const outputTrailingSlash = 'aaPanel Internet Address: http://10.0.0.1:8888/my_path/\nusername: u\npassword: p';
      final parsed1 = parseAaPanelOutput(outputTrailingSlash);
      expect(parsed1!.entryPath, '/my_path');

      const outputRootSlash = 'aaPanel Internet Address: http://10.0.0.1:8888/\nusername: u\npassword: p';
      final parsed2 = parseAaPanelOutput(outputRootSlash);
      expect(parsed2!.entryPath, '');
    });

    test('port fallback: defaults to 443 for https and 8888 for http', () {
      const httpsNoPort = 'aaPanel Internet Address: https://panel.example.com/login\nusername: u\npassword: p';
      final parsedHttps = parseAaPanelOutput(httpsNoPort);
      expect(parsedHttps!.port, 443);

      const httpNoPort = 'aaPanel Internet Address: http://panel.example.com/login\nusername: u\npassword: p';
      final parsedHttp = parseAaPanelOutput(httpNoPort);
      expect(parsedHttp!.port, 8888);
    });
  });

  group('4. PanelConfig Model Invariants', () {
    test('preserves all fields through JSON serialization and handles defaults', () {
      final config = PanelConfig(
        hostId: 'host_v6_test',
        scheme: 'https',
        remotePort: 8888,
        entryPath: '/v6_panel',
        username: 'v6_user',
        password: 'v6_password',
      );

      final jsonStr = config.toJson();
      final restored = PanelConfig.fromJson(jsonStr);

      expect(restored.hostId, 'host_v6_test');
      expect(restored.scheme, 'https');
      expect(restored.remotePort, 8888);
      expect(restored.entryPath, '/v6_panel');
      expect(restored.username, 'v6_user');
      expect(restored.password, 'v6_password');
    });
  });
}
