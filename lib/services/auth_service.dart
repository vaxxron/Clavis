import 'dart:async';
import 'dart:convert';
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'storage_service.dart';
import 'vault_service.dart';

class _AuthAsyncLock {
  Future<void>? _last;
  Future<T> synchronized<T>(Future<T> Function() computation) async {
    final prev = _last;
    final completer = Completer<void>();
    _last = completer.future;
    if (prev != null) {
      try {
        await prev;
      } catch (_) {}
    }
    try {
      return await computation();
    } finally {
      if (identical(_last, completer.future)) {
        _last = null;
      }
      completer.complete();
    }
  }
}

enum ProfileMode {
  withPassword,
  noPassword,
}

abstract class AuthService {
  /// Checks whether a profile has been initialized (onboarding completed)
  Future<bool> hasProfile();

  /// Returns the current profile mode (withPassword or noPassword)
  Future<ProfileMode> getProfileMode();

  /// Returns true if a master password has been set and is required to unlock
  Future<bool> hasMasterPassword();

  /// Checks whether the profile holds an obsolete legacy password hash that must be migrated
  Future<bool> hasLegacyPasswordHash();

  /// Creates a new profile during onboarding
  Future<void> createProfile({required ProfileMode mode, String? password});

  /// Verifies the master password and unlocks the vault
  Future<bool> unlock(String password);

  /// Initializes the vault in noPassword mode (loads OS-protected DEK)
  Future<bool> initNoPassword();

  /// Sets a master password for a profile previously in noPassword mode
  Future<void> setPassword(String password);

  /// Changes the existing master password
  Future<bool> changePassword(String oldPassword, String newPassword);

  /// Removes the master password, switching profile to noPassword mode
  Future<bool> removePassword(String currentPassword);

  /// Migrates an obsolete legacy profile to the modern Argon2id + AES-GCM vault scheme
  Future<void> migrateLegacyProfile({required ProfileMode mode, String? password});
}

class AuthServiceImpl implements AuthService {
  static final AuthServiceImpl instance = AuthServiceImpl._();
  AuthServiceImpl._();

  static const int minPasswordLength = 8;
  static final _AuthAsyncLock _authLock = _AuthAsyncLock();
  static int _inMemoryFailures = 0;
  static Stopwatch? _inMemoryCooldownWatch;
  static int _inMemoryCooldownMs = 0;

  @visibleForTesting
  static void resetInMemoryLockState() {
    _inMemoryFailures = 0;
    _inMemoryCooldownMs = 0;
    _inMemoryCooldownWatch = null;
  }

  @override
  Future<bool> hasProfile() async {
    return await StorageService.loadHasProfile();
  }

  @override
  Future<ProfileMode> getProfileMode() async {
    return await StorageService.loadProfileMode();
  }

  @override
  Future<bool> hasMasterPassword() async {
    final mode = await getProfileMode();
    if (mode != ProfileMode.withPassword) return false;
    final wrapped = await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
    if (wrapped != null && wrapped.isNotEmpty) return true;
    final legacyHash = await StorageService.loadMasterPasswordHash();
    return legacyHash != null && legacyHash.isNotEmpty;
  }

  @override
  Future<bool> hasLegacyPasswordHash() async {
    final legacyHash = await StorageService.loadMasterPasswordHash();
    final wrapped = await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
    return legacyHash != null && legacyHash.isNotEmpty && (wrapped == null || wrapped.isEmpty);
  }

  @override
  Future<void> createProfile({required ProfileMode mode, String? password}) async {
    if (mode == ProfileMode.withPassword &&
        (password == null || password.length < minPasswordLength)) {
      throw ArgumentError('Пароль должен содержать не менее $minPasswordLength символов');
    }

    await _initializeProfile(mode, password, migrating: false);
  }

  static Future<void> _writeVerifiedKey(String key, String value) async {
    final storage = StorageService.rawStorage;
    await storage.write(key: key, value: value);
    if (await storage.read(key: key) != value) {
      throw StateError('Не удалось сохранить ключ хранилища');
    }
  }

