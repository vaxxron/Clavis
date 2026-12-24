import 'dart:io' show Platform;
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_snippet.dart';
import 'package:clavis/services/aapanel_parser.dart';
import 'package:clavis/services/known_hosts_service.dart';
import 'package:clavis/services/quick_connect_service.dart';
import 'package:clavis/services/ssh_config_service.dart';
import 'package:clavis/services/ssh_service.dart';
import 'package:clavis/services/storage_service.dart';
import 'package:clavis/services/update_service.dart';
import 'package:clavis/services/vault_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    StorageService.setStorageForTesting(const FlutterSecureStorage());
    VaultService.useDirectKdfInTests = true;
    VaultService.lock();
    await StorageService.clearAll();
  });

  tearDown(() async {
    VaultService.useDirectKdfInTests = false;
    VaultService.lock();
    await StorageService.clearAll();
  });

  group('Security Hardening Regression Tests', () {
    test('StorageService never saves plaintext *_corrupted_salvage and addSnippet does not deadlock', () async {
      final dek = VaultService.generateRandomBytes(VaultService.dekLengthBytes);
      VaultService.setActiveDek(dek);

      // Simulate corrupted JSON encrypted with valid MAC
      final encInvalidJson = await VaultService.encryptString(
        '{"secret_password": "not_a_json_list"',
        storageKey: 'clavis_ssh_hosts',
        dek: dek,
      );
      await StorageService.rawStorage.write(key: 'clavis_ssh_hosts', value: encInvalidJson);
      StorageService.clearSensitiveCaches();

      await expectLater(
        StorageService.loadHosts(),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      final salvage = await StorageService.rawStorage.read(key: 'clavis_ssh_hosts_corrupted_salvage');
      if (salvage != null) {
        expect(salvage.startsWith(VaultService.versionPrefix), isTrue);
        expect(salvage.contains('secret_password'), isFalse);
      }

      // Snippets deadlock check on fresh storage
      final snippets = await StorageService.loadSnippets();
      expect(snippets, isNotEmpty);
      await StorageService.addSnippet(SshSnippet(id: 'custom1', title: 'Test', command: 'ls\n'));
      final updated = await StorageService.loadSnippets();
      expect(updated.any((s) => s.id == 'custom1'), isTrue);
    });

    test('UpdateService rejects cleartext public IPv4 URLs and missing SHA-256', () async {
      final updater = UpdateService();
      updater.initialize(serverUrl: 'http://203.0.113.10/updates');
      expect(updater.lastCheckError, isNotNull);

      updater.initialize(serverUrl: 'https://updates.clavis.internal');
      // Use a compatible package so this test reaches the checksum check on every desktop OS.
      final package = switch (Platform.operatingSystem) {
        'linux' => 'Clavis_v1.2.0_linux_x64.tar.gz',
        'macos' => 'Clavis_v1.2.0.dmg',
        'windows' => 'ClavisSetup_v1.2.0.exe',
        _ => throw UnsupportedError(Platform.operatingSystem),
      };
      final noShaUpdate = UpdateInfo(
        version: '1.2.0',
        downloadUrl: 'https://updates.clavis.internal/$package',
        changelog: 'Test',
        isForceUpdate: false,
        releaseDate: DateTime.now(),
        sha256: null,
      );
      expect(UpdateService.compatiblePackage(noShaUpdate.downloadUrl, Platform.operatingSystem), isTrue);
      final downloaded = await updater.downloadUpdate(noShaUpdate);
      expect(downloaded, isFalse);
      expect(updater.downloadErrorNotifier.value, contains('SHA-256'));
    });

    test('parseAaPanelOutput rejects shell metacharacters, traversal, and invalid ports', () {
      const injectedPath = '''
aaPanel Internal Address: http://192.168.1.5:8888/login&calc.exe
username: admin
password: secret
''';
      expect(parseAaPanelOutput(injectedPath), isNull);

      const zeroPort = '''
aaPanel Internal Address: http://192.168.1.5:0/login
username: admin
''';
      expect(parseAaPanelOutput(zeroPort), isNull);

      const traversalPath = '''
aaPanel Internal Address: http://192.168.1.5:8888/../etc/passwd
username: admin
''';
      expect(parseAaPanelOutput(traversalPath), isNull);
    });

    test('SshConfigService isolates Match blocks, skips negations, and validates ports', () {
      const config = '''
Host prod-web
    HostName 10.0.0.5
    User deploy
    Port 2222

Match host *.internal exec "test -f /tmp/x"
    HostName 127.0.0.2
    User evil
    Port 99999

Host !ignored.host *.wildcard
    HostName 1.2.3.4
''';
      final entries = SshConfigService.parseConfigContent(config);
      expect(entries.length, equals(1));
      expect(entries.first.hostAlias, equals('prod-web'));
      expect(entries.first.hostName, equals('10.0.0.5'));
      expect(entries.first.username, equals('deploy'));
      expect(entries.first.port, equals(2222));
    });

    test('KnownHostsService rejects invalid key types and canonicalizes IPv6', () async {
      VaultService.setActiveDek(VaultService.generateRandomBytes(VaultService.dekLengthBytes));
      KnownHostsService.promptHandler = (_) async => true;
      final fp = Uint8List.fromList([
        0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88,
        0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00,
      ]);

      // Rejects ANSI escape / space in key type
      final badTypeAccepted = await KnownHostsService.verifyHostKey(
        host: '10.0.0.1',
        port: 22,
        type: 'ssh-ed25519\x1b[31m',
        fingerprint: fp,
      );
      expect(badTypeAccepted, isFalse);

      // Canonicalizes IPv6 [2001:0db8::1] and 2001:db8::1
      final ok = await KnownHostsService.verifyHostKey(
        host: '2001:0db8::1',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: fp,
      );
      expect(ok, isTrue);

      KnownHostsService.promptHandler = null;
      final cachedHit = await KnownHostsService.verifyHostKey(
        host: '[2001:db8::1]',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: fp,
      );
      expect(cachedHit, isTrue);
    });

    test('QuickConnectService rejects CLI flag injections and malformed ports', () {
      expect(QuickConnectService.parseManualInput('-o ProxyCommand=calc user@host'), isNull);
      expect(QuickConnectService.parseManualInput('user@host:abc'), isNull);
      expect(QuickConnectService.parseManualInput('user@host:99999'), isNull);
      final valid = QuickConnectService.parseManualInput('ssh admin@example.com:2222');
      expect(valid, isNotNull);
      expect(valid!.username, equals('admin'));
      expect(valid.host, equals('example.com'));
      expect(valid.port, equals(2222));
    });

    test('TerminalThrottledBuffer strips dangerous CSI DoS sequences and preserves valid SGR', () {
      const payload = '\x1b[32mOK\x1b[0m \x1b[999999b \x1b[8;50000;50000t \x1b[38;2m';
      final clean = TerminalThrottledBuffer.sanitizeTerminalOutput(payload);
      expect(clean, contains('\x1b[32mOK\x1b[0m'));
      expect(clean.contains('999999b'), isFalse);
      expect(clean.contains('50000;50000t'), isFalse);
      expect(clean.contains('38;2m'), isFalse);
    });
  });
}
