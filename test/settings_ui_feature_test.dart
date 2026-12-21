import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:clavis/models/panel_config.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/models/ssh_key.dart';
import 'package:clavis/models/ssh_tunnel.dart';
import 'package:clavis/services/storage_service.dart';
import 'package:clavis/services/vault_service.dart';
import 'package:clavis/widgets/settings_dialog.dart';

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    VaultService.useDirectKdfInTests = true;
    VaultService.setActiveDek(VaultService.generateRandomBytes(32));
  });

  tearDown(() {
    VaultService.lock();
  });

  group('1. Localization (RU/EN) Resource Integrity Tests', () {
    test('app_ru.arb and app_en.arb contain valid JSON and matching core navigation keys', () {
      final ruFile = File('lib/l10n/app_ru.arb');
      final enFile = File('lib/l10n/app_en.arb');

      expect(ruFile.existsSync(), isTrue);
      expect(enFile.existsSync(), isTrue);

      final Map<String, dynamic> ruJson = json.decode(ruFile.readAsStringSync());
      final Map<String, dynamic> enJson = json.decode(enFile.readAsStringSync());

      final coreNavKeys = [
        'navServers',
        'navTunnels',
        'navKeys',
        'navStorage',
        'navPanel',
        'navSettings',
      ];

      for (final key in coreNavKeys) {
        expect(ruJson.containsKey(key), isTrue, reason: 'app_ru.arb is missing $key');
        expect(enJson.containsKey(key), isTrue, reason: 'app_en.arb is missing $key');
        expect(ruJson[key].toString().isNotEmpty, isTrue);
        expect(enJson[key].toString().isNotEmpty, isTrue);
      }

      final coreSettingsKeys = [
        'settingLanguageTitle',
        'settingLanguageSubtitle',
        'languageRussian',
        'languageEnglish',
        'btnCancel',
        'btnDelete',
      ];

      for (final key in coreSettingsKeys) {
        expect(ruJson.containsKey(key), isTrue, reason: 'app_ru.arb is missing $key');
        expect(enJson.containsKey(key), isTrue, reason: 'app_en.arb is missing $key');
      }
    });

    test('StorageService persists and loads language correctly', () async {
      await StorageService.saveLanguage('en');
      expect(await StorageService.loadLanguage(), equals('en'));

      await StorageService.saveLanguage('ru');
      expect(await StorageService.loadLanguage(), equals('ru'));
    });
  });

  group('2. Sidebar Reactive Counters Tests', () {
    test('StorageService reactive notifiers track hosts, keys, tunnels, and panels in real-time', () async {
      int initialHosts = StorageService.hostsNotifier.value.length;
      int initialKeys = StorageService.keysCountNotifier.value;
      int initialTunnels = StorageService.tunnelsCountNotifier.value;
      int initialPanels = StorageService.panelsCountNotifier.value;

      // 1. Add Host
      final host = SshHost(
        id: 'h_test_count',
        name: 'Test Count Server',
        host: '1.2.3.4',
        port: 22,
        username: 'root',
      );
      await StorageService.addHost(host);
      expect(StorageService.hostsNotifier.value.length, equals(initialHosts + 1));

      // 2. Add and delete Key
      final key = SshKey(
        id: 'k_test_count',
        name: 'Test Count Key',
        type: 'ed25519',
        publicKey: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI...',
        privateKey: 'dummy_priv',
      );
      await StorageService.addKey(key);
      expect(StorageService.keysCountNotifier.value, equals(initialKeys + 1));

      await StorageService.deleteKey(key.id);
      expect(StorageService.keysCountNotifier.value, equals(initialKeys));

      // 3. Add and delete Tunnel
      final tunnel = SshTunnel(
        id: 't_test_count',
        name: 'Test Count Tunnel',
        hostId: 'h_test_count',
        localPort: 3306,
        remoteHost: '127.0.0.1',
        remotePort: 3306,
      );
      await StorageService.addTunnel(tunnel);
      expect(StorageService.tunnelsCountNotifier.value, equals(initialTunnels + 1));

      await StorageService.deleteTunnel(tunnel.id);
      expect(StorageService.tunnelsCountNotifier.value, equals(initialTunnels));

      // 4. Save and delete PanelConfig for existing host
      final panel = PanelConfig(
        hostId: 'h_test_count',
        scheme: 'https',
        remotePort: 8888,
        entryPath: '/admin',
      );
      await StorageService.savePanelConfig(panel);
      expect(StorageService.panelsCountNotifier.value, equals(initialPanels + 1));

      await StorageService.deletePanelConfig(panel.hostId);
      expect(StorageService.panelsCountNotifier.value, equals(initialPanels));

      // 5. Delete Host and verify hosts notifier decrements
      await StorageService.deleteHost(host.id);
      expect(StorageService.hostsNotifier.value.length, equals(initialHosts));
    });
  });

  group('3. SettingsView Password Strength Evaluation Tests', () {
    test('calculatePasswordStrength scores according to length and character diversity', () {
      // < 8 characters -> 0
      expect(SettingsView.calculatePasswordStrength('abc'), 0);
      expect(SettingsView.calculatePasswordStrength('1234567'), 0);

      // >= 8 chars letters + digits -> >= 2
      expect(SettingsView.calculatePasswordStrength('password1'), 2);

      // letters + digits + mixed case or special -> 3
      expect(SettingsView.calculatePasswordStrength('Password123'), 3);
      expect(SettingsView.calculatePasswordStrength('password123!'), 3);

      // >= 12 chars + mixed case + digits + special -> 4 (Strongest)
      expect(SettingsView.calculatePasswordStrength('SuperSecret2026!'), 4);
    });
  });
}
