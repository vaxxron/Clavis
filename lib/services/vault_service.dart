import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// Thrown when an operation requires an unlocked vault but the DEK is not in memory.
class VaultLockedException implements Exception {
  final String message;
  VaultLockedException([this.message = 'Хранилище заблокировано']);

  @override
  String toString() => message;
}

/// Thrown when encrypted data cannot be decrypted due to authentication MAC failure
/// or corrupted/tampered payload.
class VaultCorruptedDataException implements Exception {
  final String message;
  final Object? cause;
  VaultCorruptedDataException([this.message = 'Данные повреждены', this.cause]);

  @override
  String toString() => message;
}

/// Handles cryptographic operations for CLAVIS:
/// - Key Derivation: Argon2id (memory: 19456 KiB, iterations: 2, parallelism: 1, hashLength: 32)
/// - Encryption: AES-256-GCM with 12-byte random nonce and 16-byte MAC
/// - Authenticated Additional Data (AAD): storage key name
/// - Format: "v1:" + base64(nonce + ciphertext + mac)
class VaultService {
  static const int argon2Memory = 19456; // KiB (~19 MB)
  static const int argon2Iterations = 2;
  static const int argon2Parallelism = 1;
  static const int argon2HashLength = 32; // 256 bits

  static const int dekLengthBytes = 32; // 256 bits
  static const int saltLengthBytes = 16;
  static const int nonceLengthBytes = 12;
  static const int macLengthBytes = 16;

  // Bounds prevent a tampered local wrapper from forcing an excessive KDF
  // allocation or an unexpectedly expensive unlock operation.
  static const int minArgon2Memory = 512;
  static const int maxArgon2Memory = 128 * 1024;
  static const int minArgon2Iterations = 1;
  static const int maxArgon2Iterations = 10;
  static const int minArgon2Parallelism = 1;
  static const int maxArgon2Parallelism = 4;
  static const int minArgon2HashLength = 16;
  static const int maxArgon2HashLength = 64;

  static const String versionPrefix = 'v1:';
  static const String wrappedDekStorageKey = 'clavis_wrapped_dek';
  static const String dekStorageKey = 'clavis_dek';

  /// When true, deriveKek runs on the current thread rather than spawning an isolate.
  /// Used in Flutter widget tests to prevent fake-async zone deadlocks.
  /// Guarded by kDebugMode to prevent activation in release binaries [VULN-215].
  @visibleForTesting
  static bool useDirectKdfInTests = false;
  static void Function()? onLock;

  // In-memory active DEK (cleared on lock)
  static List<int>? _activeDek;
  static int _lockEpoch = 0;

  /// Monotonic counter incremented every time the vault is locked.
  static int get lockEpoch => _lockEpoch;

  /// Returns true if the vault is currently unlocked and DEK is loaded in memory.
  static bool get isUnlocked => _activeDek != null;

  /// Returns an unmodifiable view of active DEK in memory.
  static List<int>? get activeDek =>
      _activeDek != null ? List<int>.unmodifiable(_activeDek!) : null;

  /// Sets the active in-memory DEK.
  static void setActiveDek(List<int>? dek) {
    if (_activeDek != null) {
      for (int i = 0; i < _activeDek!.length; i++) {
        _activeDek![i] = 0;
      }
      _activeDek = null;
    }
    if (dek != null) {
      if (dek.length != dekLengthBytes) {
        throw ArgumentError('DEK must be exactly $dekLengthBytes bytes');
      }
      _activeDek = List<int>.from(dek);
    }
  }

  /// Helper to securely wipe a mutable byte list.
  static void zeroizeBytes(List<int>? bytes) {
    if (bytes == null) return;
    for (int i = 0; i < bytes.length; i++) {
      bytes[i] = 0;
    }
  }

  /// Wipes DEK from memory and locks the vault.
  static void lock() {
    _lockEpoch++;
    if (_activeDek != null) {
      // Overwrite with zeros before clearing reference and invoking callbacks
      zeroizeBytes(_activeDek);
      _activeDek = null;
    }
    onLock?.call();
  }

  /// Generates cryptographically secure random bytes.
  static List<int> generateRandomBytes(int count) {
    final rng = Random.secure();
    return List<int>.generate(count, (_) => rng.nextInt(256));
  }

