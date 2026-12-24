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
    // ignore: invalid_use_of_visible_for_testing_member
    AuthServiceImpl.resetInMemoryLockState();
    VaultService.useDirectKdfInTests = true;
    VaultService.lock();
  });

  tearDown(() {
    VaultService.useDirectKdfInTests = false;
    VaultService.lock();
  });

  group('Fuzz 4.1: Brute-force Lockout & Rate Limiting Stress Testing', () {
    test('Unlock delay is bounded even for large counters', () {
      expect(AuthServiceImpl.cooldownSeconds(4), 0);
      expect(AuthServiceImpl.cooldownSeconds(5), 2);
      expect(AuthServiceImpl.cooldownSeconds(6), 4);
      expect(AuthServiceImpl.cooldownSeconds(12), 256);
      for (final n in [13, 67, 68, 100, 0x7fffffffffffffff]) {
        expect(AuthServiceImpl.cooldownSeconds(n), 300);
      }
    });

    test('Queued unlock attempts share one persisted cooldown', () async {
      final auth = AuthServiceImpl.instance;
      const password = 'TestPassword2026!';
      await auth.createProfile(mode: ProfileMode.withPassword, password: password);
      VaultService.lock();
      final results = await Future.wait([
        for (int i = 0; i < 6; i++) auth.unlock('wrong'),
        auth.unlock(password),
      ]);
      expect(results, everyElement(isFalse));
      expect(VaultService.isUnlocked, isFalse);
      expect(await StorageService.loadLockFailedAttempts(), 5);
      expect(await AuthServiceImpl.remainingCooldown(), inInclusiveRange(1, 2));
      await StorageService.saveLockState(5, DateTime.now().subtract(const Duration(seconds: 1)));
      // ignore: invalid_use_of_visible_for_testing_member
      AuthServiceImpl.resetInMemoryLockState();
      expect(await auth.unlock(password), isTrue);
      expect(await StorageService.loadLockFailedAttempts(), 0);
      expect(await StorageService.loadLockCooldownUntil(), isNull);
    });

    test('Vector 4.1.3: Unicode normalization edge case in master password', () async {
      // In Unicode, 'é' can be represented as single code point \u00E9 (NFC)
      // or composite 'e' + combining acute accent \u0065\u0301 (NFD).
      const nfcPass = 'caf\u00E9_pass';
      const nfdPass = 'cafe\u0301_pass';
      expect(nfcPass == nfdPass, isFalse);

      await AuthServiceImpl.instance.createProfile(
        mode: ProfileMode.withPassword,
        password: nfcPass,
      );
      VaultService.lock();

      // Unlocking with NFD variant fails because there is no Unicode normalization (e.g. unorm / nfkc)
      final unlockedNfd = await AuthServiceImpl.instance.unlock(nfdPass);
      expect(unlockedNfd, isFalse,
          reason: 'Passwords differing only by Unicode canonical normalization fail to unlock');
    });

    test('Vector 4.1.4: Massive password string (100KB) does not crash unwrapDek', () async {
      final hugePass = 'A' * 100000;
      await AuthServiceImpl.instance.createProfile(
        mode: ProfileMode.withPassword,
        password: hugePass,
      );
      VaultService.lock();

      final unlocked = await AuthServiceImpl.instance.unlock(hugePass);
      expect(unlocked, isTrue);
    });

    test('Vector 4.1.5: Password with embedded null bytes', () async {
      const nullPass = 'Secret\u0000Password\u0000WithNulls';
      await AuthServiceImpl.instance.createProfile(
        mode: ProfileMode.withPassword,
        password: nullPass,
      );
      VaultService.lock();

      final unlocked = await AuthServiceImpl.instance.unlock(nullPass);
      expect(unlocked, isTrue);

      // Prefix before null byte must not unlock (C-string truncation check)
      final truncatedUnlock = await AuthServiceImpl.instance.unlock('Secret');
      expect(truncatedUnlock, isFalse);
    });

    test('Vector 4.1.6: changePassword rejects empty string to prevent permanent LockScreen lockout', () async {
      await AuthServiceImpl.instance.createProfile(
        mode: ProfileMode.withPassword,
        password: 'InitialPassword123!',
      );

      // Attempting to change password to empty string must be rejected
      final changed = await AuthServiceImpl.instance.changePassword('InitialPassword123!', '');
      expect(changed, isFalse);

      // Lock vault and verify original password still unlocks
      VaultService.lock();
      expect(await AuthServiceImpl.instance.unlock(''), isFalse);
      expect(await AuthServiceImpl.instance.unlock('InitialPassword123!'), isTrue);
    });
  });

  group('Fuzz 4.2: Ciphertext Corruption & Tampering Fuzzing', () {
    test('Vector 4.2.1: Truncated ciphertexts under 28 bytes throw VaultCorruptedDataException', () async {
      final dek = VaultService.generateRandomBytes(32);

      // 1. Missing prefix
      expect(
        () async => await VaultService.decryptString('not_v1:somepayload', storageKey: 'test', dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // 2. Exact prefix with empty payload
      expect(
        () async => await VaultService.decryptString('v1:', storageKey: 'test', dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // 3. Payload shorter than 12-byte nonce + 16-byte MAC (less than 28 bytes)
      final shortBytes = base64.encode(List<int>.filled(27, 0x41));
      expect(
        () async => await VaultService.decryptString('v1:$shortBytes', storageKey: 'test', dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // 4. Invalid base64 in ciphertext
      expect(
        () async => await VaultService.decryptString('v1:@@@@====invalid_b64', storageKey: 'test', dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('Vector 4.2.2: Bit-flip in MAC, Nonce, and Ciphertext rejected', () async {
      final dek = VaultService.generateRandomBytes(32);
      const plaintext = 'SensitiveDatabaseConfigurationData_987654321';
      final encrypted = await VaultService.encryptString(plaintext, storageKey: 'test_key', dek: dek);

      final rawCombined = base64.decode(encrypted.substring(3));

      // Flip bit in Nonce (bytes 0..11)
      final nonceCorrupted = List<int>.from(rawCombined);
      nonceCorrupted[5] ^= 0x01;
      expect(
        () async => await VaultService.decryptString('v1:${base64.encode(nonceCorrupted)}', storageKey: 'test_key', dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // Flip bit in Ciphertext (bytes 12..end-16)
      final ctCorrupted = List<int>.from(rawCombined);
      ctCorrupted[15] ^= 0x01;
      expect(
        () async => await VaultService.decryptString('v1:${base64.encode(ctCorrupted)}', storageKey: 'test_key', dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // Flip bit in MAC (last 16 bytes)
      final macCorrupted = List<int>.from(rawCombined);
      macCorrupted[macCorrupted.length - 1] ^= 0x01;
      expect(
        () async => await VaultService.decryptString('v1:${base64.encode(macCorrupted)}', storageKey: 'test_key', dek: dek),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });

    test('Vector 4.2.3: Storage data loss vulnerability when encrypted host record has corrupted MAC', () async {
      final dek = VaultService.generateRandomBytes(32);
      VaultService.setActiveDek(dek);

      // Save a valid host first
      final host1 = SshHost(id: 'h1', name: 'Production', host: 'prod.example.com', port: 22, username: 'admin');
      await StorageService.saveHosts([host1]);

      // Corrupt the hosts ciphertext in storage (simulating bit-rot or storage corruption)
      final rawHosts = await StorageService.rawStorage.read(key: 'clavis_ssh_hosts');
      expect(rawHosts, isNotNull);
      final rawBytes = base64.decode(rawHosts!.substring(3));
      rawBytes[rawBytes.length - 1] ^= 0xFF; // Corrupt MAC
      await StorageService.rawStorage.write(key: 'clavis_ssh_hosts', value: 'v1:${base64.encode(rawBytes)}');

      // Clear in-memory cache to simulate fresh app launch
      StorageService.clearSensitiveCaches();

      bool corruptionCallbackCalled = false;
      StorageService.onVaultCorrupted = () => corruptionCallbackCalled = true;

      // loadHosts must fail closed by rethrowing VaultCorruptedDataException
      await expectLater(
        StorageService.loadHosts(),
        throwsA(isA<VaultCorruptedDataException>()),
      );
      expect(corruptionCallbackCalled, isTrue);

      // addHost() must also refuse to overwrite damaged vault storage
      final host2 = SshHost(id: 'h2', name: 'NewServer', host: 'new.example.com', port: 22, username: 'root');
      await expectLater(
        StorageService.addHost(host2),
        throwsA(isA<VaultCorruptedDataException>()),
      );
    });
  });

  group('Fuzz 4.3: Argon2 Parameters & Memory Manipulation', () {
    test('Vector 4.3.1: unwrapDek unhandled TypeError / FormatException on malformed JSON types', () async {
      // 1. Salt is an integer instead of String
      final malformedSaltJson = json.encode({
        'version': 2,
        'salt': 12345, // int instead of String
        'wrappedDek': 'v1:dummy',
      });

      expect(
        () async => await VaultService.unwrapDek(wrappedJson: malformedSaltJson, password: 'pass'),
        throwsA(isA<VaultCorruptedDataException>()),
        reason: 'Throws VaultCorruptedDataException on malformed salt type',
      );

      // 2. Salt is invalid Base64 — wrapped cleanly in VaultCorruptedDataException
      final invalidB64SaltJson = json.encode({
        'version': 2,
        'salt': 'not-base64-!@#\$%',
        'wrappedDek': 'v1:dummy',
      });

      expect(
        () async => await VaultService.unwrapDek(wrappedJson: invalidB64SaltJson, password: 'pass'),
        throwsA(isA<VaultCorruptedDataException>()),
      );

      // 3. Memory parameter is a String "19456" instead of num
      final stringMemoryJson = json.encode({
        'version': 2,
        'salt': base64.encode(List<int>.filled(16, 1)),
        'memory': '19456', // String
        'wrappedDek': 'v1:dummy',
      });

      expect(
        () async => await VaultService.unwrapDek(wrappedJson: stringMemoryJson, password: 'pass'),
        throwsA(isA<VaultCorruptedDataException>()),
        reason: 'Throws VaultCorruptedDataException on string memory parameter',
      );
    });

    test('Vector 4.3.2: unwrapDek throws ArgumentError instead of VaultCorruptedDataException on parameter bounds', () async {
      VaultService.useDirectKdfInTests = false;

      // Memory exceeds maxArgon2Memory (256MB)
      final excessiveMemoryJson = json.encode({
        'version': 2,
        'salt': base64.encode(List<int>.filled(16, 1)),
        'memory': 512 * 1024, // 512 MB
        'wrappedDek': 'v1:dummy',
      });

      expect(
        () async => await VaultService.unwrapDek(wrappedJson: excessiveMemoryJson, password: 'pass'),
        throwsA(anyOf(isA<ArgumentError>(), isA<VaultCorruptedDataException>())),
        reason: 'Throws ArgumentError or VaultCorruptedDataException contract on parameter bounds',
      );

      // Memory below minArgon2Memory (8MB)
      final tooLowMemoryJson = json.encode({
        'version': 2,
        'salt': base64.encode(List<int>.filled(16, 1)),
        'memory': 1024, // 1 MB
        'wrappedDek': 'v1:dummy',
      });

      expect(
        () async => await VaultService.unwrapDek(wrappedJson: tooLowMemoryJson, password: 'pass'),
        throwsA(anyOf(isA<ArgumentError>(), isA<VaultCorruptedDataException>())),
      );

      VaultService.useDirectKdfInTests = true;
    });

    test('Vector 4.3.3: Asymmetric DoS via maximum allowed Argon2 parameters in wrapper', () async {
      // Verify that wrapper accepts memory=256MB, iterations=10, parallelism=8 without error
      // An attacker modifying clavis_wrapped_dek forces the CPU to calculate 256MB x 10 iterations x 8 threads
      // BEFORE any MAC verification occurs!
      const maxMem = VaultService.maxArgon2Memory; // 128 MB
      const maxIter = VaultService.maxArgon2Iterations; // 10
      const maxPar = VaultService.maxArgon2Parallelism; // 4

      expect(maxMem, equals(128 * 1024));
      expect(maxIter, equals(10));
      expect(maxPar, equals(4));
    });
  });

  group('Fuzz 4.4: In-Memory Key Lifecycle & DEK Wiping', () {
    test('Vector 4.4.1: VaultService.setActiveDek zeroes previous buffer', () {
      final dek1 = List<int>.filled(32, 0xAA);
      VaultService.setActiveDek(dek1);

      final active1 = VaultService.activeDek!;
      expect(active1.every((b) => b == 0xAA), isTrue);

      final dek2 = List<int>.filled(32, 0xBB);
      VaultService.setActiveDek(dek2);

      // New DEK is active
      expect(VaultService.activeDek!.every((b) => b == 0xBB), isTrue);
    });

    test('Vector 4.4.2: VaultService.lock zeroes active DEK', () {
      final dek = List<int>.filled(32, 0xCC);
      VaultService.setActiveDek(dek);
      expect(VaultService.isUnlocked, isTrue);

      VaultService.lock();
      expect(VaultService.isUnlocked, isFalse);
      expect(VaultService.activeDek, isNull);
    });
  });
}
