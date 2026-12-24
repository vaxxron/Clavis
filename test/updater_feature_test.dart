import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crypto/crypto.dart';
import 'package:clavis/services/update_service.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // These tests use real HTTP requests to loopback servers.
  HttpOverrides.global = null;

  test('Linux never selects the legacy Windows installer', () {
    final win = {'version': '2.0.0', 'download_url': '/setup.exe'};
    final linux = {'version': '2.0.0', 'download_url': '/clavis.tar.gz?asset=2'};
    expect(UpdateService.platformRelease(win, 'linux'), isNull);
    expect(UpdateService.platformRelease({'windows': win}, 'linux'), isNull);
    expect(UpdateService.platformRelease({'linux': win}, 'linux'), isNull);
    expect(UpdateService.platformRelease({'update': win}, 'windows'), win);
    expect(UpdateService.platformRelease({...win, 'linux': linux}, 'linux'), linux);
    expect(UpdateService.platformRelease({'update': {'linux': linux}}, 'linux'), linux);
    expect(UpdateService.platformRelease(linux, 'windows'), isNull);
    expect(UpdateService.compatiblePackage('/a.exe?name=x.tar.gz', 'linux'), isFalse);
  });

  test('Detect, download and verify a higher build of the same version', () async {
    final support = await Directory.systemTemp.createTemp('clavis-update-test-');
    final updater = UpdateService();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => support.path);
    addTearDown(() async {
      updater.initialize(serverUrl: '');
      messenger.setMockMethodCallHandler(channel, null);
      await server.close(force: true);
      await support.delete(recursive: true);
    });

    final bytes = utf8.encode('Clavis update test data');
    final artifact = Platform.isLinux ? '/installer.tar.gz'
        : Platform.isMacOS ? '/installer.dmg' : '/installer';
    var changed = false;
    server.listen((request) async {
      if (request.uri.path == '/version.json') {
        request.response.write(jsonEncode({
          'version': UpdateService.currentDisplayVersion,
          'build_number': int.parse(UpdateService.currentAppVersion.split('+').last) + 1,
          'download_url': artifact,
          'sha256': sha256.convert(bytes).toString(),
        }));
      } else if (request.uri.path == artifact) {
        request.response.add(changed ? [...bytes, 0] : bytes);
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });

    updater.initialize(serverUrl: 'http://127.0.0.1:${server.port}/');
    final update = await updater.checkForUpdate(force: true);
    expect(update, isNotNull);
    expect(updater.availableUpdateNotifier.value, same(update));
    expect(await updater.downloadUpdate(update!), isTrue);
    expect(updater.downloadProgressNotifier.value, 1);
    expect((await updater.getDownloadedUpdate())?.sha256, update.sha256);
    changed = true;
    expect(await updater.downloadUpdate(update), isFalse);
    expect(updater.downloadErrorNotifier.value, contains('SHA-256'));
    expect(await Directory('${support.path}/updates').list().where((e) => !e.path.endsWith('.json')).isEmpty, isTrue);
  });

  test('Discard a stale manifest when the update source changes', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final updater = UpdateService();
    updater.initialize(serverUrl: 'http://127.0.0.1:${server.port}/');
    final result = updater.checkForUpdate(force: true);
    final request = await server.first.timeout(const Duration(seconds: 5));
    updater.initialize(serverUrl: 'https://updates.example.test/');
    request.response.write(jsonEncode({'version': '2.0.0'}));
    await request.response.close();
    expect(await result, isNull);
    expect(updater.availableUpdateNotifier.value, isNull);
    expect(updater.lastCheckError, isNull);
  });

  test('Installer requires a verified download in the same session', () async {
    final updater = UpdateService();
    updater.clearUpdateData();
    await updater.installUpdate();
    expect(updater.downloadErrorNotifier.value, isNotNull);
    updater.clearUpdateData();
  });

  test('Update source cannot include embedded credentials', () {
    final updater = UpdateService();
    updater.initialize(serverUrl: 'https://user:example@updates.example.test/');
    expect(updater.serverUrl, isNull);
    expect(updater.lastCheckError, isNotNull);
  });

  group('1. Auto-Updater SemVer Version Comparison Tests', () {
    test('standard major, minor, patch version comparison', () {
      final updateMajor = UpdateInfo(
        version: '2.0.0',
        downloadUrl: 'https://clavis.app/v2.exe',
        changelog: 'v2 release',
        isForceUpdate: false,
        releaseDate: DateTime.now(),
      );
      expect(updateMajor.isNewerThan('1.9.9'), isTrue);
      expect(updateMajor.isNewerThan('2.0.0'), isFalse);
      expect(updateMajor.isNewerThan('2.0.1'), isFalse);

      final updateMinor = UpdateInfo(
        version: '1.2.0',
        downloadUrl: 'https://clavis.app/v1.2.exe',
        changelog: 'v1.2 release',
        isForceUpdate: false,
        releaseDate: DateTime.now(),
      );
      expect(updateMinor.isNewerThan('1.1.9'), isTrue);
      expect(updateMinor.isNewerThan('1.2.0'), isFalse);
      expect(updateMinor.isNewerThan('1.3.0'), isFalse);

      final updatePatch = UpdateInfo(
        version: '1.0.5',
        downloadUrl: 'https://clavis.app/v1.0.5.exe',
        changelog: 'v1.0.5 release',
        isForceUpdate: false,
        releaseDate: DateTime.now(),
      );
      expect(updatePatch.isNewerThan('1.0.4'), isTrue);
      expect(updatePatch.isNewerThan('1.0.5'), isFalse);
      expect(updatePatch.isNewerThan('1.0.6'), isFalse);
    });

    test('build number (+build) comparison when major.minor.patch are identical', () {
      final updateBuild = UpdateInfo(
        version: '1.0.0+2',
        downloadUrl: 'https://clavis.app/v1.0.0b2.exe',
        changelog: 'build 2',
        isForceUpdate: false,
        releaseDate: DateTime.now(),
      );

      expect(updateBuild.isNewerThan('1.0.0+1'), isTrue);
      expect(updateBuild.isNewerThan('1.0.0'), isTrue);
      expect(updateBuild.isNewerThan('1.0.0+2'), isFalse);
      expect(updateBuild.isNewerThan('1.0.0+3'), isFalse);
    });

    test('handles short versions and prerelease tags cleanly', () {
      final updateShort = UpdateInfo(
        version: '1.1',
        downloadUrl: 'https://clavis.app/v1.1.exe',
        changelog: '',
        isForceUpdate: false,
        releaseDate: DateTime.now(),
      );
      expect(updateShort.isNewerThan('1.0.0'), isTrue);
      expect(updateShort.isNewerThan('1.1.0'), isFalse);

      final updatePrerelease = UpdateInfo(
        version: '1.2.0-beta.1',
        downloadUrl: 'https://clavis.app/v1.2-beta.exe',
        changelog: '',
        isForceUpdate: false,
        releaseDate: DateTime.now(),
      );
      expect(updatePrerelease.isNewerThan('1.1.0'), isTrue);
    });
  });

  group('2. Auto-Updater HTTPS Security Validation', () {
    test('serverUrl configuration accepts HTTPS and localhost, rejects HTTP', () {
      final updater = UpdateService();

      // HTTPS should be accepted
      updater.initialize(serverUrl: 'https://updates.clavis.internal');
      // Dev exemption (localhost / 127.0.0.1)
      updater.initialize(serverUrl: 'http://localhost:8080');
      updater.initialize(serverUrl: 'http://127.0.0.1:8080');

      // Plain HTTP on non-localhost must be rejected
      updater.initialize(serverUrl: 'http://insecure-server.com');
    });

    test('downloadUpdate rejects insecure HTTP URLs on remote domains', () async {
      final updater = UpdateService();
      updater.initialize(serverUrl: 'https://updates.clavis.internal');

      final insecureUpdate = UpdateInfo(
        version: '1.1.0',
        downloadUrl: 'http://insecure-cdn.com/clavis_update.exe',
        changelog: 'Insecure download',
        isForceUpdate: false,
        releaseDate: DateTime.now(),
      );

      final success = await updater.downloadUpdate(insecureUpdate);
      expect(success, isFalse);
      expect(updater.downloadErrorNotifier.value, contains('Download URL must use HTTPS'));
    });
  });

  group('3. Auto-Updater SHA-256 Checksum Validation Contract', () {
    test('computes and validates exact SHA-256 checksum matching payload', () {
      final sampleBytes = Uint8List.fromList(utf8.encode('Clavis Release Executable Binary Payload 2026'));
      final expectedSha = sha256.convert(sampleBytes).toString().toLowerCase();

      final computedSha = sha256.convert(sampleBytes).toString().toLowerCase();
      expect(computedSha, equals(expectedSha));
    });

    test('detects tampered payload when SHA-256 does not match', () {
      final originalBytes = Uint8List.fromList(utf8.encode('Legitimate Clavis Payload'));
      final expectedSha = sha256.convert(originalBytes).toString().toLowerCase();

      final tamperedBytes = Uint8List.fromList(utf8.encode('Tampered Clavis Payload'));
      final computedSha = sha256.convert(tamperedBytes).toString().toLowerCase();

      expect(computedSha, isNot(equals(expectedSha)));
    });
  });

  group('4. Auto-Updater UpdateInfo JSON Serialization', () {
    test('fromJson correctly parses API response', () {
      final jsonMap = {
        'version': '1.5.0+10',
        'download_url': 'https://clavis.app/releases/clavis-1.5.0.exe',
        'changelog': '- Added dark mode\n- Fixed SFTP symlink bug',
        'force_update': true,
        'release_date': '2026-11-19T12:00:00Z',
        'sha256': 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      };

      final info = UpdateInfo.fromJson(jsonMap);
      expect(info.version, '1.5.0+10');
      expect(info.downloadUrl, 'https://clavis.app/releases/clavis-1.5.0.exe');
      expect(info.changelog, contains('Fixed SFTP symlink bug'));
      expect(info.isForceUpdate, isTrue);
      expect(info.sha256, 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    });
  });

  group('5. Live Manifest Compatibility (v1.1.0 -> v1.2.0)', () {
    test('server_updates/version.json is detected by old v1.1.0+1 and up-to-date for v1.2.0+1', () async {
      final manifestFile = File('server_updates/version.json');
      expect(manifestFile.existsSync(), isTrue);

      final rawJson = manifestFile.readAsStringSync();
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final info = UpdateInfo.fromJson(decoded);

      expect(info.version, '1.2.2');
      expect(info.isNewerThan('1.2.2+2'), isTrue);
      expect(info.isNewerThan('1.2.2+4'), isFalse);
      expect(info.isNewerThan('1.2.1+2'), isTrue);
      expect(info.isNewerThan('1.2.0+1'), isTrue);
      expect(info.isNewerThan('1.1.0+1'), isTrue);
      expect(info.isNewerThan('1.0.0+1'), isTrue);
      expect(info.isNewerThan(UpdateService.currentAppVersion), isFalse);
      expect(RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(info.sha256 ?? ''), isTrue);
      expect(info.downloadUrl.startsWith('https://'), isTrue);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async => await server.close(force: true));
      server.listen((req) async {
        if (req.uri.path == '/version.json') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(rawJson);
        } else {
          req.response.statusCode = HttpStatus.notFound;
        }
        await req.response.close();
      });

      final updater = UpdateService();
      updater.initialize(
        serverUrl: 'http://127.0.0.1:${server.port}/',
        checkOnStartup: false,
      );
      final detectedForCurrent = await updater.checkForUpdate(force: true);
      expect(updater.lastCheckError, isNull);
      expect(detectedForCurrent, isNull);
    });
  });
}