  Future<void> _initializeProfile(ProfileMode mode, String? password,
      {required bool migrating}) async {
    await _authLock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final storage = StorageService.rawStorage;
      final wrapped = await storage.read(key: VaultService.wrappedDekStorageKey);
      final stored = await storage.read(key: VaultService.dekStorageKey);
      // A legacy conversion can stop between saving the OS-protected key
      // and retiring the old profile marker. No rows were converted yet.
      final pendingLegacy = migrating && stored?.isNotEmpty == true &&
          await hasLegacyPasswordHash();
      if (wrapped?.isNotEmpty == true || (stored?.isNotEmpty == true && !pendingLegacy) ||
          (!migrating && await hasProfile()) ||
          await StorageService.hasEncryptedVaultData()) {
        throw StateError('Хранилище уже существует. Повторно откройте приложение.');
      }

      final dek = VaultService.generateRandomBytes(VaultService.dekLengthBytes);
      try {
        if (mode == ProfileMode.withPassword) {
          final wrappedJson = await VaultService.wrapDek(dek: dek, password: password!);
          await _writeVerifiedKey(VaultService.wrappedDekStorageKey, wrappedJson);
          if (pendingLegacy) await storage.delete(key: VaultService.dekStorageKey);
        } else {
          await _writeVerifiedKey(VaultService.dekStorageKey, base64.encode(dek));
        }

        // Commit the profile before converting any records. On interruption
        // unlock/initNoPassword resumes with this same key, skipping finished rows.
        await StorageService.saveProfileMode(mode);
        await StorageService.saveMasterPasswordHash(null);
        await StorageService.saveHasProfile(true);
        await StorageService.runLocked(() => StorageService.migrateAllPlaintextKeys(dek));
        if (VaultService.lockEpoch != startEpoch) throw VaultLockedException();
        VaultService.setActiveDek(dek);
      } finally {
        VaultService.zeroizeBytes(dek);
      }
    });
  }

  static int cooldownSeconds(int failures) {
    if (failures < 5) return 0;
    if (failures >= 13) return 300;
    return 1 << (failures - 4);
  }

  static Future<int> remainingCooldown() async {
    return await _authLock.synchronized(_remainingCooldownUnlocked);
  }

  static Future<int> _remainingCooldownUnlocked() async {
    int memRemaining = 0;
    final watch = _inMemoryCooldownWatch;
    if (watch != null && _inMemoryCooldownMs > 0) {
      final rem = _inMemoryCooldownMs - watch.elapsedMilliseconds;
      if (rem > 0) {
        memRemaining = (rem + 999) ~/ 1000;
      } else {
        _inMemoryCooldownWatch = null;
        _inMemoryCooldownMs = 0;
      }
    }

    int persistedRemaining = 0;
    final until = await StorageService.loadLockCooldownUntil();
    if (until != null) {
      final now = clock.now();
      final ms = until.difference(now).inMilliseconds;
      if (ms > 300000) {
        // Bound the *stored* deadline after a clock change, too.
        await StorageService.saveLockState(
          await StorageService.loadLockFailedAttempts(),
          now.add(const Duration(seconds: 300)),
        );
        persistedRemaining = 300;
      } else {
        persistedRemaining = ms <= 0 ? 0 : (ms + 999) ~/ 1000;
      }
    }
    return persistedRemaining > memRemaining ? persistedRemaining : memRemaining;
  }

  static Future<void> _recordAuthFailureUnlocked() async {
    final storedFailures = await StorageService.loadLockFailedAttempts();
    final base = storedFailures > _inMemoryFailures ? storedFailures : _inMemoryFailures;
    final failures = base.clamp(0, 12) + 1;
    final seconds = cooldownSeconds(failures);
    _inMemoryFailures = failures;
    if (seconds > 0) {
      _inMemoryCooldownMs = seconds * 1000;
      _inMemoryCooldownWatch = clock.stopwatch()..start();
    }
    await StorageService.saveLockState(
      failures,
      seconds == 0 ? null : clock.now().add(Duration(seconds: seconds)),
    );
  }

  static Future<void> _clearAuthFailuresUnlocked() async {
    _inMemoryFailures = 0;
    _inMemoryCooldownMs = 0;
    _inMemoryCooldownWatch = null;
    await StorageService.clearLockState();
  }

  @override
  Future<bool> unlock(String password) async {
    return await _authLock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final mode = await getProfileMode();
      if (mode == ProfileMode.noPassword) {
        return false;
      }

      final wrappedJson = await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
      if (wrappedJson == null || wrappedJson.isEmpty) {
        return false;
      }

      if (await _remainingCooldownUnlocked() > 0) return false;
      List<int>? dek;
      try {
        try {
          dek = await VaultService.unwrapDek(
            wrappedJson: wrappedJson,
            password: password,
          );
        } on VaultCorruptedDataException {
          if (VaultService.lockEpoch != startEpoch) return false;
          await _recordAuthFailureUnlocked();
          return false;
        }
        if (VaultService.lockEpoch != startEpoch) return false;
        // Finish a password transition interrupted after saving the wrapper.
        if (await StorageService.rawStorage.read(key: VaultService.dekStorageKey) != null) {
          await StorageService.rawStorage.delete(key: VaultService.dekStorageKey);
        }
        await StorageService.runLocked(() => StorageService.migrateAllPlaintextKeys(dek!));
        await _clearAuthFailuresUnlocked();
        if (VaultService.lockEpoch != startEpoch) return false;
        VaultService.setActiveDek(dek);
        return true;
      } finally {
        VaultService.zeroizeBytes(dek);
      }
    });
  }

  @override
  Future<bool> initNoPassword() async {
    return await _authLock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final mode = await getProfileMode();
      if (mode != ProfileMode.noPassword) return false;

      final dekB64 = await StorageService.rawStorage.read(key: VaultService.dekStorageKey);
      if (dekB64 == null || dekB64.isEmpty) {
        final hasProfile = await StorageService.loadHasProfile();
        final hasEncryptedData = await StorageService.hasEncryptedVaultData();
        if (hasProfile || hasEncryptedData) return false;
        final dek = VaultService.generateRandomBytes(VaultService.dekLengthBytes);
        try {
          await _writeVerifiedKey(VaultService.dekStorageKey, base64.encode(dek));
          if (VaultService.lockEpoch != startEpoch) return false;
          await StorageService.runLocked(() => StorageService.migrateAllPlaintextKeys(dek));
          if (VaultService.lockEpoch != startEpoch) return false;
          VaultService.setActiveDek(dek);
          return true;
        } finally {
          VaultService.zeroizeBytes(dek);
        }
      }

      List<int>? dek;
      try {
        dek = base64.decode(dekB64);
        if (dek.length != VaultService.dekLengthBytes) return false;
        if (VaultService.lockEpoch != startEpoch) return false;
        await StorageService.runLocked(() => StorageService.migrateAllPlaintextKeys(dek!));
        if (VaultService.lockEpoch != startEpoch) return false;
        VaultService.setActiveDek(dek);
        return true;
      } catch (_) {
        return false;
      } finally {
        VaultService.zeroizeBytes(dek);
      }
    });
  }

  @override
  Future<void> setPassword(String password) async {
    if (password.length < minPasswordLength) {
      throw ArgumentError('Пароль должен содержать не менее $minPasswordLength символов');
    }

    await _authLock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      if (await getProfileMode() != ProfileMode.noPassword) {
        throw StateError('Для смены пароля требуется текущий пароль');
      }
      final dekB64 = await StorageService.rawStorage.read(key: VaultService.dekStorageKey);
      if (dekB64 == null || dekB64.isEmpty) throw VaultLockedException();
      final currentDek = base64.decode(dekB64);
      try {
        if (currentDek.length != VaultService.dekLengthBytes) {
          throw VaultCorruptedDataException();
        }
        final wrappedJson = await VaultService.wrapDek(dek: currentDek, password: password);
        if (VaultService.lockEpoch != startEpoch) throw VaultLockedException();
        await _writeVerifiedKey(VaultService.wrappedDekStorageKey, wrappedJson);
        await StorageService.rawStorage.delete(key: VaultService.dekStorageKey);
        final remainingPlainDek = await StorageService.rawStorage.read(key: VaultService.dekStorageKey);
        if (remainingPlainDek != null && remainingPlainDek.isNotEmpty) {
          throw StateError('Не удалось удалить открытый DEK после установки пароля');
        }
        await StorageService.saveProfileMode(ProfileMode.withPassword);
        if (VaultService.lockEpoch == startEpoch) {
          VaultService.setActiveDek(currentDek);
        }
      } finally {
        VaultService.zeroizeBytes(currentDek);
      }
    });
  }

  @override
  Future<bool> changePassword(String oldPassword, String newPassword) async {
    if (newPassword.length < minPasswordLength) return false;

    return await _authLock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final wrappedJson = await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
      if (wrappedJson == null || wrappedJson.isEmpty) return false;
      if (await _remainingCooldownUnlocked() > 0) return false;

      List<int>? dek;
      try {
        try {
          dek = await VaultService.unwrapDek(
            wrappedJson: wrappedJson,
            password: oldPassword,
          );
        } on VaultCorruptedDataException {
          if (VaultService.lockEpoch == startEpoch) {
            await _recordAuthFailureUnlocked();
          }
          return false;
        }
        await _clearAuthFailuresUnlocked();
        final newWrappedJson = await VaultService.wrapDek(
          dek: dek,
          password: newPassword,
        );
        if (VaultService.lockEpoch != startEpoch) throw VaultLockedException();
        await _writeVerifiedKey(VaultService.wrappedDekStorageKey, newWrappedJson);
        if (VaultService.lockEpoch == startEpoch) {
          VaultService.setActiveDek(dek);
        }
        return true;
      } catch (_) {
        return false;
      } finally {
        VaultService.zeroizeBytes(dek);
      }
    });
  }

  @override
  Future<bool> removePassword(String currentPassword) async {
    return await _authLock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final wrappedJson = await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
      if (wrappedJson == null || wrappedJson.isEmpty) return false;
      if (await _remainingCooldownUnlocked() > 0) return false;

      List<int>? dek;
      try {
        try {
          dek = await VaultService.unwrapDek(
            wrappedJson: wrappedJson,
            password: currentPassword,
          );
        } on VaultCorruptedDataException {
          if (VaultService.lockEpoch == startEpoch) {
            await _recordAuthFailureUnlocked();
          }
          return false;
        }
        await _clearAuthFailuresUnlocked();
        if (VaultService.lockEpoch != startEpoch) throw VaultLockedException();
        try {
          await _writeVerifiedKey(VaultService.dekStorageKey, base64.encode(dek));
          // While the wrapper exists it still takes precedence over this flag.
          await StorageService.saveProfileMode(ProfileMode.noPassword);
          await StorageService.rawStorage.delete(key: VaultService.wrappedDekStorageKey);
          final remainingWrapped =
              await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
          if (remainingWrapped != null && remainingWrapped.isNotEmpty) {
            throw StateError('wrappedDek still exists');
          }
        } catch (_) {
          // Roll back plaintext DEK if wrapped DEK is still present
          final stillWrapped =
              await StorageService.rawStorage.read(key: VaultService.wrappedDekStorageKey);
          if (stillWrapped != null && stillWrapped.isNotEmpty) {
            await StorageService.rawStorage.delete(key: VaultService.dekStorageKey);
            await StorageService.saveProfileMode(ProfileMode.withPassword);
          }
          rethrow;
        }
        if (VaultService.lockEpoch == startEpoch) {
          VaultService.setActiveDek(dek);
        }
        return true;
      } catch (_) {
        return false;
      } finally {
        VaultService.zeroizeBytes(dek);
      }
    });
  }

  @override
  Future<void> migrateLegacyProfile({required ProfileMode mode, String? password}) async {
    if (mode == ProfileMode.withPassword && (password == null || password.length < 8)) {
      throw ArgumentError('Пароль должен содержать не менее 8 символов');
    }

    await _initializeProfile(mode, password, migrating: true);
  }
}
