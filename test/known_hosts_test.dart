import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clavis/services/known_hosts_service.dart';
import 'package:clavis/services/vault_service.dart';

class FailingSecureStorage extends FlutterSecureStorage {
  const FailingSecureStorage();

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
    throw Exception('Storage read hardware failure');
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
    throw Exception('Storage write hardware failure');
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw Exception('Storage delete failure');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    VaultService.setActiveDek(VaultService.generateRandomBytes(32));
    KnownHostsService.setStorageForTesting(const FlutterSecureStorage());
    KnownHostsService.promptHandler = null;
  });

  tearDown(() {
    VaultService.lock();
  });

  group('KnownHostsService Tests', () {
    final rawBytes = Uint8List.fromList([
      0x1A, 0x2B, 0x3C, 0x0F, 0xAA, 0xFF, 0x01, 0x02,
      0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A,
    ]);
    const expectedHex = '1a:2b:3c:0f:aa:ff:01:02:03:04:05:06:07:08:09:0a';

    test('formatFingerprint formats to lowercase colon-separated hex', () {
      final hex = KnownHostsService.formatFingerprint(rawBytes);
      expect(hex, expectedHex);
    });

    test('isRecordValid correctly differentiates modern hex from legacy format', () {
      expect(KnownHostsService.isRecordValid('ssh-ed25519 1a:2b:3c:0f:aa:ff'), isTrue);
      expect(KnownHostsService.isRecordValid('ssh-rsa 01:23:45:67:89:ab:cd:ef'), isTrue);

      // Legacy format (utf8 strings, garbage, empty)
      expect(KnownHostsService.isRecordValid(null), isFalse);
      expect(KnownHostsService.isRecordValid(''), isFalse);
      expect(KnownHostsService.isRecordValid('ssh-ed25519 random_raw_utf8_string'), isFalse);
      expect(KnownHostsService.isRecordValid('not_a_valid_format'), isFalse);
    });

    test('Storage failure throws KnownHostsUnavailable exception', () async {
      KnownHostsService.setStorageForTesting(const FailingSecureStorage());

      expect(
        () async => await KnownHostsService.loadKnownHosts(),
        throwsA(isA<KnownHostsUnavailable>()),
      );

      expect(
        () async => await KnownHostsService.saveKnownHosts({'1.2.3.4:22': 'ssh-rsa 00:11'}),
        throwsA(isA<KnownHostsUnavailable>()),
      );

      expect(
        () async => await KnownHostsService.clearAll(),
        throwsA(isA<KnownHostsUnavailable>()),
      );
    });

    test('New host prompts user; accepts and saves record', () async {
      bool promptCalled = false;
      final result = await KnownHostsService.verifyHostKey(
        host: '10.0.0.1',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: rawBytes,
        customPromptHandler: (data) async {
          promptCalled = true;
          expect(data.isMismatch, isFalse);
          expect(data.host, '10.0.0.1');
          expect(data.port, 22);
          expect(data.type, 'ssh-ed25519');
          expect(data.fingerprintHex, expectedHex);
          return true; // user trusts and connects
        },
      );

      expect(promptCalled, isTrue);
      expect(result, isTrue);

      final stored = await KnownHostsService.loadKnownHosts();
      expect(stored['10.0.0.1:22'], 'ssh-ed25519 $expectedHex');
    });

    test('New host prompts user; rejection does not save and returns false', () async {
      final result = await KnownHostsService.verifyHostKey(
        host: '10.0.0.2',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: rawBytes,
        customPromptHandler: (data) async {
          return false; // user cancels
        },
      );

      expect(result, isFalse);

      final stored = await KnownHostsService.loadKnownHosts();
      expect(stored.containsKey('10.0.0.2:22'), isFalse);
    });

    test('Matching trusted host returns true without prompting', () async {
      await KnownHostsService.saveKnownHosts({
        '10.0.0.3:22': 'ssh-ed25519 $expectedHex',
      });

      bool promptCalled = false;
      final result = await KnownHostsService.verifyHostKey(
        host: '10.0.0.3',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: rawBytes,
        customPromptHandler: (data) async {
          promptCalled = true;
          return false;
        },
      );

      expect(promptCalled, isFalse);
      expect(result, isTrue);
    });

    test('Host key mismatch triggers mismatch prompt; rejection preserves old key', () async {
      await KnownHostsService.saveKnownHosts({
        '10.0.0.4:22': 'ssh-ed25519 $expectedHex',
      });

      final newBytes = Uint8List.fromList([
        0x99, 0x88, 0x77, 0x66, 0x55, 0x44, 0x33, 0x22,
        0x11, 0x00, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF,
      ]);
      const newHex = '99:88:77:66:55:44:33:22:11:00:aa:bb:cc:dd:ee:ff';

      bool mismatchPromptCalled = false;
      final result = await KnownHostsService.verifyHostKey(
        host: '10.0.0.4',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: newBytes,
        customPromptHandler: (data) async {
          mismatchPromptCalled = true;
          expect(data.isMismatch, isTrue);
          expect(data.existingRecord, 'ssh-ed25519 $expectedHex');
          expect(data.fingerprintHex, newHex);
          return false; // user rejects mismatch!
        },
      );

      expect(mismatchPromptCalled, isTrue);
      expect(result, isFalse);

      // Old record remains
      final stored = await KnownHostsService.loadKnownHosts();
      expect(stored['10.0.0.4:22'], 'ssh-ed25519 $expectedHex');
    });

    test('Host key mismatch accepted by user updates the record', () async {
      await KnownHostsService.saveKnownHosts({
        '10.0.0.5:22': 'ssh-ed25519 $expectedHex',
      });

      final newBytes = Uint8List.fromList([
        0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88,
        0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00,
      ]);
      const newHex = '11:22:33:44:55:66:77:88:99:aa:bb:cc:dd:ee:ff:00';

      final result = await KnownHostsService.verifyHostKey(
        host: '10.0.0.5',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: newBytes,
        customPromptHandler: (data) async {
          expect(data.isMismatch, isTrue);
          return true; // user typed ПРИНЯТЬ and confirmed
        },
      );

      expect(result, isTrue);

      final stored = await KnownHostsService.loadKnownHosts();
      expect(stored['10.0.0.5:22'], 'ssh-ed25519 $newHex');
    });

    test('Legacy invalid record triggers re-confirmation migration', () async {
      await KnownHostsService.saveKnownHosts({
        '10.0.0.6:22': 'ssh-ed25519 legacy_unformatted_string',
      });

      bool promptCalled = false;
      final result = await KnownHostsService.verifyHostKey(
        host: '10.0.0.6',
        port: 22,
        type: 'ssh-ed25519',
        fingerprint: rawBytes,
        customPromptHandler: (data) async {
          promptCalled = true;
          expect(data.isMismatch, isFalse); // Treated as new/unverified
          return true;
        },
      );

      expect(promptCalled, isTrue);
      expect(result, isTrue);

      final stored = await KnownHostsService.loadKnownHosts();
      expect(stored['10.0.0.6:22'], 'ssh-ed25519 $expectedHex');
    });

    test('forgetHost and clearAll remove records', () async {
      await KnownHostsService.saveKnownHosts({
        '1.1.1.1:22': 'ssh-rsa 01:02',
        '2.2.2.2:22': 'ssh-rsa 03:04',
      });

      await KnownHostsService.forgetHost('1.1.1.1:22');
      var stored = await KnownHostsService.loadKnownHosts();
      expect(stored.containsKey('1.1.1.1:22'), isFalse);
      expect(stored.containsKey('2.2.2.2:22'), isTrue);

      await KnownHostsService.clearAll();
      stored = await KnownHostsService.loadKnownHosts();
      expect(stored.isEmpty, isTrue);
    });
  });
}
