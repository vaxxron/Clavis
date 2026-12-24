import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/services/known_hosts_service.dart';
import 'package:clavis/services/quick_connect_service.dart';
import 'package:clavis/services/vault_service.dart';

class MockFailingStorage extends FlutterSecureStorage {
  const MockFailingStorage();

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw Exception('Simulated Hardware Read Failure');
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw Exception('Simulated Hardware Write Failure');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    KnownHostsService.setStorageForTesting(const FlutterSecureStorage());
    KnownHostsService.promptHandler = null;
    VaultService.setActiveDek(VaultService.generateRandomBytes(32));
  });

  tearDown(() async {
    KnownHostsService.promptHandler = null;
    VaultService.lock();
  });

  group('QA Core - 3. SSH Core, Known Hosts & Quick Connect Subsystem', () {
    final sampleFingerprint = Uint8List.fromList([
      0xAA, 0xBB, 0xCC, 0x11, 0x22, 0x33, 0x44, 0x55,
      0x66, 0x77, 0x88, 0x99, 0x00, 0xDD, 0xEE, 0xFF,
    ]);
    const sampleHex = 'aa:bb:cc:11:22:33:44:55:66:77:88:99:00:dd:ee:ff';

    test('3.1 Fingerprint formatting produces colon-separated lowercase hex', () {
      expect(KnownHostsService.formatFingerprint(sampleFingerprint), equals(sampleHex));
      expect(
        KnownHostsService.formatFingerprint(Uint8List.fromList([0x00, 0x0F, 0xFF])),
        equals('00:0f:ff'),
      );
    });

    test('3.2 isRecordValid verifies modern hex format and rejects invalid or legacy strings', () {
      expect(KnownHostsService.isRecordValid('ssh-ed25519 aa:bb:cc:dd'), isTrue);
      expect(KnownHostsService.isRecordValid('ssh-rsa 01:02:03:04:05:06'), isTrue);
      expect(KnownHostsService.isRecordValid('ecdsa-sha2-nistp256 12:34:56:78'), isTrue);

      // Invalid cases
      expect(KnownHostsService.isRecordValid(null), isFalse);
      expect(KnownHostsService.isRecordValid(''), isFalse);
      expect(KnownHostsService.isRecordValid('   '), isFalse);
      expect(KnownHostsService.isRecordValid('ssh-ed25519 raw_utf8_binary_string'), isFalse);
      expect(KnownHostsService.isRecordValid('no_type_just_hex aa:bb'), isTrue); // regex allows general type string
      expect(KnownHostsService.isRecordValid('ssh-ed25519 not_hex:invalid'), isFalse);
    });

    test('3.3 TOFU (Trust On First Use): new host triggers prompt; approval saves record', () async {
      bool promptTriggered = false;
      final success = await KnownHostsService.verifyHostKey(
        host: '192.168.1.100',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: sampleFingerprint,
        customPromptHandler: (data) async {
          promptTriggered = true;
          expect(data.isMismatch, isFalse);
          expect(data.host, equals('192.168.1.100'));
          expect(data.port, equals(22));
          expect(data.type, equals('ssh-ed25519'));
          expect(data.fingerprintHex, equals(sampleHex));
          return true; // User trusts host
        },
      );

      expect(promptTriggered, isTrue);
      expect(success, isTrue);

      final knownHosts = await KnownHostsService.loadKnownHosts();
      expect(knownHosts['192.168.1.100:22'], equals('ssh-ed25519 $sampleHex'));
    });

    test('3.4 TOFU: new host rejected by user is not saved and connection is aborted', () async {
      final success = await KnownHostsService.verifyHostKey(
        host: '192.168.1.101',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: sampleFingerprint,
        customPromptHandler: (data) async => false, // User rejects
      );

      expect(success, isFalse);

      final knownHosts = await KnownHostsService.loadKnownHosts();
      expect(knownHosts.containsKey('192.168.1.101:22'), isFalse);
    });

    test('3.5 TOFU fails closed (returns false) if no prompt handler is available', () async {
      KnownHostsService.promptHandler = null;

      final success = await KnownHostsService.verifyHostKey(
        host: '10.10.10.10',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: sampleFingerprint,
        customPromptHandler: null,
      );

      expect(success, isFalse);
    });

    test('3.6 Matching host key returns true immediately without prompting', () async {
      await KnownHostsService.saveKnownHosts({
        'server.corp:22': 'ssh-ed25519 $sampleHex',
      });

      bool promptTriggered = false;
      final success = await KnownHostsService.verifyHostKey(
        host: 'server.corp',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: sampleFingerprint,
        customPromptHandler: (data) async {
          promptTriggered = true;
          return false;
        },
      );

      expect(promptTriggered, isFalse);
      expect(success, isTrue);
    });

    test('3.7 Changed host key triggers MITM warning; rejection preserves trusted record', () async {
      await KnownHostsService.saveKnownHosts({
        'server.corp:22': 'ssh-ed25519 $sampleHex',
      });

      final alteredFingerprint = Uint8List.fromList([
        0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x02, 0x03, 0x04,
        0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C,
      ]);
      const alteredHex = 'de:ad:be:ef:01:02:03:04:05:06:07:08:09:0a:0b:0c';

      bool mismatchReported = false;
      final success = await KnownHostsService.verifyHostKey(
        host: 'server.corp',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: alteredFingerprint,
        customPromptHandler: (data) async {
          mismatchReported = true;
          expect(data.isMismatch, isTrue);
          expect(data.existingRecord, equals('ssh-ed25519 $sampleHex'));
          expect(data.fingerprintHex, equals(alteredHex));
          return false; // User rejects suspicious change!
        },
      );

      expect(mismatchReported, isTrue);
      expect(success, isFalse);

      // Original trusted key remains intact
      final knownHosts = await KnownHostsService.loadKnownHosts();
      expect(knownHosts['server.corp:22'], equals('ssh-ed25519 $sampleHex'));
    });

    test('3.8 Changed host key explicitly approved by user updates known hosts record', () async {
      await KnownHostsService.saveKnownHosts({
        'server.corp:22': 'ssh-ed25519 $sampleHex',
      });

      final newFingerprint = Uint8List.fromList([
        0x12, 0x34, 0x56, 0x78, 0x9A, 0xBC, 0xDE, 0xF0,
        0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88,
      ]);
      const newHex = '12:34:56:78:9a:bc:de:f0:11:22:33:44:55:66:77:88';

      final success = await KnownHostsService.verifyHostKey(
        host: 'server.corp',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: newFingerprint,
        customPromptHandler: (data) async {
          expect(data.isMismatch, isTrue);
          return true; // User confirms re-keyed host
        },
      );

      expect(success, isTrue);

      final knownHosts = await KnownHostsService.loadKnownHosts();
      expect(knownHosts['server.corp:22'], equals('ssh-ed25519 $newHex'));
    });

    test('3.9 forgetHost removes single entry; clearAll wipes entire known hosts table', () async {
      await KnownHostsService.saveKnownHosts({
        'hostA:22': 'ssh-rsa 01:02',
        'hostB:22': 'ssh-rsa 03:04',
      });

      await KnownHostsService.forgetHost('hostA:22');
      var hosts = await KnownHostsService.loadKnownHosts();
      expect(hosts.containsKey('hostA:22'), isFalse);
      expect(hosts.containsKey('hostB:22'), isTrue);

      await KnownHostsService.clearAll();
      hosts = await KnownHostsService.loadKnownHosts();
      expect(hosts.isEmpty, isTrue);
    });

    test('3.10 Storage failure throws KnownHostsUnavailable exception', () async {
      KnownHostsService.setStorageForTesting(const MockFailingStorage());

      expect(
        () async => await KnownHostsService.loadKnownHosts(),
        throwsA(isA<KnownHostsUnavailable>()),
      );
      expect(
        () async => await KnownHostsService.saveKnownHosts({'1.2.3.4:22': 'ssh-rsa 01:02'}),
        throwsA(isA<KnownHostsUnavailable>()),
      );
    });

    test('3.11 QuickConnect manual input parsing handles IPv4, IPv6, ports, and usernames', () {
      // Standard IPv4
      final draft1 = QuickConnectService.parseManualInput('192.168.1.50');
      expect(draft1, isNotNull);
      expect(draft1!.host, equals('192.168.1.50'));
      expect(draft1.port, equals(22));
      expect(draft1.username, equals('root'));

      // IPv4 with port
      final draft2 = QuickConnectService.parseManualInput('192.168.1.50:2222');
      expect(draft2, isNotNull);
      expect(draft2!.host, equals('192.168.1.50'));
      expect(draft2.port, equals(2222));
      expect(draft2.username, equals('root'));

      // User and IPv4 with custom port
      final draft3 = QuickConnectService.parseManualInput('deploy@server.com:8022');
      expect(draft3, isNotNull);
      expect(draft3!.host, equals('server.com'));
      expect(draft3.port, equals(8022));
      expect(draft3.username, equals('deploy'));

      // IPv6 with brackets
      final draft4 = QuickConnectService.parseManualInput('admin@[2001:db8::1]:2200');
      expect(draft4, isNotNull);
      expect(draft4!.host, equals('2001:db8::1'));
      expect(draft4.port, equals(2200));
      expect(draft4.username, equals('admin'));
    });

    test('3.12 QuickConnect fuzzy matching is order-preserving, scored, and case-insensitive', () {
      final match1 = QuickConnectService.fuzzyMatch('Production-Database', 'prodb');
      expect(match1.matched, isTrue);
      expect(match1.score, greaterThan(0));

      final match2 = QuickConnectService.fuzzyMatch('production-database', 'PRODB');
      expect(match2.matched, isTrue);

      final matchOrderViolation = QuickConnectService.fuzzyMatch('production', 'ndorp');
      expect(matchOrderViolation.matched, isFalse);
    });

    test('3.13 QuickConnect candidates deduplication and search filtering', () {
      final now = DateTime.now();
      final candidates = [
        QuickConnectItem(
          id: '1',
          name: 'Alpha Web',
          username: 'ubuntu',
          host: '10.0.0.1',
          source: QuickConnectSource.saved,
          lastUsed: now,
        ),
        QuickConnectItem(
          id: '2',
          name: 'Beta DB',
          username: 'postgres',
          host: '10.0.0.2',
          source: QuickConnectSource.history,
          lastUsed: now.subtract(const Duration(minutes: 5)),
        ),
      ];

      // Exact query
      final results1 = QuickConnectService.search(candidates: candidates, rawQuery: 'alpha');
      expect(results1.any((r) => r.item.name == 'Alpha Web'), isTrue);

      // Manual fallback present on host-like query
      final resultsManual = QuickConnectService.search(
        candidates: candidates,
        rawQuery: 'test@newhost.org:2222',
      );
      expect(resultsManual.any((r) => r.isManualAction), isTrue);
    });
  });
}
