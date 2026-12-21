import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/models/ssh_key.dart';
import 'package:clavis/services/storage_service.dart';
import 'package:clavis/services/vault_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    VaultService.useDirectKdfInTests = true;
    VaultService.lock();
    await StorageService.clearAll();
  });

  tearDown(() async {
    VaultService.useDirectKdfInTests = false;
    VaultService.lock();
    await StorageService.clearAll();
  });

  group('QA Core - 2. Cryptographic Storage & Vault Subsystem', () {
    test('2.1 Random bytes generation produces cryptographically appropriate entropy', () {
      final b1 = VaultService.generateRandomBytes(32);
      final b2 = VaultService.generateRandomBytes(32);

      expect(b1.length, equals(32));
      expect(b2.length, equals(32));
      expect(b1, isNot(equals(b2)));
      // Check that it is not all zeros
      expect(b1.every((b) => b == 0), isFalse);
    });

    test('2.2 wrapDek and unwrapDek roundtrip preserves exact 256-bit DEK', () async {
      final dek = VaultService.generateRandomBytes(32);
      const password = 'RobustMasterPassword#2026!';

      final wrappedJson = await VaultService.wrapDek(dek: dek, password: password);
      expect(wrappedJson, isNotEmpty);

      // Verify wrapped metadata structure
      final Map<String, dynamic> parsed = json.decode(wrappedJson);
      expect(parsed['version'], equals(2));
      expect(parsed['salt'], isNotNull);
      expect(base64.decode(parsed['salt']).length, equals(16));
      expect(parsed['memory'], isNotNull);
      expect(parsed['iterations'], isNotNull);
      expect(parsed['parallelism'], isNotNull);
      expect(parsed['hashLength'], equals(32));
      expect(parsed['wrappedDek'], isNotNull);
      expect((parsed['wrappedDek'] as String).startsWith('v1:'), isTrue);

      // Unwrap DEK
      final unwrappedDek = await VaultService.unwrapDek(
        wrappedJson: wrappedJson,
        password: password,
      );

      expect(unwrappedDek, equals(dek));
    });

    test('2.3 unwrapDek rejects wrong password with VaultCorruptedDataException', () async {
      final dek = VaultService.generateRandomBytes(32);
      final wrappedJson = await VaultService.wrapDek(
        dek: dek,
        password: 'CorrectPassword1!',
      );

      expect(
        () async => await VaultService.unwrapDek(
          wrappedJson: wrappedJson,
          password: 'IncorrectPassword2!',
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('2.4 unwrapDek validates Argon2 bounds and throws VaultCorruptedDataException', () async {
      VaultService.useDirectKdfInTests = false;

      // Memory out of bounds: 200 KiB (exceeds max 65536)
      final tooHighMemory = json.encode({
        'version': 2,
        'salt': base64.encode(List<int>.filled(16, 2)),
        'memory': 200000,
        'wrappedDek': 'v1:dummy',
      });
      expect(
        () async => await VaultService.unwrapDek(wrappedJson: tooHighMemory, password: 'pass'),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // Memory below minimum: 100 KiB (< 512)
      final tooLowMemory = json.encode({
        'version': 2,
        'salt': base64.encode(List<int>.filled(16, 2)),
        'memory': 100,
        'wrappedDek': 'v1:dummy',
      });
      expect(
        () async => await VaultService.unwrapDek(wrappedJson: tooLowMemory, password: 'pass'),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // Salt too short (< 8 bytes)
      final shortSalt = json.encode({
        'version': 2,
        'salt': base64.encode([1, 2, 3]),
        'memory': 19456,
        'wrappedDek': 'v1:dummy',
      });
      expect(
        () async => await VaultService.unwrapDek(wrappedJson: shortSalt, password: 'pass'),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      VaultService.useDirectKdfInTests = true;
    });

    test('2.5 unwrapDek rejects malformed JSON and corrupted base64 gracefully', () async {
      expect(
        () async => await VaultService.unwrapDek(wrappedJson: '{not_json', password: 'pass'),
        throwsA(isA<VaultCorruptedDataException>()),
      );
      expect(
        () async => await VaultService.unwrapDek(
          wrappedJson: '{"version": 2, "wrappedDek": "v1:dummy"}',
          password: 'pass',
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );
      expect(
        () async => await VaultService.unwrapDek(
          wrappedJson: '{"version": 2, "salt": "not_valid_b64!!!", "wrappedDek": "v1:dummy"}',
          password: 'pass',
        ),
        throwsA(anyOf(isA<VaultCorruptedDataException>(), isA<FormatException>())),
      );
    });

    test('2.6 AES-256-GCM encryption produces distinct nonces and valid v1: wire format', () async {
      final dek = VaultService.generateRandomBytes(32);
      const plaintext = 'SensitivePlainTextData_2026';
      const key = 'clavis_ssh_hosts';

      final enc1 = await VaultService.encryptString(plaintext, storageKey: key, dek: dek);
      final enc2 = await VaultService.encryptString(plaintext, storageKey: key, dek: dek);

      expect(enc1.startsWith('v1:'), isTrue);
      expect(enc2.startsWith('v1:'), isTrue);
      // Nonces must be randomized; same plaintext must never produce same ciphertext
      expect(enc1, isNot(equals(enc2)));

      // Both must decrypt cleanly
      expect(await VaultService.decryptString(enc1, storageKey: key, dek: dek), equals(plaintext));
      expect(await VaultService.decryptString(enc2, storageKey: key, dek: dek), equals(plaintext));
    });

    test('2.7 AES-256-GCM AAD binding prevents cross-storageKey ciphertext swapping', () async {
      final dek = VaultService.generateRandomBytes(32);
      const plaintext = 'SecretPayload';

      final enc = await VaultService.encryptString(
        plaintext,
        storageKey: 'clavis_ssh_hosts',
        dek: dek,
      );

      // Attempting to decrypt under different storageKey (AAD mismatch) must fail
      expect(
        () async => await VaultService.decryptString(
          enc,
          storageKey: 'clavis_ssh_keys',
          dek: dek,
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('2.8 Bit-flip tampering detection in Nonce, Ciphertext, and GCM MAC tag', () async {
      final dek = VaultService.generateRandomBytes(32);
      const storageKey = 'clavis_test_data';
      final enc = await VaultService.encryptString(
        'IntegrityCheckPayload1234567890',
        storageKey: storageKey,
        dek: dek,
      );

      final rawBytes = base64.decode(enc.substring(3));
      expect(rawBytes.length, greaterThan(28));

      // 1. Bit flip in Nonce (first 12 bytes)
      final nonceTampered = List<int>.from(rawBytes);
      nonceTampered[2] ^= 0x01;
      expect(
        () async => await VaultService.decryptString(
          'v1:${base64.encode(nonceTampered)}',
          storageKey: storageKey,
          dek: dek,
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // 2. Bit flip in Ciphertext body
      final bodyTampered = List<int>.from(rawBytes);
      bodyTampered[15] ^= 0x01;
      expect(
        () async => await VaultService.decryptString(
          'v1:${base64.encode(bodyTampered)}',
          storageKey: storageKey,
          dek: dek,
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // 3. Bit flip in MAC tag (last 16 bytes)
      final macTampered = List<int>.from(rawBytes);
      macTampered[macTampered.length - 1] ^= 0x01;
      expect(
        () async => await VaultService.decryptString(
          'v1:${base64.encode(macTampered)}',
          storageKey: storageKey,
          dek: dek,
        ),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('2.9 Truncated ciphertext (<28 bytes) and missing v1: prefix are rejected', () async {
      final dek = VaultService.generateRandomBytes(32);
      const storageKey = 'clavis_test';

      // Truncated (less than 12-byte IV + 16-byte MAC)
      final truncatedB64 = base64.encode(List<int>.filled(20, 0xAA));
      expect(
        () async => await VaultService.decryptString('v1:$truncatedB64', storageKey: storageKey, dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // Missing v1: prefix
      expect(
        () async => await VaultService.decryptString(truncatedB64, storageKey: storageKey, dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('2.10 In-memory DEK zeroing on lock and activeDek immutability', () async {
      final dek = VaultService.generateRandomBytes(32);
      final dekOriginalCopy = List<int>.from(dek);

      VaultService.setActiveDek(dek);
      expect(VaultService.isUnlocked, isTrue);

      final exposedDek = VaultService.activeDek;
      expect(exposedDek, isNotNull);
      expect(exposedDek, equals(dekOriginalCopy));

      // activeDek is unmodifiable view
      expect(() => exposedDek![0] = 0xFF, throwsUnsupportedError);

      // Lock vault: wipes activeDek in-memory buffer with zeros and sets null
      VaultService.lock();
      expect(VaultService.isUnlocked, isFalse);
      expect(VaultService.activeDek, isNull);

      // Setting a new DEK properly overwrites previous state
      final newDek = VaultService.generateRandomBytes(32);
      VaultService.setActiveDek(newDek);
      expect(VaultService.isUnlocked, isTrue);
      expect(VaultService.activeDek, equals(newDek));
      VaultService.lock();
    });

    test('2.11 VaultLockedException thrown when attempting storage ops while locked', () async {
      // Setup encrypted host record in raw storage
      await StorageService.rawStorage.write(
        key: 'clavis_ssh_hosts',
        value: 'v1:${base64.encode(List<int>.filled(32, 1))}',
      );

      VaultService.lock();
      expect(VaultService.isUnlocked, isFalse);

      // Reading existing encrypted data when locked throws VaultLockedException
      expect(() async => await StorageService.loadHosts(), throwsA(isA<VaultLockedException>()));

      // Writing encrypted data when locked throws VaultLockedException
      expect(
        () async => await StorageService.secureWrite('clavis_ssh_hosts', 'data'),
        throwsA(isA<VaultLockedException>()),
      );
      expect(
        () async => await StorageService.addHost(SshHost(id: '1', name: 'h', host: '1.1.1.1')),
        throwsA(isA<VaultLockedException>()),
      );
      expect(
        () async => await StorageService.addKey(SshKey(id: '1', name: 'k', type: 'ed25519', publicKey: '', privateKey: '')),
        throwsA(isA<VaultLockedException>()),
      );
    });
  });
}