  /// Derives KEK using Argon2id inside an isolated thread to prevent UI freezing.
  static Future<List<int>> deriveKek({
    required String password,
    required List<int> salt,
    int memory = argon2Memory,
    int iterations = argon2Iterations,
    int parallelism = argon2Parallelism,
    int hashLength = argon2HashLength,
  }) async {
    if (salt.length < 8) {
      throw ArgumentError('Argon2 salt must be at least 8 bytes');
    }

    // Widget tests use a deliberately lightweight HMAC substitute and store
    // its test-only parameters in the wrapper. Do not apply production KDF
    // bounds to that explicit test mode.
    if (kDebugMode && useDirectKdfInTests) {
      final hmac = Hmac.sha256();
      final mac = await hmac.calculateMac(
        utf8.encode(password),
        secretKey: SecretKey(salt),
      );
      return List<int>.from(mac.bytes);
    }

    if (memory < minArgon2Memory || memory > maxArgon2Memory) {
      throw ArgumentError('Argon2 memory is outside the allowed range');
    }
    if (iterations < minArgon2Iterations || iterations > maxArgon2Iterations) {
      throw ArgumentError('Argon2 iterations are outside the allowed range');
    }
    if (parallelism < minArgon2Parallelism ||
        parallelism > maxArgon2Parallelism) {
      throw ArgumentError('Argon2 parallelism is outside the allowed range');
    }
    if (hashLength < minArgon2HashLength || hashLength > maxArgon2HashLength) {
      throw ArgumentError('Argon2 hash length is outside the allowed range');
    }

    return await Isolate.run(() async {
      final kdf = Argon2id(
        memory: memory,
        iterations: iterations,
        parallelism: parallelism,
        hashLength: hashLength,
      );
      final passBytes = Uint8List.fromList(utf8.encode(password));
      final secretKey = SecretKey(passBytes);
      SecretKey? derived;
      List<int>? extracted;
      try {
        derived = await kdf.deriveKey(secretKey: secretKey, nonce: salt);
        extracted = await derived.extractBytes();
        return List<int>.from(extracted);
      } finally {
        zeroizeBytes(passBytes);
        try {
          (derived as dynamic)?.destroy();
        } catch (_) {}
      }
    });
  }

  /// Encrypts plaintext string using AES-256-GCM with storageKey passed as AAD.
  /// Resulting format: "v1:" + base64(nonce(12) + ciphertext + mac(16))
  static Future<String> encryptString(
    String plaintext, {
    required String storageKey,
    required List<int> dek,
  }) async {
    final algorithm = AesGcm.with256bits();
    final secretKey = SecretKey(dek);
    final nonce = generateRandomBytes(nonceLengthBytes);
    final aad = utf8.encode(storageKey);
    final clearBytes = Uint8List.fromList(utf8.encode(plaintext));

    try {
      final secretBox = await algorithm.encrypt(
        clearBytes,
        secretKey: secretKey,
        nonce: nonce,
        aad: aad,
      );

      final combined = <int>[
        ...secretBox.nonce,
        ...secretBox.cipherText,
        ...secretBox.mac.bytes,
      ];

      return '$versionPrefix${base64.encode(combined)}';
    } finally {
      zeroizeBytes(clearBytes);
    }
  }

