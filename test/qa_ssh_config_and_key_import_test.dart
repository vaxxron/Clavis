import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/services/host_dedup.dart';
import 'package:clavis/services/key_service.dart';
import 'package:clavis/services/quick_connect_service.dart';
import 'package:clavis/services/ssh_config_service.dart';
import 'package:clavis/services/storage_service.dart';
import 'package:clavis/services/vault_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    VaultService.setActiveDek(VaultService.generateRandomBytes(32));
  });

  tearDown(() async {
    VaultService.lock();
  });

  group('OpenSSH Config & Local Keys Import Integration Tests', () {
    test('1. SshConfigService parses IdentityFile, expands path, and sets SshAuthType.privateKey', () {
      const sampleConfig = '''
# Test SSH config
Host demo-vps
    HostName 192.0.2.17
    User admin
    Port 2222
    IdentityFile ~/.ssh/id_ed25519

Host demo-lab
    HostName 198.51.100.120
    User root
    IdentityFile "~/.ssh/id_rsa"

Host wildcard-*
    User ignored
''';

      final entries = SshConfigService.parseConfigContent(sampleConfig);
      expect(entries.length, equals(2));

      final e1 = entries[0];
      expect(e1.hostAlias, equals('demo-vps'));
      expect(e1.hostName, equals('192.0.2.17'));
      expect(e1.username, equals('admin'));
      expect(e1.port, equals(2222));
      expect(e1.identityFile, equals('~/.ssh/id_ed25519'));

      final e2 = entries[1];
      expect(e2.hostAlias, equals('demo-lab'));
      expect(e2.hostName, equals('198.51.100.120'));
      expect(e2.username, equals('root'));
      expect(e2.port, equals(22));
      expect(e2.identityFile, equals('~/.ssh/id_rsa'));

      // expandHomePath test
      final expanded = SshConfigService.expandHomePath('~/.ssh/id_ed25519');
      expect(expanded.contains('~'), isFalse);
      expect(expanded.endsWith('id_ed25519'), isTrue);

      // toDraftHost preserves alias name!
      final host1 = e1.toDraftHost();
      expect(host1.name, equals('demo-vps'));
      expect(host1.host, equals('192.0.2.17'));
      expect(host1.port, equals(2222));
      expect(host1.username, equals('admin'));

      // If privateKey is present, authType is privateKey
      const keyEntry = SshConfigEntry(
        hostAlias: 'my-alias',
        hostName: '10.0.0.1',
        username: 'root',
        privateKey: '-----BEGIN OPENSSH PRIVATE KEY-----\ntest\n-----END OPENSSH PRIVATE KEY-----',
      );
      final keyHost = keyEntry.toDraftHost();
      expect(keyHost.authType, equals(SshAuthType.privateKey));
      expect(keyHost.privateKey, contains('OPENSSH PRIVATE KEY'));
    });

    test('2. SshConfigService.importEntriesAsHosts imports hosts into Clavis vault preserving alias and deduplicating', () async {
      expect(await StorageService.loadHosts(), isEmpty);

      const entries = [
        SshConfigEntry(
          hostAlias: 'demo-vps',
          hostName: '192.0.2.17',
          username: 'root',
          port: 22,
        ),
        SshConfigEntry(
          hostAlias: 'yandex-station',
          hostName: '192.168.1.55',
          username: 'root',
          port: 22,
          privateKey: 'mock_key',
        ),
      ];

      final count = await SshConfigService.importEntriesAsHosts(entries);
      expect(count, equals(2));

      final hosts = await StorageService.loadHosts();
      expect(hosts.length, equals(2));

      final h1 = hosts.firstWhere((h) => h.name == 'demo-vps');
      expect(h1.host, equals('192.0.2.17'));

      final h2 = hosts.firstWhere((h) => h.name == 'yandex-station');
      expect(h2.host, equals('192.168.1.55'));
      expect(h2.authType, equals(SshAuthType.privateKey));
      expect(h2.privateKey, equals('mock_key'));

      // Running import again deduplicates without duplicate entries
      final reimportCount = await SshConfigService.importEntriesAsHosts(entries);
      expect(reimportCount, equals(0));
    });

    test('3. KeyService.importDiscoveredKeys securely imports keys into vault and prevents duplicates', () async {
      expect(await StorageService.loadKeys(), isEmpty);

      final discovered = [
        const DiscoveredKey(
          name: 'id_ed25519',
          path: '/path/id_ed25519',
          type: 'ed25519',
          privateKey: 'mock_priv_ed',
          publicKey: 'ssh-ed25519 AAAA mock_ed',
        ),
        const DiscoveredKey(
          name: 'id_rsa',
          path: '/path/id_rsa',
          type: 'rsa',
          privateKey: 'mock_priv_rsa',
          publicKey: 'ssh-rsa AAAA mock_rsa',
        ),
      ];

      final imported = await KeyService.importDiscoveredKeys(discovered);
      expect(imported, equals(2));

      final loaded = await StorageService.loadKeys();
      expect(loaded.length, equals(2));
      expect(loaded.any((k) => k.name == 'id_ed25519' && k.type == 'ed25519'), isTrue);
      expect(loaded.any((k) => k.name == 'id_rsa' && k.type == 'rsa'), isTrue);

      // Re-importing same keys skips duplicates
      final reimportCount = await KeyService.importDiscoveredKeys(discovered);
      expect(reimportCount, equals(0));
    });

    test('4. HostDraft and QuickConnectItem preserve server alias and credentials', () {
      const item = QuickConnectItem(
        id: 'cfg_1',
        name: 'demo-vps',
        username: 'root',
        host: '192.0.2.17',
        port: 22,
        source: QuickConnectSource.sshConfig,
        privateKey: 'priv_key_data',
      );

      final host = item.toSshHost();
      expect(host.name, equals('demo-vps'));
      expect(host.host, equals('192.0.2.17'));
      expect(host.authType, equals(SshAuthType.privateKey));
      expect(host.privateKey, equals('priv_key_data'));

      final draft = HostDraft(
        id: item.id,
        name: item.name,
        host: item.host,
        username: item.username,
        port: item.port,
        authType: SshAuthType.privateKey,
        privateKey: item.privateKey,
      );

      expect(draft.name, equals('demo-vps'));
      expect(draft.authType, equals(SshAuthType.privateKey));
      expect(draft.privateKey, equals('priv_key_data'));
    });
  });
}
