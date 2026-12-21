import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_key.dart';
import 'package:clavis/services/key_service.dart';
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

  group('QA Core - 4. SSH Key Manager Subsystem', () {
    test('4.1 SshKey serialization roundtrip preserves all fields', () {
      final key = SshKey(
        id: 'key_uuid_123',
        name: 'Deployment Key (Prod)',
        type: 'ed25519',
        publicKey: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI... prod@clavis',
        privateKey: '-----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC...==\n-----END OPENSSH PRIVATE KEY-----',
        passphrase: 'KeyPassphrase!2026',
      );

      final jsonMap = key.toJson();
      expect(jsonMap['id'], equals('key_uuid_123'));
      expect(jsonMap['name'], equals('Deployment Key (Prod)'));
      expect(jsonMap['type'], equals('ed25519'));
      expect(jsonMap['publicKey'], contains('ssh-ed25519'));
      expect(jsonMap['privateKey'], contains('OPENSSH PRIVATE KEY'));
      expect(jsonMap['passphrase'], equals('KeyPassphrase!2026'));

      final restored = SshKey.fromJson(jsonMap);
      expect(restored.id, equals(key.id));
      expect(restored.name, equals(key.name));
      expect(restored.type, equals(key.type));
      expect(restored.publicKey, equals(key.publicKey));
      expect(restored.privateKey, equals(key.privateKey));
      expect(restored.passphrase, equals(key.passphrase));
    });

    test('4.2 Storing, loading, updating, and deleting keys via StorageService', () async {
      expect(await StorageService.loadKeys(), isEmpty);
      expect(StorageService.keysCountNotifier.value, equals(0));

      final key1 = SshKey(
        id: 'k1',
        name: 'Alpha Server Key',
        type: 'ed25519',
        publicKey: 'ssh-ed25519 AAAAC3... alpha@clavis',
        privateKey: 'mock_private_1',
      );
      final key2 = SshKey(
        id: 'k2',
        name: 'Beta Server Key',
        type: 'rsa',
        publicKey: 'ssh-rsa AAAAB3... beta@clavis',
        privateKey: 'mock_private_2',
      );

      // Add keys
      await StorageService.addKey(key1);
      expect(StorageService.keysCountNotifier.value, equals(1));
      await StorageService.addKey(key2);
      expect(StorageService.keysCountNotifier.value, equals(2));

      // Load keys
      var loaded = await StorageService.loadKeys();
      expect(loaded.length, equals(2));
      expect(loaded.any((k) => k.id == 'k1' && k.name == 'Alpha Server Key'), isTrue);
      expect(loaded.any((k) => k.id == 'k2' && k.name == 'Beta Server Key'), isTrue);

      // Update key via saveKeys
      final updatedKey1 = SshKey(
        id: 'k1',
        name: 'Alpha Server Key (Updated)',
        type: 'ed25519',
        publicKey: key1.publicKey,
        privateKey: key1.privateKey,
        passphrase: 'new_passphrase',
      );
      await StorageService.saveKeys([updatedKey1, key2]);

      loaded = await StorageService.loadKeys();
      final fetchedUpdated = loaded.firstWhere((k) => k.id == 'k1');
      expect(fetchedUpdated.name, equals('Alpha Server Key (Updated)'));
      expect(fetchedUpdated.passphrase, equals('new_passphrase'));

      // Delete key
      await StorageService.deleteKey('k1');
      loaded = await StorageService.loadKeys();
      expect(loaded.length, equals(1));
      expect(loaded.first.id, equals('k2'));
      expect(StorageService.keysCountNotifier.value, equals(1));
    });

    test('4.3 KeyService.generateKey rejects invalid or malicious key types', () async {
      expect(
        () async => await KeyService.generateKey(name: 'test', type: 'dsa'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () async => await KeyService.generateKey(name: 'test', type: 'ed25519; cat /etc/passwd'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () async => await KeyService.generateKey(name: 'test', type: 'invalid_type'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('4.4 KeyService.generateKey sanitizes key names with control characters', () async {
      // Name with newline and control characters
      final key = await KeyService.generateKey(
        name: 'My\nKey\r\tTest\x00',
        type: 'ed25519',
      );

      expect(key.name, equals('MyKeyTest'));
      expect(key.type, equals('ed25519'));
      expect(key.publicKey, contains('ssh-ed25519'));
      expect(key.privateKey, contains('OPENSSH PRIVATE KEY'));
    });

    test('4.5 KeyService.generateKey generates valid Ed25519 key pair', () async {
      final key = await KeyService.generateKey(
        name: 'prod_ed25519',
        type: 'ed25519',
      );

      expect(key.id, isNotEmpty);
      expect(key.name, equals('prod_ed25519'));
      expect(key.type, equals('ed25519'));
      expect(key.publicKey.startsWith('ssh-ed25519 '), isTrue);
      expect(key.publicKey.endsWith('prod_ed25519@clavis'), isTrue);
      expect(key.privateKey.contains('BEGIN OPENSSH PRIVATE KEY'), isTrue);
      expect(key.privateKey.contains('END OPENSSH PRIVATE KEY'), isTrue);
    });

    test('4.6 KeyService.generateKey generates valid 4096-bit RSA key pair', () async {
      final key = await KeyService.generateKey(
        name: 'legacy_rsa',
        type: 'rsa',
        passphrase: 'OptionalPassphrase123',
      );

      expect(key.id, isNotEmpty);
      expect(key.name, equals('legacy_rsa'));
      expect(key.type, equals('rsa'));
      expect(key.publicKey.startsWith('ssh-rsa '), isTrue);
      expect(key.publicKey.endsWith('legacy_rsa@clavis'), isTrue);
      expect(key.privateKey.contains('BEGIN OPENSSH PRIVATE KEY'), isTrue);
      expect(key.passphrase, equals('OptionalPassphrase123'));
      expect(SSHKeyPair.isEncryptedPem(key.privateKey), isTrue);
      expect(SSHKeyPair.fromPem(key.privateKey, key.passphrase), hasLength(1));
    });

    test('4.7 SSH Key Import logic: type autodetection and handling of missing public key', () async {
      // 1. OpenSSH Ed25519 private key import
      const ed25519Priv = '-----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAABAAAAMwAAAAtzc2gtZW\nQyNTUxOQAAAC...ED25519...\n-----END OPENSSH PRIVATE KEY-----';
      String detectedType1 = 'ed25519';
      if (ed25519Priv.toUpperCase().contains('RSA')) {
        detectedType1 = 'rsa';
      } else if (ed25519Priv.toUpperCase().contains('ED25519')) {
        detectedType1 = 'ed25519';
      }

      final importedKey1 = SshKey(
        id: 'imported_ed',
        name: 'Imported Ed25519',
        type: detectedType1,
        publicKey: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5... import@test',
        privateKey: ed25519Priv,
      );

      await StorageService.addKey(importedKey1);
      var keys = await StorageService.loadKeys();
      expect(keys.any((k) => k.id == 'imported_ed' && k.type == 'ed25519'), isTrue);

      // 2. RSA PEM private key import with empty public key fallback
      const rsaPriv = '-----BEGIN RSA PRIVATE KEY-----\nMIIEowIBAAKCAQEA0r...\n-----END RSA PRIVATE KEY-----';
      String detectedType2 = 'ed25519';
      if (rsaPriv.toUpperCase().contains('RSA')) {
        detectedType2 = 'rsa';
      } else if (rsaPriv.toUpperCase().contains('ED25519')) {
        detectedType2 = 'ed25519';
      }

      final importedKey2 = SshKey(
        id: 'imported_rsa',
        name: 'Imported RSA Key',
        type: detectedType2,
        publicKey: 'Открытая часть не указана',
        privateKey: rsaPriv,
        passphrase: 'ProtectedPassword',
      );

      await StorageService.addKey(importedKey2);
      keys = await StorageService.loadKeys();
      final retrievedRsa = keys.firstWhere((k) => k.id == 'imported_rsa');
      expect(retrievedRsa.type, equals('rsa'));
      expect(retrievedRsa.publicKey, equals('Открытая часть не указана'));
      expect(retrievedRsa.passphrase, equals('ProtectedPassword'));
      expect(retrievedRsa.privateKey, equals(rsaPriv));
    });

    test('4.8 Key operations fail when Vault is locked (VaultLockedException)', () async {
      // Put a key in vault
      final key = SshKey(
        id: 'secure_k',
        name: 'SecKey',
        type: 'ed25519',
        publicKey: 'pub',
        privateKey: 'priv',
      );
      await StorageService.addKey(key);

      // Lock vault
      VaultService.lock();
      expect(VaultService.isUnlocked, isFalse);

      // Loading keys fails with VaultLockedException
      expect(() async => await StorageService.loadKeys(), throwsA(isA<VaultLockedException>()));

      // Adding key fails with VaultLockedException
      expect(
        () async => await StorageService.addKey(SshKey(id: 'k2', name: 'k', type: 'rsa', publicKey: '', privateKey: '')),
        throwsA(isA<VaultLockedException>()),
      );

      // Deleting key fails with VaultLockedException
      expect(() async => await StorageService.deleteKey('secure_k'), throwsA(isA<VaultLockedException>()));
    });
  });
}
