import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'storage_service.dart';

/// Exception thrown when the known hosts storage is unavailable or read/write fails.
class KnownHostsUnavailable implements Exception {
  final Object? cause;
  KnownHostsUnavailable([this.cause]);

  @override
  String toString() => 'Не удалось прочитать список доверенных серверов';
}

/// Information passed to host key verification prompt handler.
class HostKeyPromptData {
  final String host;
  final int port;
  final String type;
  final String fingerprintHex;
  final bool isMismatch;
  final String? existingRecord;

  const HostKeyPromptData({
    required this.host,
    required this.port,
    required this.type,
    required this.fingerprintHex,
    required this.isMismatch,
    this.existingRecord,
  });
}

typedef HostKeyPromptHandler = Future<bool> Function(HostKeyPromptData data);

/// Manages SSH known host fingerprints to protect against Man-in-the-Middle (MITM) attacks.
class KnownHostsService {
  static const _knownHostsKey = 'clavis_known_hosts';
  static Future<void>? _writeQueue;

  static Future<T> _serialized<T>(Future<T> Function() operation) async {
    final prev = _writeQueue;
    final completer = Completer<void>();
    _writeQueue = completer.future;
    if (prev != null) {
      try {
        await prev;
      } catch (_) {}
    }
    try {
      return await operation();
    } finally {
      if (identical(_writeQueue, completer.future)) {
        _writeQueue = null;
      }
      completer.complete();
    }
  }

  @visibleForTesting
  static void setStorageForTesting(FlutterSecureStorage storage) {
    // ignore: invalid_use_of_visible_for_testing_member
    StorageService.setStorageForTesting(storage);
  }

  /// Global prompt handler invoked to show UI dialogs when a server is new or changed.
  static HostKeyPromptHandler? promptHandler;

  /// Strict regex for valid key algorithm name
  static final RegExp _validTypeRegex = RegExp(r'^[a-zA-Z0-9_\-\.@]{1,64}$');

  /// Strict regex for valid record: "`type` `hex:hex:...`" (case-insensitive to avoid MITM downgrade)
  static final RegExp _validRecordRegex = RegExp(
    r'^[a-zA-Z0-9_\-\.@]+\s+[0-9a-f]{2}(:[0-9a-f]{2})+$',
    caseSensitive: false,
  );

  /// Formats a 16-byte IPv6 address into lowercase RFC 5952 compressed form.
  static String _formatCanonicalIpv6(Uint8List rawBytes) {
    final words = List<int>.generate(
      8,
      (i) => (rawBytes[i * 2] << 8) | rawBytes[i * 2 + 1],
    );
    int bestStart = -1;
    int bestLen = 0;
    int curStart = -1;
    int curLen = 0;
    for (int i = 0; i < 8; i++) {
      if (words[i] == 0) {
        if (curStart == -1) {
          curStart = i;
          curLen = 1;
        } else {
          curLen++;
        }
        if (curLen > bestLen) {
          bestStart = curStart;
          bestLen = curLen;
        }
      } else {
        curStart = -1;
        curLen = 0;
      }
    }
    if (bestLen < 2) {
      bestStart = -1;
      bestLen = 0;
    }

    final buf = StringBuffer();
    int i = 0;
    while (i < 8) {
      if (i == bestStart) {
        buf.write('::');
        i += bestLen;
        continue;
      }
      if (i > 0 && !(bestStart != -1 && i == bestStart + bestLen)) {
        buf.write(':');
      }
      buf.write(words[i].toRadixString(16));
      i++;
    }
    return buf.toString();
  }

  /// Canonicalizes host & port into a consistent known_hosts lookup key.
  static String normalizeHostPortKey(String host, int port) {
    var cleanHost = host.trim().toLowerCase();
    if (cleanHost.startsWith('[') &&
        cleanHost.endsWith(']') &&
        cleanHost.length > 2) {
      cleanHost = cleanHost.substring(1, cleanHost.length - 1);
    }
    while (cleanHost.endsWith('.')) {
      cleanHost = cleanHost.substring(0, cleanHost.length - 1);
    }
    final normPort = port <= 0 ? 22 : port;
    final zoneIdx = cleanHost.indexOf('%');
    final addrPart = zoneIdx >= 0 ? cleanHost.substring(0, zoneIdx) : cleanHost;
    final zonePart = zoneIdx >= 0 ? cleanHost.substring(zoneIdx) : '';
    final ip = InternetAddress.tryParse(addrPart);
    if (ip != null &&
        ip.type == InternetAddressType.IPv6 &&
        ip.rawAddress.length == 16) {
      return '[${_formatCanonicalIpv6(ip.rawAddress)}$zonePart]:$normPort';
    }
    return '$cleanHost:$normPort';
  }

