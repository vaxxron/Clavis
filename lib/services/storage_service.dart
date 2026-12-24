import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/connection_history_entry.dart';
import '../models/panel_config.dart';
import '../models/ssh_host.dart';
import '../models/ssh_key.dart';
import '../models/ssh_snippet.dart';
import '../models/ssh_tunnel.dart';
import 'auth_service.dart';
import 'credential_clipboard.dart';
import 'known_hosts_service.dart';
import 'vault_service.dart';

class _AsyncLock {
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

class StorageService {
  static FlutterSecureStorage _storage = const FlutterSecureStorage();
  static FlutterSecureStorage get rawStorage => _storage;

  @visibleForTesting
  static void setStorageForTesting(FlutterSecureStorage storage) {
    _storage = storage;
  }

  /// Global callback triggered when encrypted data corruption (MAC failure) is detected
  static VoidCallback? onVaultCorrupted;

  static const _hostsKey = 'clavis_ssh_hosts';
  static const _keysKey = 'clavis_ssh_keys';
  static const _tunnelsKey = 'clavis_ssh_tunnels';
  static const _snippetsKey = 'clavis_ssh_snippets';
  static const _fontSizeKey = 'clavis_terminal_font_size';
  static const _fontFamilyKey = 'clavis_terminal_font_family';
  static const _hasProfileKey = 'clavis_has_profile';
  static const _profileModeKey = 'clavis_profile_mode';
  static const _masterPasswordHashKey = 'clavis_master_password_hash';
  static const _languageKey = 'clavis_language';
  static const _historyKey = 'clavis_connection_history';
  static const _lockFailedAttemptsKey = 'clavis_lock_failed_attempts';
  static const _lockCooldownUntilKey = 'clavis_lock_cooldown_until';
  static const _sidebarCollapsedKey = 'clavis_sidebar_collapsed';
  static const _sshConfigIntegrationKey = 'clavis_ssh_config_integration';
  static const _vaultMigratedKey = 'clavis_vault_migrated';

  /// Executes [computation] under the storage mutex so auth migration and
  /// collection writes cannot race with each other.
  static Future<T> runLocked<T>(Future<T> Function() computation) {
    return _lock.synchronized(computation);
  }

  static Future<bool> hasEncryptedVaultData() async {
    for (final key in [_hostsKey, _keysKey, _tunnelsKey, _snippetsKey, _historyKey, 'clavis_known_hosts']) {
      final value = await _storage.read(key: key);
      if (value?.startsWith(VaultService.versionPrefix) ?? false) return true;
    }
    final all = await _storage.readAll();
    return all.entries.any((e) =>
        e.key.startsWith('panel_') && e.value.startsWith(VaultService.versionPrefix));
  }

  static void clearSensitiveCaches() {
    _cachedHosts = null;
    _cachedKeys = null;
    _cachedTunnels = null;
    hostsCountNotifier.value = 0;
    keysCountNotifier.value = 0;
    tunnelsCountNotifier.value = 0;
    panelsCountNotifier.value = 0;
    hostsNotifier.value = [];
  }

  static void _clearCachesOnVaultLock() {
    clearSensitiveCaches();
    unawaited(CredentialClipboard.onLock());
  }

  static void initializeVaultHooks() {
    VaultService.onLock = _clearCachesOnVaultLock;
  }

  /// Securely reads and decrypts an encrypted value using the active DEK.
  /// Legacy records are accessible only after unlocking.
  static Future<String?> secureRead(String key) async {
    final startEpoch = VaultService.lockEpoch;
    final raw = await _storage.read(key: key);
    if (VaultService.lockEpoch != startEpoch) throw VaultLockedException();
    if (raw == null || raw.isEmpty) return null;

    if (raw.startsWith(VaultService.versionPrefix)) {
      final dek = VaultService.activeDek;
      if (dek == null) {
        throw VaultLockedException();
      }
      try {
        final value = await VaultService.decryptString(raw, storageKey: key, dek: dek);
        if (VaultService.lockEpoch != startEpoch) throw VaultLockedException();
        return value;
      } on VaultCorruptedDataException {
        await _saveCorruptedCiphertextSalvage(key);
        onVaultCorrupted?.call();
        rethrow;
      }
    } else {
      if (!VaultService.isUnlocked) throw VaultLockedException();
      // Once migration has finished, reject unencrypted records instead of
      // silently re-encrypting attacker-injected plaintext.
      final migrated = await _storage.read(key: _vaultMigratedKey);
      if (migrated == 'true') {
        await _saveCorruptedCiphertextSalvage(key);
        onVaultCorrupted?.call();
        throw VaultCorruptedDataException(
          'Обнаружена незашифрованная запись после завершения миграции',
        );
      }
      // Use the same verified write path as ordinary saves. A failure must
      // not be treated as a successful migration.
      await secureWrite(key, raw);
      if (VaultService.lockEpoch != startEpoch) throw VaultLockedException();
      return raw;
    }
  }

