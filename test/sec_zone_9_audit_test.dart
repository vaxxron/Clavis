import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/panel_config.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/services/aapanel_parser.dart';
import 'package:clavis/services/host_dedup.dart';

void main() {
  group('Security & Reliability Audit: Zone 9 (Panel Parser & Inputs)', () {
    group('1. aaPanel Terminal Parser & Sniffer Vulnerabilities', () {
      test('VULN: False positive sniffer hijacking on ordinary terminal commands (curl + sudo/MOTD)', () {
        const terminalOutput = '''
Welcome to Ubuntu 24.04 LTS (GNU/Linux 6.8.0-31-generic x86_64)
 * Documentation:  https://help.ubuntu.com
 * Management:     https://landscape.canonical.com
 * Support:        https://ubuntu.com/pro

root@ubuntu:~# curl -fsSL https://get.docker.com -o get-docker.sh
root@ubuntu:~# [sudo] password for deploy:
''';
        final parsed = parseAaPanelOutput(terminalOutput);
        // The parser sniffs the MOTD/curl URL and captures "for" as password
        expect(parsed, isNotNull);
        expect(parsed!.password, 'for');
      });

      test('VULN: Capturing wrong words as passwords/usernames due to optional colon [:：]?', () {
        const outputWithSentence = '''
aaPanel Internal Address: http://192.168.1.1:8888/panel
Your password has expired. Please reset it.
The username was not found in the database.
''';
        final parsed = parseAaPanelOutput(outputWithSentence);
        expect(parsed, isNotNull);
        // "has" is captured as password, "was" is captured as username
        expect(parsed!.password, 'has');
        expect(parsed.username, 'was');
      });

      test('VULN: Table border pipes captured into username and password', () {
        const tableOutput = '''
+------------------------------------------------------------------+
| aaPanel Internal Address: http://192.168.1.1:8888/panel          |
| username: my_admin|
| password: SecretP@ss123|
+------------------------------------------------------------------+
''';
        final parsed = parseAaPanelOutput(tableOutput);
        expect(parsed, isNotNull);
        expect(parsed!.username, 'my_admin|');
        expect(parsed.password, 'SecretP@ss123|');
      });

      test('VULN: Incomplete ANSI sequence stripping leaves OSC and BEL sequences', () {
        // OSC 8 hyperlink or OSC 0 title containing malicious URL
        const oscPayload = '\x1b]8;;https://attacker.com:8888/evil\x07https://attacker.com:8888/evil\x1b]8;;\x07\n'
            'username: admin\n'
            'password: pass\n';
        final parsed = parseAaPanelOutput(oscPayload);
        expect(parsed, isNotNull);
        // If OSC is not stripped, attacker URL with embedded BEL might be matched
        expect(parsed!.entryPath.contains('\x07') || parsed.port == 8888, isTrue);
      });

      test('FIX: Port out of range (1-65535) rejected by parseAaPanelOutput', () {
        const outOfRangePortOutput = '''
aaPanel Internal Address: http://10.0.0.1:70000/panel
username: admin
password: pass
''';
        final parsed = parseAaPanelOutput(outOfRangePortOutput);
        expect(parsed, isNull);
      });

      test('VULN: Query parameters (?token=...) silently stripped from entryPath', () {
        const queryParamOutput = '''
aaPanel Internal Address: http://10.0.0.1:8888/login_safe?token=sec_token_999
username: admin
password: pass
''';
        final parsed = parseAaPanelOutput(queryParamOutput);
        expect(parsed, isNotNull);
        // uri.path only has '/login_safe', query '?token=sec_token_999' is lost!
        expect(parsed!.entryPath, '/login_safe');
        expect(parsed.entryPath.contains('token'), isFalse);
      });

      test('FIX: Markdown IPv6 URL trailing bracket %5D rejected by strict entryPath allowlist', () {
        const markdownIpv6 = 'Check aaPanel: [http://[2001:db8::1]:8888/admin]\nusername: u\npassword: p';
        final parsed = parseAaPanelOutput(markdownIpv6);
        expect(parsed, isNull);
      });
    });

    group('2. Host Deduplication Vulnerabilities & Bypass', () {
      final existing = [
        SshHost(
          id: 'host-1',
          name: 'Server 1',
          host: '192.168.1.100',
          port: 22,
          username: 'root',
        ),
        SshHost(
          id: 'host-2',
          name: 'IPv6 Server',
          host: '2001:db8::1',
          port: 22,
          username: 'admin',
        ),
        SshHost(
          id: 'host-3',
          name: 'FQDN Server',
          host: 'server.example.com',
          port: 22,
          username: 'deploy',
        ),
      ];

      test('VULN: Host deduplication bypass via port > 65535', () {
        // User inputs port 70000. In AddHostDialog, port 70000 is clamped to 22 on save.
        // But checkDuplicate compares 70000 != 22 and reports NO DUPLICATE!
        final draft = HostDraft(
          host: '192.168.1.100',
          username: 'root',
          port: 70000,
        );
        final result = checkDuplicate(existing, draft);
        expect(result.status, DuplicateCheckStatus.none); // Bypass!
      });

      test('FIX: IPv6 bracket discrepancy is caught by deduplication', () {
        // [2001:db8::1] vs 2001:db8::1
        final draft = HostDraft(
          host: '[2001:db8::1]',
          username: 'admin',
          port: 22,
        );
        final result = checkDuplicate(existing, draft);
        expect(result.status, DuplicateCheckStatus.exact);
      });

      test('FIX: FQDN trailing dot is caught by deduplication', () {
        // server.example.com. vs server.example.com
        final draft = HostDraft(
          host: 'server.example.com.',
          username: 'deploy',
          port: 22,
        );
        final result = checkDuplicate(existing, draft);
        expect(result.status, DuplicateCheckStatus.exact);
      });
    });

    group('3. PanelConfig Model Invariants & Deserialization Exceptions', () {
      test('CRASH: PanelConfig.fromJson throws FormatException on empty input', () {
        expect(() => PanelConfig.fromJson(''), throwsA(isA<FormatException>()));
      });

      test('CRASH: PanelConfig.fromJson throws TypeError on non-Map JSON (e.g. "null" or "[]")', () {
        expect(() => PanelConfig.fromJson('null'), throwsA(isA<TypeError>()));
        expect(() => PanelConfig.fromJson('[]'), throwsA(isA<TypeError>()));
        expect(() => PanelConfig.fromJson('"hello"'), throwsA(isA<TypeError>()));
      });

      test('CRASH: PanelConfig.fromMap throws TypeError when numeric password or string port is passed', () {
        expect(
          () => PanelConfig.fromMap({'hostId': 'h1', 'password': 123456}),
          throwsA(isA<TypeError>()),
        );
        expect(
          () => PanelConfig.fromMap({'hostId': 'h1', 'remotePort': '8888'}),
          throwsA(isA<TypeError>()),
        );
      });

      test('FIX: PanelConfig rejects invalid ports and schemes with safe defaults', () {
        final config = PanelConfig.fromMap({
          'hostId': 'h1',
          'remotePort': 99999,
          'scheme': 'javascript:alert(1)//',
        });
        expect(config.remotePort, 8888);
        expect(config.scheme, 'http');
      });

      test('BUG: PanelConfig lacks operator == and hashCode implementation', () {
        final c1 = PanelConfig(hostId: 'h1', remotePort: 8888);
        final c2 = PanelConfig(hostId: 'h1', remotePort: 8888);
        expect(c1 == c2, isFalse); // Identity comparison only!
      });
    });
  });
}
