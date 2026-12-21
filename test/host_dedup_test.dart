import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/models/ssh_host.dart';
import 'package:clavis/services/host_dedup.dart';

void main() {
  group('Host Deduplication tests', () {
    final existingHosts = [
      SshHost(
        id: 'h1',
        name: 'Production',
        host: '192.168.1.100',
        port: 22,
        username: 'root',
      ),
      SshHost(
        id: 'h2',
        name: 'Database',
        host: 'db.example.com',
        port: 2222,
        username: 'postgres',
      ),
    ];

    test('exact duplicate detected with trimmed & lowercased host', () {
      final draft = HostDraft(
        host: '  192.168.1.100  ',
        username: ' root ',
        port: 22,
      );
      final result = checkDuplicate(existingHosts, draft);
      expect(result.status, DuplicateCheckStatus.exact);
      expect(result.existingHost?.id, 'h1');
      expect(result.isExact, isTrue);
    });

    test('exact duplicate detected with domain case-insensitivity', () {
      final draft = HostDraft(
        host: 'DB.Example.COM',
        username: 'postgres',
        port: 2222,
      );
      final result = checkDuplicate(existingHosts, draft);
      expect(result.status, DuplicateCheckStatus.exact);
      expect(result.existingHost?.id, 'h2');
    });

    test('username is case-sensitive: root vs Root is sameAddressOtherUser', () {
      final draft = HostDraft(
        host: '192.168.1.100',
        username: 'Root',
        port: 22,
      );
      final result = checkDuplicate(existingHosts, draft);
      expect(result.status, DuplicateCheckStatus.sameAddressOtherUser);
      expect(result.existingHost?.id, 'h1');
      expect(result.isSameAddressOtherUser, isTrue);
    });

    test('same address and port with different user produces sameAddressOtherUser', () {
      final draft = HostDraft(
        host: '192.168.1.100',
        username: 'deploy',
        port: 22,
      );
      final result = checkDuplicate(existingHosts, draft);
      expect(result.status, DuplicateCheckStatus.sameAddressOtherUser);
      expect(result.existingHost?.username, 'root');
    });

    test('different port produces none', () {
      final draft = HostDraft(
        host: '192.168.1.100',
        username: 'root',
        port: 2222,
      );
      final result = checkDuplicate(existingHosts, draft);
      expect(result.status, DuplicateCheckStatus.none);
      expect(result.isNone, isTrue);
    });

    test('ignoreHostId permits saving self during edit', () {
      final draft = HostDraft(
        id: 'h1',
        host: '192.168.1.100',
        username: 'root',
        port: 22,
      );
      final result = checkDuplicate(existingHosts, draft, ignoreHostId: 'h1');
      expect(result.status, DuplicateCheckStatus.none);
    });

    test('empty or whitespace host returns none', () {
      final draft = HostDraft(
        host: '   ',
        username: 'root',
        port: 22,
      );
      final result = checkDuplicate(existingHosts, draft);
      expect(result.status, DuplicateCheckStatus.none);
    });
  });
}
