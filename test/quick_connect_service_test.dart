import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/connection_history_entry.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/services/quick_connect_service.dart';
import 'package:clavis/services/ssh_config_service.dart';

void main() {
  group('QuickConnectService Tests', () {
    test('com finds company-server with fuzzy matching', () {
      final res = QuickConnectService.fuzzyMatch('company-server', 'com');
      expect(res.matched, isTrue);
      expect(res.indices, containsAll([0, 1, 2]));
      expect(res.score, greaterThan(0));
    });

    test('query matching is order-preserving and case-insensitive', () {
      final res = QuickConnectService.fuzzyMatch('Company-Server', 'cmp');
      expect(res.matched, isTrue);
      expect(res.indices, containsAll([0, 2, 3]));

      final noMatch = QuickConnectService.fuzzyMatch('Company-Server', 'pmc');
      expect(noMatch.matched, isFalse);
    });

    test('empty query returns up to 5 candidates sorted by recency', () {
      final now = DateTime.now();
      final candidates = List.generate(
        8,
        (i) => QuickConnectItem(
          id: 'h$i',
          name: 'Server $i',
          username: 'root',
          host: '10.0.0.$i',
          source: QuickConnectSource.saved,
          lastUsed: now.subtract(Duration(minutes: i)),
        ),
      );

      final results = QuickConnectService.search(
        candidates: candidates,
        rawQuery: '',
      );

      expect(results.length, 5);
      expect(results.first.item.name, 'Server 0');
      expect(results.last.item.name, 'Server 4');
    });

    test('search returns max 6 matching suggestions plus manual fallback when applicable', () {
      final candidates = [
        const QuickConnectItem(
          id: '1',
          name: 'company-server',
          username: 'dev',
          host: '192.168.1.50',
          source: QuickConnectSource.saved,
        ),
        const QuickConnectItem(
          id: '2',
          name: 'community-forum',
          username: 'admin',
          host: 'forum.com',
          source: QuickConnectSource.saved,
        ),
      ];

      final results = QuickConnectService.search(
        candidates: candidates,
        rawQuery: 'root@new-host.internal:2222',
      );

      expect(results.any((r) => r.isManualAction), isTrue);
      final manual = results.firstWhere((r) => r.isManualAction);
      expect(manual.item.host, 'new-host.internal');
      expect(manual.item.username, 'root');
      expect(manual.item.port, 2222);
    });

    test('loadAllCandidates deduplicates across saved, history, and sshConfig', () async {
      final saved = [
        SshHost(
          id: 's1',
          name: 'Saved Web',
          host: '192.168.1.10',
          username: 'root',
          port: 22,
        ),
      ];

      final history = [
        ConnectionHistoryEntry(
          hostId: 's1',
          host: '192.168.1.10',
          username: 'root',
          port: 22,
          timestamp: DateTime.now(),
        ),
        ConnectionHistoryEntry(
          host: '10.0.0.1',
          username: 'ubuntu',
          port: 22,
          timestamp: DateTime.now(),
        ),
      ];

      final sshConfig = [
        const SshConfigEntry(
          hostAlias: 'web',
          hostName: '192.168.1.10',
          username: 'root',
          port: 22,
        ),
        const SshConfigEntry(
          hostAlias: 'db-cfg',
          hostName: '172.16.0.2',
          username: 'postgres',
          port: 5432,
        ),
      ];

      final candidates = await QuickConnectService.loadAllCandidates(
        cachedHosts: saved,
        cachedHistory: history,
        cachedConfigEntries: sshConfig,
      );

      // Should have 3 unique items:
      // 1. 192.168.1.10 (saved)
      // 2. 10.0.0.1 (history)
      // 3. 172.16.0.2 (sshConfig)
      expect(candidates.length, 3);
      final web = candidates.firstWhere((c) => c.host == '192.168.1.10');
      expect(web.source, QuickConnectSource.saved);
    });
  });
}
