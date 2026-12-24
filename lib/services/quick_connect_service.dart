import 'dart:io';
import '../models/connection_history_entry.dart';
import '../models/ssh_host.dart';
import 'host_dedup.dart';
import 'known_hosts_service.dart';
import 'ssh_config_service.dart';
import 'storage_service.dart';

enum QuickConnectSource {
  saved,
  history,
  sshConfig,
}

extension QuickConnectSourceExt on QuickConnectSource {
  String displayLabel(String languageCode) {
    switch (this) {
      case QuickConnectSource.saved:
        return languageCode == 'en' ? 'saved' : 'сохранён';
      case QuickConnectSource.history:
        return languageCode == 'en' ? 'history' : 'история';
      case QuickConnectSource.sshConfig:
        return 'ssh config';
    }
  }
}

class QuickConnectItem {
  final String id;
  final String name;
  final String username;
  final String host;
  final int port;
  final QuickConnectSource source;
  final SshHost? savedHost;
  final DateTime? lastUsed;
  final String? privateKey;
  final String? identityFile;

  const QuickConnectItem({
    required this.id,
    required this.name,
    required this.username,
    required this.host,
    this.port = 22,
    required this.source,
    this.savedHost,
    this.lastUsed,
    this.privateKey,
    this.identityFile,
  });

  String get targetString => '$username@$host${port != 22 ? ':$port' : ''}';

  SshHost toSshHost() {
    if (savedHost != null) return savedHost!;
    final hasKey = privateKey != null && privateKey!.isNotEmpty;
    return SshHost(
      id: id,
      name: name,
      host: host,
      port: port,
      username: username,
      authType: hasKey ? SshAuthType.privateKey : SshAuthType.password,
      privateKey: privateKey,
    );
  }
}

class FuzzyMatchResult {
  final bool matched;
  final int score;
  final Set<int> nameMatchedIndices;
  final Set<int> targetMatchedIndices;

  const FuzzyMatchResult({
    required this.matched,
    required this.score,
    this.nameMatchedIndices = const {},
    this.targetMatchedIndices = const {},
  });

  static const none = FuzzyMatchResult(matched: false, score: 0);
}

class ScoredQuickConnectItem {
  final QuickConnectItem item;
  final FuzzyMatchResult match;
  final bool isManualAction;
  final String? manualRawInput;

  const ScoredQuickConnectItem({
    required this.item,
    required this.match,
    this.isManualAction = false,
    this.manualRawInput,
  });
}

class QuickConnectService {
  /// Aggregates candidates from:
  /// 1. Saved CLAVIS hosts
  /// 2. Connection history (last 50)
  /// 3. ~/.ssh/config entries
  /// Deduplicates by (user, host, port) following Step 2 rules.
  static Future<List<QuickConnectItem>> loadAllCandidates({
    List<SshHost>? cachedHosts,
    List<ConnectionHistoryEntry>? cachedHistory,
    List<SshConfigEntry>? cachedConfigEntries,
  }) async {
    final hosts = cachedHosts ?? await StorageService.loadHosts();
    final history = cachedHistory ?? await StorageService.loadConnectionHistory();
    final configEntries = cachedConfigEntries ?? await SshConfigService.loadConfigEntries();

    final historyMap = <String, DateTime>{};
    for (final h in history) {
      final key = '${h.username.trim()}@${KnownHostsService.normalizeHostPortKey(h.host, h.port)}';
      if (!historyMap.containsKey(key)) {
        historyMap[key] = h.timestamp;
      }
    }

    final candidateMap = <String, QuickConnectItem>{};

    // 1. Saved hosts (highest priority)
    for (final host in hosts) {
      final normKey = '${host.username.trim()}@${KnownHostsService.normalizeHostPortKey(host.host, host.port)}';
      final lastUsed = historyMap[normKey];
      candidateMap[normKey] = QuickConnectItem(
        id: host.id,
        name: host.name,
        username: host.username,
        host: host.host,
        port: host.port <= 0 ? 22 : host.port,
        source: QuickConnectSource.saved,
        savedHost: host,
        lastUsed: lastUsed,
      );
    }

    // 2. History entries
    for (final h in history) {
      final normKey = '${h.username.trim()}@${KnownHostsService.normalizeHostPortKey(h.host, h.port)}';
      if (!candidateMap.containsKey(normKey)) {
        candidateMap[normKey] = QuickConnectItem(
          id: h.hostId ?? 'hist_${h.username.trim()}_${KnownHostsService.normalizeHostPortKey(h.host, h.port)}',
          name: h.name != null && h.name!.isNotEmpty ? h.name! : '${h.username}@${h.host}',
          username: h.username,
          host: h.host,
          port: h.port <= 0 ? 22 : h.port,
          source: QuickConnectSource.history,
          lastUsed: h.timestamp,
        );
      }
    }

    // 3. ~/.ssh/config entries
    for (final cfg in configEntries) {
      final normKey = '${cfg.username.trim()}@${KnownHostsService.normalizeHostPortKey(cfg.hostName, cfg.port)}';
      if (!candidateMap.containsKey(normKey)) {
        candidateMap[normKey] = QuickConnectItem(
          id: 'ssh_config_${cfg.hostAlias}',
          name: cfg.hostAlias,
          username: cfg.username,
          host: cfg.hostName,
          port: cfg.port <= 0 ? 22 : cfg.port,
          source: QuickConnectSource.sshConfig,
          lastUsed: historyMap[normKey],
          privateKey: cfg.privateKey,
          identityFile: cfg.identityFile,
        );
      }
    }

    return candidateMap.values.toList();
  }