  static String _sanitizeForLog(String value) => value.replaceAll(
        RegExp(r'[\x00-\x1F\x7F-\x9F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]'),
        '',
      );

  /// Formats raw fingerprint bytes into lowercase colon-separated hex.
  static String formatFingerprint(Uint8List fingerprint) {
    return fingerprint
        .map((b) => b.toRadixString(16).padLeft(2, '0').toLowerCase())
        .join(':');
  }

  static String _normalizeRecord(String record) =>
      record.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// Checks if a stored record follows the modern "`type` `hex`" format.
  /// Old format records (utf8 decoded) return false and must be re-confirmed.
  static bool isRecordValid(String? record) {
    if (record == null || record.isEmpty) return false;
    return _validRecordRegex.hasMatch(record.trim());
  }

  static Future<Map<String, String>> _loadKnownHostsUnlocked() async {
    try {
      final jsonString = await StorageService.secureRead(_knownHostsKey);
      if (jsonString != null && jsonString.isNotEmpty) {
        final Map<String, dynamic> map = json.decode(jsonString);
        return map.map((k, v) => MapEntry(k, v.toString()));
      }
      return {};
    } catch (e) {
      if (e is KnownHostsUnavailable) rethrow;
      throw KnownHostsUnavailable(e);
    }
  }

  /// Loads the map of host:port -> "`type` `hex`".
  /// Throws [KnownHostsUnavailable] if storage reading fails.
  static Future<Map<String, String>> loadKnownHosts() =>
      _serialized(_loadKnownHostsUnlocked);

  static Future<void> _saveKnownHostsUnlocked(Map<String, String> hosts) async {
    try {
      final jsonString = json.encode(hosts);
      await StorageService.secureWrite(_knownHostsKey, jsonString);
    } catch (e) {
      if (e is KnownHostsUnavailable) rethrow;
      throw KnownHostsUnavailable(e);
    }
  }

  /// Saves the map of host:port -> "`type` `hex`".
  /// Throws [KnownHostsUnavailable] if storage writing fails.
  static Future<void> saveKnownHosts(Map<String, String> hosts) =>
      _serialized(() => _saveKnownHostsUnlocked(hosts));