  /// Securely encrypts and writes a value using active DEK with roundtrip
  /// and read-back verification.
  static Future<void> secureWrite(String key, String value) async {
    final startEpoch = VaultService.lockEpoch;
    final dek = VaultService.activeDek;
    if (dek == null) {
      throw VaultLockedException();
    }
    final encrypted = await VaultService.encryptString(
      value,
      storageKey: key,
      dek: dek,
    );
    final verify = await VaultService.decryptString(
      encrypted,
      storageKey: key,
      dek: dek,
    );
    if (verify != value) {
      throw StateError('Vault roundtrip verification failed for key $key');
    }
    if (VaultService.lockEpoch != startEpoch) throw VaultLockedException();
    await _storage.write(key: key, value: encrypted);
    final persisted = await _storage.read(key: key);
    if (persisted != encrypted) {
      throw StateError('Vault persistence verification failed for key $key');
    }
  }

  /// Securely deletes a key from storage.
  static Future<void> secureDelete(String key) async {
    await _storage.delete(key: key);
  }

  /// Migrates all known plaintext keys to AES-GCM encrypted format using provided DEK.
  static Future<void> migrateAllPlaintextKeys(List<int> dek) async {
    final keysToMigrate = <String>[
      _hostsKey,
      _keysKey,
      _tunnelsKey,
      _snippetsKey,
      _historyKey,
      'clavis_known_hosts',
    ];

    for (final key in keysToMigrate) {
      final raw = await _storage.read(key: key);
      if (raw == null || raw.isEmpty || raw.startsWith(VaultService.versionPrefix)) {
        continue;
      }
      final encrypted = await VaultService.encryptString(
        raw,
        storageKey: key,
        dek: dek,
      );
      final verify = await VaultService.decryptString(
        encrypted,
        storageKey: key,
        dek: dek,
      );
      if (verify != raw) {
        throw StateError('Migration verification failed for key $key');
      }
      await _storage.write(key: key, value: encrypted);
      final stored = await _storage.read(key: key);
      if (stored != encrypted) {
        throw StateError('Migration persistence failed for key $key');
      }
    }

    final all = await _storage.readAll();
    for (final entry in all.entries) {
      if (entry.key.startsWith('panel_') &&
          entry.value.isNotEmpty &&
          !entry.value.startsWith(VaultService.versionPrefix)) {
        final encrypted = await VaultService.encryptString(
          entry.value,
          storageKey: entry.key,
          dek: dek,
        );
        final verify = await VaultService.decryptString(
          encrypted,
          storageKey: entry.key,
          dek: dek,
        );
        if (verify != entry.value) {
          throw StateError('Migration verification failed for key ${entry.key}');
        }
        await _storage.write(key: entry.key, value: encrypted);
        final stored = await _storage.read(key: entry.key);
        if (stored != encrypted) {
          throw StateError('Migration persistence failed for key ${entry.key}');
        }
      }
    }

    await _storage.write(key: _vaultMigratedKey, value: 'true');
  }

  static final _AsyncLock _lock = _AsyncLock();

  // In-memory cache to prevent data loss on corrupted storage reads
  static List<SshHost>? _cachedHosts;
  static List<SshKey>? _cachedKeys;
  static List<SshTunnel>? _cachedTunnels;

  // Real-time reactive notifiers for instant UI badge updates
  static final ValueNotifier<int> hostsCountNotifier = ValueNotifier<int>(0);
  static final ValueNotifier<int> keysCountNotifier = ValueNotifier<int>(0);
  static final ValueNotifier<int> tunnelsCountNotifier = ValueNotifier<int>(0);
  static final ValueNotifier<int> panelsCountNotifier = ValueNotifier<int>(0);
  static final ValueNotifier<List<SshHost>> hostsNotifier =
      ValueNotifier<List<SshHost>>([]);

  static Future<void> _saveCorruptedCiphertextSalvage(String key) async {
    try {
      final rawCiphertext = await _storage.read(key: key);
      if (rawCiphertext != null && rawCiphertext.startsWith(VaultService.versionPrefix)) {
        await _storage.write(
          key: '${key}_corrupted_salvage',
          value: rawCiphertext,
        );
      }
    } catch (_) {}
  }

  // --- Hosts ---
  static Future<List<SshHost>> loadHosts() async {
    return await _lock.synchronized(_loadHostsUnlocked);
  }