  /// Decrypts encrypted string format "v1:" + base64(nonce(12) + ciphertext + mac(16))
  /// Verifies AAD matches storageKey.
  /// Throws [VaultCorruptedDataException] if MAC does not verify or format is invalid.
  static Future<String> decryptString(
    String encryptedString, {
    required String storageKey,
    required List<int> dek,
  }) async {
    if (!encryptedString.startsWith(versionPrefix)) {
      throw VaultCorruptedDataException(
        'Неверный префикс зашифрованных данных',
      );
    }

    final rawB64 = encryptedString.substring(versionPrefix.length);
    final List<int> combined;
    try {
      combined = base64.decode(rawB64);
    } catch (e) {
      throw VaultCorruptedDataException(
        'Некорректная кодировка данных base64',
        e,
      );
    }

    if (combined.length < nonceLengthBytes + macLengthBytes) {
      throw VaultCorruptedDataException(
        'Длина зашифрованных данных меньше минимальной',
      );
    }

    final nonce = combined.sublist(0, nonceLengthBytes);
    final macBytes = combined.sublist(combined.length - macLengthBytes);
    final cipherText = combined.sublist(
      nonceLengthBytes,
      combined.length - macLengthBytes,
    );

    final algorithm = AesGcm.with256bits();
    final secretKey = SecretKey(dek);
    final aad = utf8.encode(storageKey);
    final secretBox = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));

    List<int>? decryptedBytes;
    try {
      decryptedBytes = await algorithm.decrypt(
        secretBox,
        secretKey: secretKey,
        aad: aad,
      );
      return utf8.decode(decryptedBytes);
    } catch (e) {
      throw VaultCorruptedDataException(
        'Ошибка проверки подлинности данных (MAC)',
        e,
      );
    } finally {
      zeroizeBytes(decryptedBytes);
    }
  }

  /// Wraps DEK with password-derived KEK and returns a JSON payload containing salt and metadata.
  static Future<String> wrapDek({
    required List<int> dek,
    required String password,
  }) async {
    final salt = generateRandomBytes(saltLengthBytes);
    final isTestKdf = kDebugMode && useDirectKdfInTests;
    final memory = isTestKdf ? 1000 : argon2Memory;
    final iterations = isTestKdf ? 1 : argon2Iterations;
    final parallelism = argon2Parallelism;
    final hashLength = argon2HashLength;
    final metadata = json.encode({
      'salt': base64.encode(salt),
      'memory': memory,
      'iterations': iterations,
      'parallelism': parallelism,
      'hashLength': hashLength,
    });

    List<int>? kek;
    try {
      kek = await deriveKek(password: password, salt: salt);
      final wrappedPayload = await encryptString(
        base64.encode(dek),
        storageKey: '$wrappedDekStorageKey:$metadata',
        dek: kek,
      );

      final map = {
        'version': 2,
        'salt': base64.encode(salt),
        'memory': memory,
        'iterations': iterations,
        'parallelism': parallelism,
        'hashLength': hashLength,
        'wrappedDek': wrappedPayload,
      };

      return json.encode(map);
    } finally {
      if (kek != null) {
        for (int i = 0; i < kek.length; i++) {
          kek[i] = 0;
        }
      }
    }
  }

  /// Unwraps DEK from JSON payload using master password.
  /// Throws [VaultCorruptedDataException] if password is wrong or payload is tampered.
  static Future<List<int>> unwrapDek({
    required String wrappedJson,
    required String password,
  }) async {
    final Map<String, dynamic> map;
    try {
      final decoded = json.decode(wrappedJson);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected JSON object');
      }
      map = decoded;
    } catch (e) {
      throw VaultCorruptedDataException('Некорректный формат обёртки ключа', e);
    }

    final saltRaw = map['salt'];
    final wrappedRaw = map['wrappedDek'];
    if (saltRaw is! String || wrappedRaw is! String) {
      throw VaultCorruptedDataException('Отсутствуют или повреждены параметры обёртки ключа');
    }
    final saltB64 = saltRaw;
    final wrappedPayload = wrappedRaw;

    final List<int> salt;
    try {
      salt = base64.decode(saltB64);
    } catch (e) {
      throw VaultCorruptedDataException('Некорректная кодировка соли', e);
    }

    int parseBoundedParam(String key, int fallback) {
      final raw = map[key];
      if (raw == null) return fallback;
      if (raw is! num || raw.isNaN || raw.isInfinite) {
        throw VaultCorruptedDataException('Некорректный тип параметра Argon2id: $key');
      }
      return raw.toInt();
    }

    final memory = parseBoundedParam('memory', argon2Memory);
    final iterations = parseBoundedParam('iterations', argon2Iterations);
    final parallelism = parseBoundedParam('parallelism', argon2Parallelism);
    final hashLength = parseBoundedParam('hashLength', argon2HashLength);

    if (memory < minArgon2Memory ||
        memory > maxArgon2Memory ||
        iterations < minArgon2Iterations ||
        iterations > maxArgon2Iterations ||
        parallelism < minArgon2Parallelism ||
        parallelism > maxArgon2Parallelism ||
        hashLength < minArgon2HashLength ||
        hashLength > maxArgon2HashLength) {
      throw VaultCorruptedDataException('Недопустимые параметры Argon2id');
    }

    if (salt.length < 8 || salt.length > 1024) {
      throw VaultCorruptedDataException('Некорректный размер соли');
    }

    List<int>? kek;
    try {
      kek = await deriveKek(
        password: password,
        salt: salt,
        memory: memory,
        iterations: iterations,
        parallelism: parallelism,
        hashLength: hashLength,
      );

      final metadata = json.encode({
        'salt': saltB64,
        'memory': memory,
        'iterations': iterations,
        'parallelism': parallelism,
        'hashLength': hashLength,
      });
      final aadKey = map['version'] == 2
          ? '$wrappedDekStorageKey:$metadata'
          : wrappedDekStorageKey;
      final decryptedDekB64 = await decryptString(
        wrappedPayload,
        storageKey: aadKey,
        dek: kek,
      );

      final List<int> dek;
      try {
        dek = base64.decode(decryptedDekB64);
      } catch (e) {
        throw VaultCorruptedDataException('Некорректная кодировка DEK', e);
      }
      if (dek.length != dekLengthBytes) {
        zeroizeBytes(dek);
        throw VaultCorruptedDataException('Размер развёрнутого DEK некорректен');
      }
      return dek;
    } finally {
      zeroizeBytes(kek);
    }
  }
}
