import 'dart:async';
import 'package:clavis/services/auth_service.dart';
import 'package:clavis/services/credential_clipboard.dart';
import 'package:clavis/services/ssh_config_service.dart';
import 'package:clavis/services/storage_service.dart';
import 'package:clavis/services/vault_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _InterruptedStorage extends FlutterSecureStorage {
  String? failRead, failWrite;
  String? pauseRead;
  final resumed = Completer<void>();
  final started = Completer<void>();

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
    if (key == failRead) throw StateError('Storage offline');
    final value = await super.read(key: key);
    if (key == pauseRead) {
      started.complete();
      await resumed.future;
    }
    return value;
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
    if (key == failWrite) throw StateError('Write interrupted');
    await super.write(key: key, value: value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final auth = AuthServiceImpl.instance;
  const password = 'Example_password1';
  const hosts = 'clavis_ssh_hosts';
  const keys = 'clavis_ssh_keys';
  late _InterruptedStorage storage;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    storage = _InterruptedStorage();
    StorageService.setStorageForTesting(storage);
    StorageService.initializeVaultHooks();
    VaultService.useDirectKdfInTests = true;
    VaultService.lock();
  });

  tearDown(() {
    VaultService.lock();
    VaultService.useDirectKdfInTests = false;
    StorageService.setStorageForTesting(const FlutterSecureStorage());
  });

  for (final mode in ProfileMode.values) {
    test('Partial migration resumes with original key in $mode', () async {
      await storage.write(key: hosts, value: '[]');
      await storage.write(key: keys, value: '[]');
      storage.failWrite = keys;
      await expectLater(
        auth.migrateLegacyProfile(mode: mode, password: password),
        throwsStateError,
      );
      expect(VaultService.isUnlocked, isFalse);
      final first = await storage.read(key: hosts);
      expect(first, startsWith(VaultService.versionPrefix));
      expect(await auth.hasProfile(), isTrue);
      storage.failWrite = null;
      await expectLater(
        auth.createProfile(mode: ProfileMode.noPassword),
        throwsStateError,
      );
      final ok = mode == ProfileMode.withPassword
          ? await auth.unlock(password)
          : await auth.initNoPassword();
      expect(ok, isTrue);
      expect(await storage.read(key: hosts), first);
      expect(
        await storage.read(key: keys),
        startsWith(VaultService.versionPrefix),
      );
      expect(await StorageService.secureRead(hosts), '[]');
      expect(await StorageService.secureRead(keys), '[]');
    });
  }

  test('Profile is recoverable if saving the onboarding flag fails', () async {
    storage.failWrite = 'clavis_has_profile';
    await expectLater(
      auth.createProfile(mode: ProfileMode.withPassword, password: password),
      throwsStateError,
    );
    storage.failWrite = null;
    expect(await auth.hasProfile(), isTrue);
    expect(await auth.unlock(password), isTrue);
  });

  test('Legacy data cannot be returned by a locked vault', () async {
    await storage.write(key: hosts, value: '[]');
    await expectLater(
      StorageService.secureRead(hosts),
      throwsA(isA<VaultLockedException>()),
    );
  });

  test(
    'Interrupted legacy setup retries before the first converted row',
    () async {
      await storage.write(key: 'clavis_master_password_hash', value: 'legacy');
      await storage.write(key: hosts, value: '[]');
      storage.failWrite = 'clavis_profile_mode';
      await expectLater(
        auth.migrateLegacyProfile(mode: ProfileMode.noPassword),
        throwsStateError,
      );
      storage.failWrite = null;
      expect(await auth.initNoPassword(), isFalse);
      await auth.migrateLegacyProfile(
        mode: ProfileMode.withPassword,
        password: password,
      );
      expect(await StorageService.secureRead(hosts), '[]');
      expect(await storage.read(key: VaultService.dekStorageKey), isNull);
    },
  );

  test('Profile read errors do not look like a fresh install', () async {
    storage.failRead = 'clavis_has_profile';
    await expectLater(auth.hasProfile(), throwsStateError);
  });

  test(
    'Password removal interrupted by storage error preserves old password',
    () async {
      await auth.createProfile(
        mode: ProfileMode.withPassword,
        password: password,
      );
      await expectLater(
        auth.setPassword('different password'),
        throwsStateError,
      );
      storage.failWrite = 'clavis_profile_mode';
      expect(await auth.removePassword(password), isFalse);
      storage.failWrite = null;
      VaultService.lock();
      expect(await storage.read(key: VaultService.dekStorageKey), isNull);
      expect(await auth.initNoPassword(), isFalse);
      expect(await auth.unlock(password), isTrue);
    },
  );

  test('A delayed read cannot cross lock and unlock', () async {
    await auth.createProfile(mode: ProfileMode.noPassword);
    await StorageService.secureWrite(hosts, '[]');
    storage.pauseRead = hosts;
    final pending = StorageService.secureRead(hosts);
    await storage.started.future;
    VaultService.lock();
    storage.pauseRead = null;
    expect(await auth.initNoPassword(), isTrue);
    storage.resumed.complete();
    await expectLater(pending, throwsA(isA<VaultLockedException>()));
  });

  test(
    'A failed read cannot overwrite stored lists with an empty list',
    () async {
      await auth.createProfile(mode: ProfileMode.noPassword);
      for (final entry in {
        hosts: StorageService.deleteHost,
        keys: StorageService.deleteKey,
        'clavis_ssh_tunnels': StorageService.deleteTunnel,
        'clavis_ssh_snippets': StorageService.deleteSnippet,
      }.entries) {
        await StorageService.secureWrite(entry.key, '[]');
        final before = await storage.read(key: entry.key);
        storage.failRead = entry.key;
        await expectLater(entry.value('unused'), throwsStateError);
        storage.failRead = null;
        expect(await storage.read(key: entry.key), before);
      }
    },
  );

  test(
    'One config import deduplicates aliases with the same endpoint',
    () async {
      await auth.createProfile(mode: ProfileMode.noPassword);
      expect(
        await SshConfigService.importEntriesAsHosts(const [
          SshConfigEntry(hostAlias: 'first', hostName: 'EXAMPLE.test'),
          SshConfigEntry(hostAlias: 'second', hostName: 'example.test'),
        ]),
        1,
      );
      expect((await StorageService.loadHosts()).single.name, 'first');
    },
  );

  testWidgets(
    'Clipboard expires independently of panel and respects newer content',
    (tester) async {
      String? contents;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          contents = call.arguments['text'] as String;
        }
        if (call.method == 'Clipboard.getData') return {'text': contents};
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await CredentialClipboard.copyPassword('first');
      await tester.pump(const Duration(seconds: 30));
      expect(contents, '');
      await CredentialClipboard.copyPassword('second');
      contents = 'other';
      await tester.pump(const Duration(seconds: 30));
      expect(contents, 'other');
      await CredentialClipboard.copyPassword('last');
      VaultService.lock();
      await tester.pump();
      expect(contents, '');
    },
  );

  testWidgets('Windows expires only the current native clipboard sequence', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const channel = MethodChannel('clavis/credential_clipboard');
    final messenger = tester.binding.defaultBinaryMessenger;
    var seq = 0;
    final clears = <int>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'copy') return ++seq;
      if (call.method == 'clear') clears.add(call.arguments as int);
      return null;
    });
    try {
      await CredentialClipboard.copyPassword('one');
      await tester.pump(const Duration(seconds: 20));
      await CredentialClipboard.copyPassword('two');
      await tester.pump(const Duration(seconds: 10));
      expect(clears, isEmpty);
      await tester.pump(const Duration(seconds: 20));
      expect(clears, [2]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    }
  });
}