  static Future<List<SshHost>> _loadHostsUnlocked({bool forUpdate = false}) async {
    final startEpoch = VaultService.lockEpoch;
    try {
      final jsonString = await secureRead(_hostsKey);
      if (jsonString != null && jsonString.isNotEmpty) {
        final List<SshHost> hosts;
        try {
          final decoded = json.decode(jsonString);
          if (decoded is! List) {
            throw const FormatException('Expected JSON list for hosts');
          }
          hosts = decoded
              .map((e) => SshHost.fromMap(e as Map<String, dynamic>))
              .toList();
        } catch (fe) {
          await _saveCorruptedCiphertextSalvage(_hostsKey);
          onVaultCorrupted?.call();
          throw VaultCorruptedDataException('Повреждённый JSON хостов', fe);
        }
        if (VaultService.lockEpoch == startEpoch) {
          _cachedHosts = List.of(hosts);
          hostsCountNotifier.value = hosts.length;
          hostsNotifier.value = List.of(hosts);
        }
        return List.of(hosts);
      }
      if (VaultService.lockEpoch == startEpoch) {
        hostsCountNotifier.value = 0;
        hostsNotifier.value = [];
      }
      return [];
    } catch (e) {
      if (forUpdate) rethrow;
      debugPrint('[StorageService] Error loading hosts: ${e.runtimeType}');
      if (e is VaultLockedException || e is VaultCorruptedDataException) rethrow;
      if (VaultService.lockEpoch == startEpoch && _cachedHosts != null) {
        hostsCountNotifier.value = _cachedHosts!.length;
        hostsNotifier.value = List.of(_cachedHosts!);
        return List.of(_cachedHosts!);
      }
      return [];
    }
  }

