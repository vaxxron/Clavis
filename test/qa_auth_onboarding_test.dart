import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/services/auth_service.dart';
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

  group('QA Core - 1. Onboarding & Authentication Subsystem', () {
    test('1.1 Fresh install initial state has no profile and no master password', () async {
      final auth = AuthServiceImpl.instance;
      expect(await auth.hasProfile(), isFalse);
      expect(await auth.hasMasterPassword(), isFalse);
      expect(await auth.hasLegacyPasswordHash(), isFalse);
      expect(VaultService.isUnlocked, isFalse);
      expect(VaultService.activeDek, isNull);
    });

    test('1.2 Onboarding with empty password in withPassword mode throws ArgumentError', () async {
      final auth = AuthServiceImpl.instance;
      expect(
        () async => await auth.createProfile(mode: ProfileMode.withPassword, password: ''),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () async => await auth.createProfile(mode: ProfileMode.withPassword, password: null),
        throwsA(isA<ArgumentError>()),
      );
      expect(await auth.hasProfile(), isFalse);
    });

    test('1.3 Onboarding with valid password sets up Argon2id-wrapped DEK vault', () async {
      final auth = AuthServiceImpl.instance;
      const masterPassword = 'SuperSecretMasterPassword2026!';

      await auth.createProfile(
        mode: ProfileMode.withPassword,
        password: masterPassword,
      );

      expect(await auth.hasProfile(), isTrue);
      expect(await auth.getProfileMode(), equals(ProfileMode.withPassword));
      expect(await auth.hasMasterPassword(), isTrue);
      expect(await auth.hasLegacyPasswordHash(), isFalse);
      expect(VaultService.isUnlocked, isTrue);
      expect(VaultService.activeDek, isNotNull);
      expect(VaultService.activeDek!.length, equals(32));

      // Verify secure storage state
      final wrappedJson = await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
      expect(wrappedJson, isNotNull);
      final Map<String, dynamic> wrappedMap = json.decode(wrappedJson!);
      expect(wrappedMap['version'], equals(2));
      expect(wrappedMap['salt'], isNotNull);
      expect(wrappedMap['wrappedDek'], isNotNull);
      expect((wrappedMap['wrappedDek'] as String).startsWith('v1:'), isTrue);

      // Verify unencrypted DEK is deleted
      final rawDek = await StorageService.rawStorage.read(key: VaultService.dekStorageKey);
      expect(rawDek, isNull);

      // Verify legacy password hash is null
      final legacyHash = await StorageService.loadMasterPasswordHash();
      expect(legacyHash, isNull);
    });

    test('1.4 Onboarding in noPassword mode stores DEK in OS-protected storage', () async {
      final auth = AuthServiceImpl.instance;

      await auth.createProfile(mode: ProfileMode.noPassword);

      expect(await auth.hasProfile(), isTrue);
      expect(await auth.getProfileMode(), equals(ProfileMode.noPassword));
      expect(await auth.hasMasterPassword(), isFalse);
      expect(VaultService.isUnlocked, isTrue);
      expect(VaultService.activeDek, isNotNull);
      expect(VaultService.activeDek!.length, equals(32));

      // In noPassword mode, raw DEK is stored under clavis_dek
      final rawDekB64 = await StorageService.rawStorage.read(key: VaultService.dekStorageKey);
      expect(rawDekB64, isNotNull);
      final rawDek = base64.decode(rawDekB64!);
      expect(rawDek.length, equals(32));
      expect(rawDek, equals(VaultService.activeDek));

      // clavis_wrapped_dek must not exist
      final wrappedJson = await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
      expect(wrappedJson, isNull);
    });

    test('1.5 Login/Unlock with correct password unlocks vault and restores DEK', () async {
      final auth = AuthServiceImpl.instance;
      const masterPassword = 'TestPassword123!';

      await auth.createProfile(
        mode: ProfileMode.withPassword,
        password: masterPassword,
      );
      final originalDek = List<int>.from(VaultService.activeDek!);

      // Lock vault
      VaultService.lock();
      expect(VaultService.isUnlocked, isFalse);
      expect(VaultService.activeDek, isNull);

      // Unlock with correct password
      final unlockSuccess = await auth.unlock(masterPassword);
      expect(unlockSuccess, isTrue);
      expect(VaultService.isUnlocked, isTrue);
      expect(VaultService.activeDek, equals(originalDek));
    });

    test('1.6 Login/Unlock with incorrect password fails and leaves vault locked', () async {
      final auth = AuthServiceImpl.instance;
      const masterPassword = 'TestPassword123!';
      const wrongPassword = 'WrongPassword456!';

      await auth.createProfile(
        mode: ProfileMode.withPassword,
        password: masterPassword,
      );

      // Lock vault
      VaultService.lock();
      expect(VaultService.isUnlocked, isFalse);

      // Unlock with wrong password
      final unlockSuccess = await auth.unlock(wrongPassword);
      expect(unlockSuccess, isFalse);
      expect(VaultService.isUnlocked, isFalse);
      expect(VaultService.activeDek, isNull);
    });

    test('1.7 initNoPassword restores DEK from secure storage across sessions', () async {
      final auth = AuthServiceImpl.instance;

      await auth.createProfile(mode: ProfileMode.noPassword);
      final originalDek = List<int>.from(VaultService.activeDek!);

      // Lock vault (simulating app suspend/close)
      VaultService.lock();
      expect(VaultService.isUnlocked, isFalse);

      // Restore session
      final initSuccess = await auth.initNoPassword();
      expect(initSuccess, isTrue);
      expect(VaultService.isUnlocked, isTrue);
      expect(VaultService.activeDek, equals(originalDek));
    });

    test('1.8 initNoPassword fails if profile is in withPassword mode', () async {
      final auth = AuthServiceImpl.instance;

      await auth.createProfile(
        mode: ProfileMode.withPassword,
        password: 'Pass123!',
      );

      VaultService.lock();

      final initSuccess = await auth.initNoPassword();
      expect(initSuccess, isFalse);
      expect(VaultService.isUnlocked, isFalse);
    });

    test('1.9 changePassword re-wraps DEK and keeps existing encrypted data accessible', () async {
      final auth = AuthServiceImpl.instance;
      const oldPass = 'OldStrongPass123!';
      const newPass = 'NewStrongPass456!';

      await auth.createProfile(
        mode: ProfileMode.withPassword,
        password: oldPass,
      );

      // Save encrypted host into vault
      final host = SshHost(
        id: 'host_qa_1',
        name: 'QA Database Server',
        host: '192.168.10.50',
        port: 22,
        username: 'postgres',
      );
      await StorageService.addHost(host);

      // Change password with wrong old password fails
      final failChange = await auth.changePassword('WrongOldPass!', newPass);
      expect(failChange, isFalse);

      // Change password with correct old password succeeds
      final successChange = await auth.changePassword(oldPass, newPass);
      expect(successChange, isTrue);

      // Lock vault
      VaultService.lock();

      // Old password must fail
      expect(await auth.unlock(oldPass), isFalse);

      // New password unlocks successfully
      expect(await auth.unlock(newPass), isTrue);
      expect(VaultService.isUnlocked, isTrue);

      // Verify data remains fully decryptable
      final hosts = await StorageService.loadHosts();
      expect(hosts.length, equals(1));
      expect(hosts.first.name, equals('QA Database Server'));
      expect(hosts.first.host, equals('192.168.10.50'));
    });

    test('1.10 Transition noPassword -> withPassword (setPassword) preserves existing data', () async {
      final auth = AuthServiceImpl.instance;

      await auth.createProfile(mode: ProfileMode.noPassword);

      final host = SshHost(
        id: 'host_nopass',
        name: 'NoPass Machine',
        host: '10.0.0.99',
        port: 22,
        username: 'admin',
      );
      await StorageService.addHost(host);

      // Set password
      const newPass = 'UpgradedMasterPass789!';
      await auth.setPassword(newPass);

      expect(await auth.hasMasterPassword(), isTrue);
      expect(await auth.getProfileMode(), equals(ProfileMode.withPassword));
      expect(await StorageService.rawStorage.read(key: VaultService.dekStorageKey), isNull);
      expect(await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey), isNotNull);

      // Lock and re-unlock with new password
      VaultService.lock();
      expect(await auth.unlock(newPass), isTrue);

      final hosts = await StorageService.loadHosts();
      expect(hosts.length, equals(1));
      expect(hosts.first.name, equals('NoPass Machine'));
    });

    test('1.11 Transition withPassword -> noPassword (removePassword) requires valid password', () async {
      final auth = AuthServiceImpl.instance;
      const pass = 'RemovePass123!';

      await auth.createProfile(
        mode: ProfileMode.withPassword,
        password: pass,
      );

      // Wrong password fails to remove
      final failRemove = await auth.removePassword('WrongPass!');
      expect(failRemove, isFalse);
      expect(await auth.getProfileMode(), equals(ProfileMode.withPassword));

      // Correct password succeeds
      final successRemove = await auth.removePassword(pass);
      expect(successRemove, isTrue);
      expect(await auth.getProfileMode(), equals(ProfileMode.noPassword));
      expect(await auth.hasMasterPassword(), isFalse);
      expect(await StorageService.rawStorage.read(key: VaultService.dekStorageKey), isNotNull);
      expect(await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey), isNull);

      // Test session restoration without password
      VaultService.lock();
      expect(await auth.initNoPassword(), isTrue);
      expect(VaultService.isUnlocked, isTrue);
    });

    test('1.12 Brute-force protection: failed attempts counter & cooldown calculation', () async {
      expect(await StorageService.loadLockFailedAttempts(), equals(0));
      expect(await StorageService.loadLockCooldownUntil(), isNull);

      // Increment 1 to 4 attempts: no cooldown
      for (int i = 1; i <= 4; i++) {
        await StorageService.saveLockState(i, null);
        expect(await StorageService.loadLockFailedAttempts(), equals(i));
        expect(await StorageService.loadLockCooldownUntil(), isNull);
      }

      // 5th attempt: cooldown 2 seconds
      final now = DateTime.now();
      final cooldownUntil5 = now.add(const Duration(seconds: 2));
      await StorageService.saveLockState(5, cooldownUntil5);

      expect(await StorageService.loadLockFailedAttempts(), equals(5));
      final loadedCooldown5 = await StorageService.loadLockCooldownUntil();
      expect(loadedCooldown5, isNotNull);
      expect(loadedCooldown5!.difference(now).inSeconds, inInclusiveRange(1, 2));

      // Successful unlock clears all lockout records
      await StorageService.clearLockState();

      expect(await StorageService.loadLockFailedAttempts(), equals(0));
      expect(await StorageService.loadLockCooldownUntil(), isNull);
    });
  });
}
