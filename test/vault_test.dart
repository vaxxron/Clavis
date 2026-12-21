import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/services/auth_service.dart';
import 'package:clavis/services/storage_service.dart';
import 'package:clavis/services/vault_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    VaultService.lock();
  });

  tearDown(() {
    VaultService.lock();
  });

  group('Vault & Real Encryption Tests (Argon2id + AES-256-GCM)', () {
    test('1. Roundtrip encryption: encrypts with AES-256-GCM and decrypts accurately', () async {
      final dek = VaultService.generateRandomBytes(32);
      const testKey = 'clavis_ssh_hosts';
      const plaintext = '[{"id":"h1","name":"Production","host":"10.0.0.1","port":22}]';

      final encrypted = await VaultService.encryptString(
        plaintext,
        storageKey: testKey,
        dek: dek,
      );

      expect(encrypted.startsWith('v1:'), isTrue);

      final decrypted = await VaultService.decryptString(
        encrypted,
        storageKey: testKey,
        dek: dek,
      );

      expect(decrypted, equals(plaintext));
    });

    test('2. Wrong password fails to unwrap DEK (MAC authentication failure)', () async {
      final dek = VaultService.generateRandomBytes(32);
      const correctPass = 'CorrectMasterPassword123!';
      const wrongPass = 'IncorrectMasterPassword999!';

      final wrappedJson = await VaultService.wrapDek(
        dek: dek,
        password: correctPass,
      );

      // Successfully unwraps with correct password
      final unwrapped = await VaultService.unwrapDek(
        wrappedJson: wrappedJson,
        password: correctPass,
      );
      expect(unwrapped, equals(dek));

      // Throws VaultCorruptedDataException on incorrect password
      expect(
        () async => await VaultService.unwrapDek(
          wrappedJson: wrappedJson,
          password: wrongPass,
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('3. Ciphertext byte tampering is detected and rejected', () async {
      final dek = VaultService.generateRandomBytes(32);
      const testKey = 'clavis_ssh_keys';
      const plaintext = 'SecretPrivateKeyPayload_1234567890';

      final encrypted = await VaultService.encryptString(
        plaintext,
        storageKey: testKey,
        dek: dek,
      );

      // Tamper with base64 ciphertext
      final b64 = encrypted.substring(3);
      final rawBytes = base64.decode(b64);
      // Flip a bit in the middle of ciphertext
      rawBytes[rawBytes.length ~/ 2] ^= 0xFF;
      final tamperedEncrypted = 'v1:${base64.encode(rawBytes)}';

      expect(
        () async => await VaultService.decryptString(
          tamperedEncrypted,
          storageKey: testKey,
          dek: dek,
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('4. Cross-key AAD tampering is detected (cannot swap payloads between keys)', () async {
      final dek = VaultService.generateRandomBytes(32);
      const plaintext = 'payload_content';

      // Encrypted under key A
      final encryptedA = await VaultService.encryptString(
        plaintext,
        storageKey: 'clavis_ssh_hosts',
        dek: dek,
      );

      // Attempt to decrypt under key B (different AAD)
      expect(
        () async => await VaultService.decryptString(
          encryptedA,
          storageKey: 'clavis_ssh_tunnels',
          dek: dek,
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('5. Password change preserves data access without re-encrypting entire vault', () async {
      await AuthServiceImpl.instance.createProfile(
        mode: ProfileMode.withPassword,
        password: 'InitialPassword123!',
      );

      // Save a host into the vault
      final host = SshHost(
        id: 'h_test',
        name: 'My Vault Host',
        host: '192.0.2.1',
        port: 22,
        username: 'root',
      );
      await StorageService.addHost(host);

      // Change password
      final changed = await AuthServiceImpl.instance.changePassword(
        'InitialPassword123!',
        'NewStrongPassword456!',
      );
      expect(changed, isTrue);

      // Lock vault
      VaultService.lock();
      expect(VaultService.isUnlocked, isFalse);

      // Old password must fail
      final oldUnlock = await AuthServiceImpl.instance.unlock('InitialPassword123!');
      expect(oldUnlock, isFalse);

      // New password unlocks and reads data intact
      final newUnlock = await AuthServiceImpl.instance.unlock('NewStrongPassword456!');
      expect(newUnlock, isTrue);
      expect(VaultService.isUnlocked, isTrue);

      final loadedHosts = await StorageService.loadHosts();
      expect(loadedHosts.length, equals(1));
      expect(loadedHosts.first.name, equals('My Vault Host'));
      expect(loadedHosts.first.host, equals('192.0.2.1'));
    });

    test('6. Migration of legacy plaintext data encrypts keys in place', () async {
      // Simulate raw legacy storage before encryption existed
      const legacyHostsJson = '[{"id":"legacy_1","name":"Old Server","host":"legacy.com","port":22,"username":"admin"}]';
      await StorageService.rawStorage.write(
        key: 'clavis_ssh_hosts',
        value: legacyHostsJson,
      );

      // Initialize noPassword profile
      await AuthServiceImpl.instance.createProfile(mode: ProfileMode.noPassword);

      // Raw storage key is now migrated to v1: format
      final rawAfterMigration = await StorageService.rawStorage.read(key: 'clavis_ssh_hosts');
      expect(rawAfterMigration, isNotNull);
      expect(rawAfterMigration!.startsWith('v1:'), isTrue);

      // High-level StorageService reads decrypted data cleanly
      final hosts = await StorageService.loadHosts();
      expect(hosts.length, equals(1));
      expect(hosts.first.name, equals('Old Server'));
      expect(hosts.first.host, equals('legacy.com'));
    });

    test('7. noPassword mode stores DEK in OS-protected storage and allows transition to withPassword', () async {
      await AuthServiceImpl.instance.createProfile(mode: ProfileMode.noPassword);

      expect(await AuthServiceImpl.instance.hasMasterPassword(), isFalse);
      expect(await AuthServiceImpl.instance.getProfileMode(), equals(ProfileMode.noPassword));
      expect(VaultService.isUnlocked, isTrue);

      // DEK is stored under clavis_dek
      final rawDek = await StorageService.rawStorage.read(key: VaultService.dekStorageKey);
      expect(rawDek, isNotNull);

      // Data written in noPassword mode is still AES-GCM encrypted
      final testHost = SshHost(
        id: 'nopass_h',
        name: 'NoPass Server',
        host: '1.2.3.4',
        port: 22,
        username: 'user',
      );
      await StorageService.addHost(testHost);
      final rawHosts = await StorageService.rawStorage.read(key: 'clavis_ssh_hosts');
      expect(rawHosts!.startsWith('v1:'), isTrue);

      // Transition to withPassword
      await AuthServiceImpl.instance.setPassword('UpgradedMasterPass1!');
      expect(await AuthServiceImpl.instance.hasMasterPassword(), isTrue);
      expect(await AuthServiceImpl.instance.getProfileMode(), equals(ProfileMode.withPassword));

      // clavis_dek must be deleted, clavis_wrapped_dek must exist
      expect(await StorageService.rawStorage.read(key: VaultService.dekStorageKey), isNull);
      expect(await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey), isNotNull);

      // Transition back to noPassword
      final removed = await AuthServiceImpl.instance.removePassword('UpgradedMasterPass1!');
      expect(removed, isTrue);
      expect(await AuthServiceImpl.instance.hasMasterPassword(), isFalse);
      expect(await StorageService.rawStorage.read(key: VaultService.dekStorageKey), isNotNull);
      expect(await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey), isNull);

      // Data still loads cleanly
      final loaded = await StorageService.loadHosts();
      expect(loaded.length, equals(1));
      expect(loaded.first.name, equals('NoPass Server'));
    });
  });
}