  static Future<void> saveHosts(List<SshHost> hosts) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final list = hosts.map((h) => h.toMap()).toList();
      final jsonString = json.encode(list);
      await secureWrite(_hostsKey, jsonString);
      if (VaultService.lockEpoch == startEpoch) {
        _cachedHosts = List.of(hosts);
        hostsCountNotifier.value = hosts.length;
        hostsNotifier.value = List.of(hosts);
      }
    });
  }

  static Future<void> addHost(SshHost host) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final hosts = await _loadHostsUnlocked(forUpdate: true);
      hosts.add(host);
      final list = hosts.map((h) => h.toMap()).toList();
      await secureWrite(_hostsKey, json.encode(list));
      if (VaultService.lockEpoch == startEpoch) {
        _cachedHosts = List.of(hosts);
        hostsCountNotifier.value = hosts.length;
        hostsNotifier.value = List.of(hosts);
      }
    });
  }

  static Future<void> deleteHost(String id) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final hosts = await _loadHostsUnlocked(forUpdate: true);
      hosts.removeWhere((h) => h.id == id);
      final list = hosts.map((h) => h.toMap()).toList();
      await secureDelete('panel_$id');
      await secureWrite(_hostsKey, json.encode(list));
      if (VaultService.lockEpoch == startEpoch) {
        _cachedHosts = List.of(hosts);
        hostsCountNotifier.value = hosts.length;
        hostsNotifier.value = List.of(hosts);
      }
      await _refreshPanelsCountUnlocked(hosts);
    });
  }

  // --- Keys ---
  static Future<List<SshKey>> loadKeys() async {
    return await _lock.synchronized(_loadKeysUnlocked);
  }

  static Future<List<SshKey>> _loadKeysUnlocked({bool forUpdate = false}) async {
    final startEpoch = VaultService.lockEpoch;
    try {
      final jsonString = await secureRead(_keysKey);
      if (jsonString != null && jsonString.isNotEmpty) {
        final List<SshKey> keys;
        try {
          final decoded = json.decode(jsonString);
          if (decoded is! List) {
            throw const FormatException('Expected JSON list for keys');
          }
          keys = decoded
              .map((e) => SshKey.fromJson(e as Map<String, dynamic>))
              .toList();
        } catch (fe) {
          await _saveCorruptedCiphertextSalvage(_keysKey);
          onVaultCorrupted?.call();
          throw VaultCorruptedDataException('Повреждённый JSON ключей', fe);
        }
        if (VaultService.lockEpoch == startEpoch) {
          _cachedKeys = List.of(keys);
          keysCountNotifier.value = keys.length;
        }
        return List.of(keys);
      }
      if (VaultService.lockEpoch == startEpoch) {
        keysCountNotifier.value = 0;
      }
      return [];
    } catch (e) {
      if (forUpdate) rethrow;
      debugPrint('[StorageService] Error loading keys: ${e.runtimeType}');
      if (e is VaultLockedException || e is VaultCorruptedDataException) rethrow;
      if (VaultService.lockEpoch == startEpoch && _cachedKeys != null) {
        keysCountNotifier.value = _cachedKeys!.length;
        return List.of(_cachedKeys!);
      }
      return [];
    }
  }

  static Future<void> saveKeys(List<SshKey> keys) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final list = keys.map((k) => k.toJson()).toList();
      final jsonString = json.encode(list);
      await secureWrite(_keysKey, jsonString);
      if (VaultService.lockEpoch == startEpoch) {
        _cachedKeys = List.of(keys);
        keysCountNotifier.value = keys.length;
      }
    });
  }

  static Future<void> addKey(SshKey key) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final keys = await _loadKeysUnlocked(forUpdate: true);
      keys.add(key);
      final list = keys.map((k) => k.toJson()).toList();
      await secureWrite(_keysKey, json.encode(list));
      if (VaultService.lockEpoch == startEpoch) {
        _cachedKeys = List.of(keys);
        keysCountNotifier.value = keys.length;
      }
    });
  }

  static Future<void> deleteKey(String id) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final keys = await _loadKeysUnlocked(forUpdate: true);
      keys.removeWhere((k) => k.id == id);
      final list = keys.map((k) => k.toJson()).toList();
      await secureWrite(_keysKey, json.encode(list));
      if (VaultService.lockEpoch == startEpoch) {
        _cachedKeys = List.of(keys);
        keysCountNotifier.value = keys.length;
      }
    });
  }

  // --- Tunnels ---
  static Future<List<SshTunnel>> loadTunnels() async {
    return await _lock.synchronized(_loadTunnelsUnlocked);
  }

  static Future<List<SshTunnel>> _loadTunnelsUnlocked({bool forUpdate = false}) async {
    final startEpoch = VaultService.lockEpoch;
    try {
      final jsonString = await secureRead(_tunnelsKey);
      if (jsonString != null && jsonString.isNotEmpty) {
        final List<SshTunnel> tunnels;
        try {
          final decoded = json.decode(jsonString);
          if (decoded is! List) {
            throw const FormatException('Expected JSON list for tunnels');
          }
          tunnels = decoded
              .map((e) => SshTunnel.fromJson(e as Map<String, dynamic>))
              .toList();
        } catch (fe) {
          await _saveCorruptedCiphertextSalvage(_tunnelsKey);
          onVaultCorrupted?.call();
          throw VaultCorruptedDataException('Повреждённый JSON туннелей', fe);
        }
        if (VaultService.lockEpoch == startEpoch) {
          _cachedTunnels = List.of(tunnels);
          tunnelsCountNotifier.value = tunnels.length;
        }
        return List.of(tunnels);
      }
      if (VaultService.lockEpoch == startEpoch) {
        tunnelsCountNotifier.value = 0;
      }
      return [];
    } catch (e) {
      if (forUpdate) rethrow;
      debugPrint('[StorageService] Error loading tunnels: ${e.runtimeType}');
      if (e is VaultLockedException || e is VaultCorruptedDataException) rethrow;
      if (VaultService.lockEpoch == startEpoch && _cachedTunnels != null) {
        tunnelsCountNotifier.value = _cachedTunnels!.length;
        return List.of(_cachedTunnels!);
      }
      return [];
    }
  }

  static Future<void> saveTunnels(List<SshTunnel> tunnels) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final list = tunnels.map((t) => t.toJson()).toList();
      final jsonString = json.encode(list);
      await secureWrite(_tunnelsKey, jsonString);
      if (VaultService.lockEpoch == startEpoch) {
        _cachedTunnels = List.of(tunnels);
        tunnelsCountNotifier.value = tunnels.length;
      }
    });
  }

  static Future<void> addTunnel(SshTunnel tunnel) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final tunnels = await _loadTunnelsUnlocked(forUpdate: true);
      tunnels.add(tunnel);
      final list = tunnels.map((t) => t.toJson()).toList();
      await secureWrite(_tunnelsKey, json.encode(list));
      if (VaultService.lockEpoch == startEpoch) {
        _cachedTunnels = List.of(tunnels);
        tunnelsCountNotifier.value = tunnels.length;
      }
    });
  }

  static Future<void> deleteTunnel(String id) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final tunnels = await _loadTunnelsUnlocked(forUpdate: true);
      tunnels.removeWhere((t) => t.id == id);
      final list = tunnels.map((t) => t.toJson()).toList();
      await secureWrite(_tunnelsKey, json.encode(list));
      if (VaultService.lockEpoch == startEpoch) {
        _cachedTunnels = List.of(tunnels);
        tunnelsCountNotifier.value = tunnels.length;
      }
    });
  }

  // --- Snippets (Быстрые команды) ---
  static Future<List<SshSnippet>> loadSnippets() async {
    return await _lock.synchronized(_loadSnippetsUnlocked);
  }

  static Future<List<SshSnippet>> _loadSnippetsUnlocked({bool forUpdate = false}) async {
    try {
      final jsonString = await secureRead(_snippetsKey);
      if (jsonString != null && jsonString.isNotEmpty) {
        try {
          final decoded = json.decode(jsonString);
          if (decoded is! List) {
            throw const FormatException('Expected JSON list for snippets');
          }
          return decoded
              .map((e) => SshSnippet.fromJson(e as Map<String, dynamic>))
              .toList();
        } catch (fe) {
          await _saveCorruptedCiphertextSalvage(_snippetsKey);
          onVaultCorrupted?.call();
          throw VaultCorruptedDataException('Повреждённый JSON сниппетов', fe);
        }
      }
    } catch (e) {
      if (forUpdate) rethrow;
      debugPrint('[StorageService] Error loading snippets: ${e.runtimeType}');
      if (e is VaultLockedException || e is VaultCorruptedDataException) rethrow;
      return [];
    }

    // Default pro snippets if none saved yet
    final defaults = [
      SshSnippet(id: 's1', title: 'Память', command: 'free -h\n'),
      SshSnippet(id: 's2', title: 'Диск', command: 'df -h\n'),
      SshSnippet(id: 's3', title: 'Docker', command: 'docker ps\n'),
      SshSnippet(id: 's4', title: 'Аптайм', command: 'uptime\n'),
      SshSnippet(id: 's5', title: 'Службы', command: 'systemctl status\n'),
    ];
    try {
      await _saveSnippetsUnlocked(defaults);
    } catch (_) {}
    return defaults;
  }

  static Future<void> saveSnippets(List<SshSnippet> snippets) async {
    await _lock.synchronized(() async {
      await _saveSnippetsUnlocked(snippets);
    });
  }

  static Future<void> addSnippet(SshSnippet snippet) async {
    await _lock.synchronized(() async {
      final snippets = await _loadSnippetsUnlocked(forUpdate: true);
      snippets.add(snippet);
      await _saveSnippetsUnlocked(snippets);
    });
  }

  static Future<void> deleteSnippet(String id) async {
    await _lock.synchronized(() async {
      final snippets = await _loadSnippetsUnlocked(forUpdate: true);
      snippets.removeWhere((s) => s.id == id);
      await _saveSnippetsUnlocked(snippets);
    });
  }

  static Future<void> _saveSnippetsUnlocked(List<SshSnippet> snippets) async {
    final list = snippets.map((s) => s.toJson()).toList();
    await secureWrite(_snippetsKey, json.encode(list));
  }

  // --- Terminal Preferences ---
  static Future<double> loadTerminalFontSize() async {
    try {
      final str = await _storage.read(key: _fontSizeKey);
      if (str != null) {
        return double.tryParse(str) ?? 13.0;
      }
    } catch (_) {}
    return 13.0;
  }

  static Future<void> saveTerminalFontSize(double size) async {
    await _storage.write(key: _fontSizeKey, value: size.toString());
  }

  static Future<String> loadTerminalFontFamily() async {
    try {
      final str = await _storage.read(key: _fontFamilyKey);
      if (str != null && str.isNotEmpty) {
        return str;
      }
    } catch (_) {}
    return 'Consolas';
  }

  static Future<void> saveTerminalFontFamily(String family) async {
    await _storage.write(key: _fontFamilyKey, value: family);
  }

  // --- Profile & Authentication ---
  static Future<bool> loadHasProfile() async {
    if (await _storage.read(key: _hasProfileKey) == 'true') return true;
    // A restart may occur after key persistence but before the profile flag.
    for (final key in [VaultService.wrappedDekStorageKey, VaultService.dekStorageKey, _masterPasswordHashKey]) {
      if ((await _storage.read(key: key))?.isNotEmpty == true) return true;
    }
    return false;
  }

  static Future<void> saveHasProfile(bool hasProfile) async {
    await _storage.write(key: _hasProfileKey, value: hasProfile.toString());
  }

  static Future<ProfileMode> loadProfileMode() async {
    // A wrapped key takes precedence during a partially completed mode change.
    final wrapped = await _storage.read(key: VaultService.wrappedDekStorageKey);
    if (wrapped?.isNotEmpty == true) return ProfileMode.withPassword;
    final hash = await _storage.read(key: _masterPasswordHashKey);
    if (hash?.isNotEmpty == true) return ProfileMode.withPassword;
    final str = await _storage.read(key: _profileModeKey);
    if (str != null && str != 'noPassword') return ProfileMode.withPassword;
    return ProfileMode.noPassword;
  }

  static Future<void> saveProfileMode(ProfileMode mode) async {
    await _storage.write(
      key: _profileModeKey,
      value: mode == ProfileMode.withPassword ? 'withPassword' : 'noPassword',
    );
  }

  static Future<String?> loadMasterPasswordHash() async {
    return await _storage.read(key: _masterPasswordHashKey);
  }

  static Future<void> saveMasterPasswordHash(String? hash) async {
    if (hash == null) {
      await _storage.delete(key: _masterPasswordHashKey);
    } else {
      await _storage.write(key: _masterPasswordHashKey, value: hash);
    }
  }

  // --- Localization ---
  static String currentLanguage = 'ru';

  static Future<String?> loadLanguage() async {
    try {
      final lang = await _storage.read(key: _languageKey);
      if (lang != null && lang.isNotEmpty) {
        currentLanguage = lang;
        return lang;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> saveLanguage(String langCode) async {
    currentLanguage = langCode;
    await _storage.write(key: _languageKey, value: langCode);
  }

  static Future<bool> loadAutoCheckUpdates() async {
    try {
      final val = await _storage.read(key: 'clavis_auto_check_updates');
      if (val == null) return true;
      return val == 'true';
    } catch (_) {
      return true;
    }
  }

  static Future<void> saveAutoCheckUpdates(bool enabled) async {
    try {
      await _storage.write(key: 'clavis_auto_check_updates', value: enabled ? 'true' : 'false');
    } catch (_) {}
  }

  static const String defaultUpdateServerUrl = 'https://raw.githubusercontent.com/vaxxron/Clavis/main/server_updates/';

  static Future<String> loadUpdateServerUrl() async {
    try {
      final val = await _storage.read(key: 'clavis_update_server_url');
      if (val != null && val.trim().isNotEmpty) return val.trim();
    } catch (_) {}
    return defaultUpdateServerUrl;
  }

  static Future<void> saveUpdateServerUrl(String url) async {
    try {
      await _storage.write(key: 'clavis_update_server_url', value: url.trim());
    } catch (_) {}
  }

  // --- Connection History (Last 50) ---
  static Future<List<ConnectionHistoryEntry>> loadConnectionHistory() =>
      _readHistory(forUpdate: false);

  static Future<List<ConnectionHistoryEntry>> _readHistory({required bool forUpdate}) async {
    try {
      final jsonString = await secureRead(_historyKey);
      if (jsonString != null && jsonString.isNotEmpty) {
        try {
          final decoded = json.decode(jsonString);
          if (decoded is! List) {
            throw const FormatException('Expected JSON list for history');
          }
          return decoded
              .map(
                (e) => ConnectionHistoryEntry.fromMap(e as Map<String, dynamic>),
              )
              .toList();
        } catch (fe) {
          await _saveCorruptedCiphertextSalvage(_historyKey);
          debugPrint('[StorageService] Corrupted history JSON schema: ${fe.runtimeType}');
          if (forUpdate) rethrow;
          return [];
        }
      }
    } catch (e) {
      if (forUpdate) rethrow;
      debugPrint('[StorageService] Error loading history: ${e.runtimeType}');
      if (e is VaultLockedException || e is VaultCorruptedDataException) rethrow;
    }
    return [];
  }

  static Future<void> recordConnection(SshHost host) async {
    await _lock.synchronized(() async {
      try {
        final history = await _readHistory(forUpdate: true);
        final normHost = host.host.trim().toLowerCase();
        final normUser = host.username.trim();
        final normPort = host.port <= 0 ? 22 : host.port;

        // Remove existing occurrence to promote to top
        history.removeWhere((item) {
          if (item.hostId != null && item.hostId == host.id) return true;
          return item.host.trim().toLowerCase() == normHost &&
              item.username.trim() == normUser &&
              (item.port <= 0 ? 22 : item.port) == normPort;
        });

        history.insert(
          0,
          ConnectionHistoryEntry(
            hostId: host.id,
            host: host.host,
            username: host.username,
            port: normPort,
            name: host.name,
            timestamp: DateTime.now(),
          ),
        );

        // Keep last 50
        final trimmed = history.take(50).toList();
        final jsonString = json.encode(trimmed.map((e) => e.toMap()).toList());
        await secureWrite(_historyKey, jsonString);
      } catch (e) {
        debugPrint(
          '[StorageService] Error recording history: ${e.runtimeType}',
        );
      }
    });
  }

  // --- Panels (aaPanel) ---
  static Future<PanelConfig?> loadPanelConfig(String hostId) async {
    try {
      final jsonString = await secureRead('panel_$hostId');
      if (jsonString != null && jsonString.isNotEmpty) {
        return PanelConfig.fromJson(jsonString);
      }
    } catch (e) {
      debugPrint(
        '[StorageService] Error loading panel config: ${e.runtimeType}',
      );
      if (e is VaultLockedException || e is VaultCorruptedDataException) rethrow;
    }
    return null;
  }

  static Future<void> savePanelConfig(PanelConfig config) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      final jsonString = config.toJson();
      await secureWrite('panel_${config.hostId}', jsonString);
      if (VaultService.lockEpoch == startEpoch) {
        await _refreshPanelsCountUnlocked();
      }
    });
  }

  static Future<void> deletePanelConfig(String hostId) async {
    await _lock.synchronized(() async {
      final startEpoch = VaultService.lockEpoch;
      await secureDelete('panel_$hostId');
      if (VaultService.lockEpoch == startEpoch) {
        await _refreshPanelsCountUnlocked();
      }
    });
  }

  static Future<int> refreshPanelsCount([List<SshHost>? currentHosts]) async {
    return await _lock.synchronized(() => _refreshPanelsCountUnlocked(currentHosts));
  }

  static Future<int> _refreshPanelsCountUnlocked([List<SshHost>? currentHosts]) async {
    try {
      final hosts = currentHosts ?? await _loadHostsUnlocked();
      int count = 0;
      for (final h in hosts) {
        final exists = await secureRead('panel_${h.id}');
        if (exists != null && exists.isNotEmpty) {
          count++;
        }
      }
      panelsCountNotifier.value = count;
      return count;
    } catch (_) {
      return 0;
    }
  }

  // --- Lock State & Brute Force Protection ---
  static Future<int> loadLockFailedAttempts() async {
    try {
      final val = await _storage.read(key: _lockFailedAttemptsKey);
      if (val != null) {
        return int.tryParse(val) ?? 0;
      }
    } catch (e) {
      debugPrint(
        '[StorageService] Error loading lock attempts: ${e.runtimeType}',
      );
    }
    return 0;
  }

  static Future<DateTime?> loadLockCooldownUntil() async {
    try {
      final val = await _storage.read(key: _lockCooldownUntilKey);
      if (val != null) {
        final ms = int.tryParse(val);
        if (ms != null) {
          return DateTime.fromMillisecondsSinceEpoch(ms);
        }
      }
    } catch (e) {
      debugPrint(
        '[StorageService] Error loading lock cooldown: ${e.runtimeType}',
      );
    }
    return null;
  }

  static Future<void> saveLockState(
    int failedAttempts,
    DateTime? cooldownUntil,
  ) async {
    try {
      await _storage.write(
        key: _lockFailedAttemptsKey,
        value: failedAttempts.toString(),
      );
      if (cooldownUntil != null) {
        await _storage.write(
          key: _lockCooldownUntilKey,
          value: cooldownUntil.millisecondsSinceEpoch.toString(),
        );
      } else {
        await _storage.delete(key: _lockCooldownUntilKey);
      }
    } catch (e) {
      debugPrint('[StorageService] Error saving lock state: ${e.runtimeType}');
    }
  }

  static Future<void> clearLockState() async {
    try {
      await _storage.delete(key: _lockFailedAttemptsKey);
      await _storage.delete(key: _lockCooldownUntilKey);
    } catch (e) {
      debugPrint(
        '[StorageService] Error clearing lock state: ${e.runtimeType}',
      );
    }
  }

  // --- Auth Reset (Full Reset for New PC / Clean Start) ---
  static Future<void> resetAuth() async {
    await clearAll();
  }

  // --- Sidebar & Integration Settings ---
  static Future<bool> loadSidebarCollapsed() async {
    try {
      final val = await _storage.read(key: _sidebarCollapsedKey);
      return val == 'true';
    } catch (_) {
      return false;
    }
  }

  static Future<void> saveSidebarCollapsed(bool collapsed) async {
    try {
      await _storage.write(key: _sidebarCollapsedKey, value: collapsed ? 'true' : 'false');
    } catch (_) {}
  }

  static Future<bool> loadSshConfigIntegrationEnabled() async {
    try {
      final val = await _storage.read(key: _sshConfigIntegrationKey);
      if (val == null) return true; // Enabled by default
      return val == 'true';
    } catch (_) {
      return true;
    }
  }

  static Future<void> saveSshConfigIntegrationEnabled(bool enabled) async {
    try {
      await _storage.write(key: _sshConfigIntegrationKey, value: enabled ? 'true' : 'false');
    } catch (_) {}
  }

  // --- Clear User Data (Preserves Profile & Master Password) ---
  static Future<void> clearUserData() async {
    await _lock.synchronized(() async {
      final panelHostIds = <String>{...?_cachedHosts?.map((host) => host.id)};
      try {
        final hostsJson = await secureRead(_hostsKey);
        if (hostsJson != null && hostsJson.isNotEmpty) {
          final list = json.decode(hostsJson) as List<dynamic>;
          panelHostIds.addAll(
            list
                .whereType<Map<String, dynamic>>()
                .map((host) => host['id'])
                .whereType<String>(),
          );
        }
      } catch (_) {}

      _cachedHosts = [];
      _cachedKeys = [];
      _cachedTunnels = [];
      hostsCountNotifier.value = 0;
      hostsNotifier.value = [];
      keysCountNotifier.value = 0;
      tunnelsCountNotifier.value = 0;
      panelsCountNotifier.value = 0;

      await secureDelete(_hostsKey);
      await secureDelete(_keysKey);
      await secureDelete(_tunnelsKey);
      await secureDelete(_snippetsKey);
      await secureDelete(_historyKey);
      await secureDelete('${_hostsKey}_corrupted_salvage');
      await secureDelete('${_keysKey}_corrupted_salvage');
      await secureDelete('${_tunnelsKey}_corrupted_salvage');
      await secureDelete('${_snippetsKey}_corrupted_salvage');
      await secureDelete('${_historyKey}_corrupted_salvage');
      await secureDelete('clavis_known_hosts_corrupted_salvage');

      for (final hostId in panelHostIds) {
        await secureDelete('panel_$hostId');
      }
      try {
        final all = await _storage.readAll();
        for (final k in all.keys) {
          if (k.startsWith('panel_') || k.endsWith('_corrupted_salvage')) {
            await _storage.delete(key: k);
          }
        }
      } catch (_) {}

      await KnownHostsService.clearAll();
    });
  }

  // --- Clear Everything (Factory Reset) ---
  static Future<void> clearAll() async {
    await _lock.synchronized(() async {
      // Remove per-host panel configurations as well as the aggregate data.
      // Keep a copy before clearing the in-memory cache so the keys can be
      // deleted even when the hosts list is currently unavailable.
      final panelHostIds = <String>{...?_cachedHosts?.map((host) => host.id)};
      try {
        final hostsJson = await secureRead(_hostsKey);
        if (hostsJson != null && hostsJson.isNotEmpty) {
          final list = json.decode(hostsJson) as List<dynamic>;
          panelHostIds.addAll(
            list
                .whereType<Map<String, dynamic>>()
                .map((host) => host['id'])
                .whereType<String>(),
          );
        }
      } catch (_) {
        // Continue clearing the rest of the vault if the hosts record is
        // already damaged or unavailable.
      }

      // Lock immediately so active sessions/clipboard cannot use the DEK
      // while keys are being removed.
      VaultService.lock();

      _cachedHosts = [];
      _cachedKeys = [];
      _cachedTunnels = [];
      hostsCountNotifier.value = 0;
      hostsNotifier.value = [];
      keysCountNotifier.value = 0;
      tunnelsCountNotifier.value = 0;
      panelsCountNotifier.value = 0;
      await secureDelete(_hostsKey);
      await secureDelete(_keysKey);
      await secureDelete(_tunnelsKey);
      await secureDelete(_snippetsKey);
      await secureDelete('${_hostsKey}_corrupted_salvage');
      await secureDelete('${_keysKey}_corrupted_salvage');
      await secureDelete('${_tunnelsKey}_corrupted_salvage');
      await secureDelete('${_snippetsKey}_corrupted_salvage');
      await secureDelete('${_historyKey}_corrupted_salvage');
      await secureDelete('clavis_known_hosts_corrupted_salvage');
      await _storage.delete(key: _fontSizeKey);
      await _storage.delete(key: _fontFamilyKey);
      await _storage.delete(key: _hasProfileKey);
      await _storage.delete(key: _profileModeKey);
      await _storage.delete(key: _masterPasswordHashKey);
      await _storage.delete(key: _sidebarCollapsedKey);
      await _storage.delete(key: _sshConfigIntegrationKey);
      await _storage.delete(key: _vaultMigratedKey);
      await _storage.delete(key: 'clavis_update_server_url');
      await _storage.delete(key: 'clavis_auto_check_updates');
      await _storage.delete(key: VaultService.wrappedDekStorageKey);
      await _storage.delete(key: VaultService.dekStorageKey);
      await secureDelete(_historyKey);
      for (final hostId in panelHostIds) {
        await secureDelete('panel_$hostId');
      }
      try {
        final all = await _storage.readAll();
        for (final k in all.keys) {
          if (k.startsWith('panel_') || k.endsWith('_corrupted_salvage')) {
            await _storage.delete(key: k);
          }
        }
      } catch (_) {}
      await _storage.delete(key: _lockFailedAttemptsKey);
      await _storage.delete(key: _lockCooldownUntilKey);
      // ignore: invalid_use_of_visible_for_testing_member
      AuthServiceImpl.resetInMemoryLockState();
      await KnownHostsService.clearAll();
    });
  }
}