  /// Verifies a server's host key.
  /// 1. If host is known and matches valid hex record -> returns true immediately.
  /// 2. If host is new (or has invalid old-format record) -> prompts user with "Новый сервер".
  /// 3. If host fingerprint changed -> prompts user with blocking mismatch warning.
  /// Throws [KnownHostsUnavailable] if storage cannot be read or written.
  static Future<bool> verifyHostKey({
    required String host,
    required int port,
    required String type,
    required Uint8List fingerprint,
    void Function(String message)? onLog,
    HostKeyPromptHandler? customPromptHandler,
  }) async {
    final cleanType = type.trim();
    if (!_validTypeRegex.hasMatch(cleanType) || fingerprint.length < 16) {
      onLog?.call('Отклонено: некорректный формат типа ключа или отпечатка сервера.');
      return false;
    }

    final normPort = port <= 0 ? 22 : port;
    final hexString = formatFingerprint(fingerprint);
    final record = '$cleanType $hexString';
    final normRecord = _normalizeRecord(record);
    final key = normalizeHostPortKey(host, normPort);
    final legacyKey = '${host.trim().toLowerCase()}:$normPort';
    final safeLogKey = _sanitizeForLog(key);
    final safePromptHost = _sanitizeForLog(host);

    final handler = customPromptHandler ?? promptHandler;

    // Phase 1: check known hosts under serialization lock (do NOT hold lock during UI prompt!)
    final initialCheck = await _serialized(() async {
      final known = await _loadKnownHostsUnlocked();
      final canonical = known[key];
      if (canonical != null) return canonical;
      final legacy = known[legacyKey];
      if (legacy != null && _normalizeRecord(legacy) == normRecord && key != legacyKey) {
        known.remove(legacyKey);
        known[key] = record;
        await _saveKnownHostsUnlocked(known);
      }
      return legacy;
    });

    if (initialCheck != null) {
      if (_normalizeRecord(initialCheck) == normRecord) {
        return true;
      }

      final isValidRecord = isRecordValid(initialCheck);
      if (isValidRecord) {
        // Host key mismatch! Possible MITM attack!
        onLog?.call('ВНИМАНИЕ: отпечаток сервера изменился ($safeLogKey)!');
      }

      if (handler == null) {
        return false;
      }

      final confirmed = await handler(
        HostKeyPromptData(
          host: safePromptHost,
          port: normPort,
          type: cleanType,
          fingerprintHex: hexString,
          isMismatch: isValidRecord,
          existingRecord: _sanitizeForLog(initialCheck),
        ),
      );

      if (!confirmed) {
        onLog?.call('Подключение отклонено: новый отпечаток сервера не принят.');
        return false;
      }

      // Phase 2: re-acquire lock and verify no concurrent write changed the record
      final saved = await _serialized(() async {
        final known = await _loadKnownHostsUnlocked();
        final latest = known[key] ?? known[legacyKey];
        if (latest != null &&
            latest != initialCheck &&
            _normalizeRecord(latest) != normRecord) {
          return false;
        }
        if (key != legacyKey) known.remove(legacyKey);
        known[key] = record;
        await _saveKnownHostsUnlocked(known);
        return true;
      });
      if (!saved) {
        onLog?.call('ВНИМАНИЕ: запись доверенного ключа изменилась параллельно ($safeLogKey).');
        return false;
      }
      onLog?.call('Новый отпечаток сервера принят пользователем: $cleanType $hexString');
      return true;
    }

    // New host
    if (handler == null) {
      return false;
    }

    final confirmed = await handler(
      HostKeyPromptData(
        host: safePromptHost,
        port: normPort,
        type: cleanType,
        fingerprintHex: hexString,
        isMismatch: false,
        existingRecord: null,
      ),
    );

    if (!confirmed) {
      onLog?.call('Подключение отменено пользователем (сервер не добавлен в доверенные).');
      return false;
    }

    final saved = await _serialized(() async {
      final known = await _loadKnownHostsUnlocked();
      final latest = known[key] ?? known[legacyKey];
      if (latest != null && _normalizeRecord(latest) != normRecord) {
        return false;
      }
      if (key != legacyKey) known.remove(legacyKey);
      known[key] = record;
      await _saveKnownHostsUnlocked(known);
      return true;
    });
    if (!saved) {
      onLog?.call('ВНИМАНИЕ: другой ключ уже сохранён для $safeLogKey.');
      return false;
    }
    onLog?.call('Отпечаток сервера сохранён в доверенные ($cleanType): $hexString');
    return true;
  }

  /// Removes a single host:port from known hosts
  static Future<void> forgetHost(String hostPort) async {
    final normKey = hostPort.trim().toLowerCase();
    final colonIdx = normKey.lastIndexOf(':');
    String? canonicalKey;
    if (colonIdx > 0 && colonIdx < normKey.length - 1) {
      final parsedPort = int.tryParse(normKey.substring(colonIdx + 1));
      if (parsedPort != null) {
        canonicalKey = normalizeHostPortKey(normKey.substring(0, colonIdx), parsedPort);
      }
    }
    await _serialized(() async {
      final known = await _loadKnownHostsUnlocked();
      known.remove(hostPort);
      known.remove(normKey);
      if (canonicalKey != null) {
        known.remove(canonicalKey);
      }
      await _saveKnownHostsUnlocked(known);
    });
  }

  /// Clears all stored known host fingerprints
  static Future<void> clearAll() async {
    await _serialized(() async {
      try {
        await StorageService.secureDelete(_knownHostsKey);
      } catch (e) {
        throw KnownHostsUnavailable(e);
      }
    });
  }
}