  /// Fuzzy matches [query] against [text], tracking indices for bold highlighting.
  static ({bool matched, int score, Set<int> indices}) fuzzyMatch(String text, String query) {
    if (query.isEmpty) {
      return (matched: true, score: 0, indices: <int>{});
    }

    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();

    int qIdx = 0;
    int score = 0;
    final indices = <int>{};
    int consecutive = 0;

    for (int i = 0; i < lowerText.length && qIdx < lowerQuery.length; i++) {
      if (lowerText[i] == lowerQuery[qIdx]) {
        indices.add(i);
        consecutive++;
        score += 5 + (consecutive * 3);

        // Word boundary bonus
        if (i == 0 ||
            lowerText[i - 1] == ' ' ||
            lowerText[i - 1] == '-' ||
            lowerText[i - 1] == '_' ||
            lowerText[i - 1] == '.' ||
            lowerText[i - 1] == '@' ||
            lowerText[i - 1] == ':') {
          score += 15;
        }

        qIdx++;
      } else {
        consecutive = 0;
      }
    }

    if (qIdx == lowerQuery.length) {
      return (matched: true, score: score, indices: indices);
    }
    return (matched: false, score: 0, indices: <int>{});
  }

  /// Filters and ranks candidates based on [query].
  /// Max 6 suggestions. If query is empty, returns up to 5 recently used.
  /// If manual `user@host` or `user@host:port` is typed and not matched, adds manual action.
  static List<ScoredQuickConnectItem> search({
    required List<QuickConnectItem> candidates,
    required String rawQuery,
  }) {
    final query = rawQuery.trim();

    if (query.isEmpty) {
      // Empty query: show top 5 most recently used or saved hosts
      final sorted = List<QuickConnectItem>.from(candidates);
      sorted.sort((a, b) {
        if (a.lastUsed != null && b.lastUsed != null) {
          return b.lastUsed!.compareTo(a.lastUsed!);
        }
        if (a.lastUsed != null) return -1;
        if (b.lastUsed != null) return 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      return sorted.take(5).map((item) {
        return ScoredQuickConnectItem(
          item: item,
          match: const FuzzyMatchResult(matched: true, score: 0),
        );
      }).toList();
    }

    // Non-empty query: fuzzy match
    final scoredList = <ScoredQuickConnectItem>[];

    for (final item in candidates) {
      final nameRes = fuzzyMatch(item.name, query);
      final targetRes = fuzzyMatch(item.targetString, query);

      if (nameRes.matched || targetRes.matched) {
        int totalScore = (nameRes.score > targetRes.score ? nameRes.score : targetRes.score);

        // Recency bonus
        if (item.lastUsed != null) {
          totalScore += 10;
        }

        // Source priority bonus
        if (item.source == QuickConnectSource.saved) {
          totalScore += 5;
        }

        scoredList.add(ScoredQuickConnectItem(
          item: item,
          match: FuzzyMatchResult(
            matched: true,
            score: totalScore,
            nameMatchedIndices: nameRes.indices,
            targetMatchedIndices: targetRes.indices,
          ),
        ));
      }
    }

    scoredList.sort((a, b) => b.match.score.compareTo(a.match.score));
    final result = scoredList.take(6).toList();

    // Check if manual input formatted as user@host or host should be added
    final manualDraft = parseManualInput(query);
    if (manualDraft != null) {
      final alreadyExact = result.any((s) {
        final normCandidateHost = s.item.host.trim().toLowerCase();
        final normCandidateUser = s.item.username.trim();
        final normCandidatePort = s.item.port <= 0 ? 22 : s.item.port;

        return normCandidateHost == manualDraft.host.trim().toLowerCase() &&
            normCandidateUser == manualDraft.username.trim() &&
            normCandidatePort == (manualDraft.port <= 0 ? 22 : manualDraft.port);
      });

      if (!alreadyExact) {
        final safeDisplay = query.replaceAll(
          RegExp(r'[\x00-\x1F\x7F-\x9F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]'),
          '',
        );
        result.add(ScoredQuickConnectItem(
          item: QuickConnectItem(
            id: 'manual_entry',
            name: 'Подключиться к $safeDisplay',
            username: manualDraft.username,
            host: manualDraft.host,
            port: manualDraft.port,
            source: QuickConnectSource.history,
          ),
          match: const FuzzyMatchResult(matched: true, score: -1),
          isManualAction: true,
          manualRawInput: safeDisplay,
        ));
      }
    }

    return result;
  }

  static final RegExp _unsafeDisplayChars = RegExp(
    r'[\x00-\x1F\x7F-\x9F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]',
  );
  static final RegExp _digitsOnly = RegExp(r'^\d+$');

  /// Parses manual input strings like `root@192.168.1.10:22`, `ssh://user@host:2222`, or `192.168.1.10`.
  static HostDraft? parseManualInput(String raw) {
    if (raw.length > 512) return null;
    var text = raw
        .replaceAll(RegExp(r'[\t\r\n]+'), ' ')
        .replaceAll(_unsafeDisplayChars, '')
        .trim();
    if (text.toLowerCase().startsWith('ssh ')) {
      text = text.substring(4).trim();
    } else if (text.toLowerCase().startsWith('ssh://')) {
      text = text.substring(6).trim();
    }
    if (text.isEmpty || text.startsWith('-')) return null;

    String user = 'root';
    String host = text;
    int port = 22;

    if (text.contains('@')) {
      final parts = text.split('@');
      if (parts.length != 2) return null;
      user = parts[0].trim();
      host = parts[1].trim();
      if (user.isEmpty) return null;
    }

    if (host.startsWith('[')) {
      final closeIdx = host.indexOf(']');
      if (closeIdx <= 1) return null;
      final ipv6 = host.substring(1, closeIdx);
      final parsedIp = InternetAddress.tryParse(ipv6);
      if (parsedIp == null || parsedIp.type != InternetAddressType.IPv6) {
        return null;
      }
      final remainder = host.substring(closeIdx + 1).trim();
      host = ipv6;
      if (remainder.isNotEmpty) {
        if (!remainder.startsWith(':')) return null;
        final portStr = remainder.substring(1).trim();
        if (!_digitsOnly.hasMatch(portStr)) return null;
        final parsedPort = int.tryParse(portStr);
        if (parsedPort == null || parsedPort < 1 || parsedPort > 65535) {
          return null;
        }
        port = parsedPort;
      }
    } else if (host.contains(':')) {
      final lastColon = host.lastIndexOf(':');
      if (host.indexOf(':') == lastColon) {
        final portStr = host.substring(lastColon + 1).trim();
        if (!_digitsOnly.hasMatch(portStr)) return null;
        final parsedPort = int.tryParse(portStr);
        if (parsedPort == null || parsedPort < 1 || parsedPort > 65535) {
          return null;
        }
        port = parsedPort;
        host = host.substring(0, lastColon).trim();
      } else {
        final parsedIp = InternetAddress.tryParse(host);
        if (parsedIp == null || parsedIp.type != InternetAddressType.IPv6) {
          return null;
        }
      }
    }

    if (host.isEmpty ||
        host.contains(RegExp(r'[\s/\\?#]')) ||
        user.contains(RegExp(r'\s')) ||
        host.startsWith('-')) {
      return null;
    }

    return HostDraft(
      host: host,
      username: user,
      port: port,
    );
  }
}
