import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' show Ed25519, KeyPairType, Signature, SimplePublicKey;

class UpdateInfo {
  final String version;
  final int? buildNumber;
  final String downloadUrl;
  final String changelog;
  final bool isForceUpdate;
  final DateTime releaseDate;
  final String? sha256;

  UpdateInfo({
    required this.version,
    this.buildNumber,
    required this.downloadUrl,
    required this.changelog,
    required this.isForceUpdate,
    required this.releaseDate,
    this.sha256,
  });

  factory UpdateInfo.fromJson(Map<String, dynamic> json) {
    final versionRaw = json['version'] ?? json['latest_version'];
    final urlRaw = json['download_url'] ?? json['downloadUrl'];
    final changelogRaw = json['changelog'] ?? json['release_notes'] ?? json['notes'];
    final forceRaw = json['force_update'] ?? json['is_mandatory'];
    final shaRaw = json['sha256'];
    return UpdateInfo(
      version: versionRaw is String ? versionRaw : '',
      buildNumber: int.tryParse(json['build_number']?.toString() ?? ''),
      downloadUrl: urlRaw is String ? urlRaw : '',
      changelog: changelogRaw is String ? changelogRaw : '',
      isForceUpdate: forceRaw is bool ? forceRaw : false,
      releaseDate: DateTime.tryParse(json['release_date']?.toString() ?? '') ?? DateTime.now(),
      sha256: shaRaw is String ? shaRaw : null,
    );
  }

  static int _comparePrerelease(String a, String b) {
    final aParts = a.split('.');
    final bParts = b.split('.');
    final len = aParts.length < bParts.length ? aParts.length : bParts.length;
    for (int i = 0; i < len; i++) {
      final ap = aParts[i];
      final bp = bParts[i];
      if (ap == bp) continue;
      final ai = int.tryParse(ap);
      final bi = int.tryParse(bp);
      if (ai != null && bi != null) return ai.compareTo(bi);
      if (ai != null) return -1; // Numeric identifiers have lower precedence
      if (bi != null) return 1;
      return ap.compareTo(bp);
    }
    return aParts.length.compareTo(bParts.length);
  }

  bool isNewerThan(String currentVersion) {
    String extractCore(String v) => v.split('+')[0].split('-')[0];
    String? extractPre(String v) {
      final noBuild = v.split('+')[0];
      final dash = noBuild.indexOf('-');
      return dash >= 0 ? noBuild.substring(dash + 1) : null;
    }

    int extractBuild(String v, int? explicitBuild) {
      final plus = v.indexOf('+');
      if (plus >= 0) {
        final parsed = int.tryParse(v.substring(plus + 1));
        if (parsed != null) return parsed;
      }
      return explicitBuild ?? 0;
    }

    List<int> parseParts(String v) =>
        extractCore(v).split('.').map((p) => int.tryParse(p) ?? 0).toList();

    final newParts = parseParts(version);
    final curParts = parseParts(currentVersion);
    final maxSegs = newParts.length > curParts.length ? newParts.length : curParts.length;

    for (int i = 0; i < maxSegs; i++) {
      final n = i < newParts.length ? newParts[i] : 0;
      final c = i < curParts.length ? curParts[i] : 0;
      if (n > c) return true;
      if (n < c) return false;
    }

    // SemVer 2.0.0 rule: normal release has higher precedence than pre-release [BUG-512]
    final newPre = extractPre(version);
    final curPre = extractPre(currentVersion);
    if ((newPre != null) != (curPre != null)) {
      return newPre == null;
    }
    if (newPre != null && curPre != null && newPre != curPre) {
      return _comparePrerelease(newPre, curPre) > 0;
    }

    // Compare build numbers if core and pre-release are equal
    final newBuild = extractBuild(version, buildNumber);
    final curBuild = extractBuild(currentVersion, null);
    return newBuild > curBuild;
  }
}

class UpdateService {
  // The legacy feed currently advertises a Windows executable at the root.
  // Never borrow a different platform's entry or rename an EXE to a Linux archive.
  @visibleForTesting
  static Map<String, dynamic>? platformRelease(
    Map<String, dynamic> manifest,
    String platform,
  ) {
    final wrapped = manifest['update'];
    final feed = wrapped is Map<String, dynamic> ? wrapped : manifest;
    final hasPlatformSection = const ['windows', 'linux', 'macos']
        .any((os) => manifest.containsKey(os) || feed.containsKey(os));
    final Object? selected = manifest.containsKey(platform)
        ? manifest[platform]
        : feed.containsKey(platform)
            ? feed[platform]
            : (hasPlatformSection ? null : feed);
    if (selected is! Map<String, dynamic> ||
        !(selected.containsKey('version') || selected.containsKey('latest_version'))) {
      return null;
    }
    final url = selected['download_url'] ?? selected['downloadUrl'];
    if (url is! String || !compatiblePackage(url, platform)) return null;
    return selected;
  }

  static bool compatiblePackage(String url, String platform) {
    final path = Uri.tryParse(url.trim())?.path.toLowerCase();
    if (path == null || path.isEmpty) return false;
    return switch (platform) {
      'linux' => path.endsWith('.tar.gz'),
      'macos' => path.endsWith('.dmg'),
      'windows' => path.endsWith('.exe') || p.url.extension(path).isEmpty,
      _ => false,
    };
  }

  static final UpdateService _instance = UpdateService._internal();
  factory UpdateService() => _instance;
  UpdateService._internal();

  String? _serverUrl;
  int _sourceGeneration = 0;
  int _checkSequence = 0;
  ({String path, String digest, String version})? _verifiedDownload;
  bool _installing = false;

  /// Optional pinned Ed25519 public key (base64, 32 raw bytes) for verifying
  /// detached `signature` fields in `version.json` once a release key is provisioned.
  static String pinnedEd25519PublicKeyBase64 = '';

  static const Set<String> _defaultAllowedDownloadHosts = {
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
    'raw.githubusercontent.com',
  };

  @visibleForTesting
  static Future<bool> verifyManifestSignature({
    required String manifestVersion,
    required String sha256Hex,
    required String? signatureBase64,
    String? publicKeyBase64,
  }) async {
    final keyB64 = (publicKeyBase64 ?? pinnedEd25519PublicKeyBase64).trim();
    if (keyB64.isEmpty) return true; // Enforced strictly as soon as a publisher key is configured.
    if (signatureBase64 == null || signatureBase64.trim().isEmpty) return false;
    try {
      final pubBytes = base64.decode(keyB64);
      final sigBytes = base64.decode(signatureBase64.trim());
      if (pubBytes.length != 32 || sigBytes.length != 64) return false;
      final message = utf8.encode('clavis-release-v1\n$manifestVersion\n${sha256Hex.toLowerCase()}');
      final algorithm = Ed25519();
      return await algorithm.verify(
        message,
        signature: Signature(
          sigBytes,
          publicKey: SimplePublicKey(pubBytes, type: KeyPairType.ed25519),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  void _changeSource(String? source) {
    if (_serverUrl == source) return;
    _sourceGeneration++;
    _serverUrl = source;
    _lastCheckTime = null;
    clearUpdateData();
  }

  String? get serverUrl => _serverUrl;
  String? lastCheckError;
  static const String currentAppVersion = '1.2.2+3';
  static String get currentDisplayVersion => currentAppVersion.split('+').first;

  bool _checkOnStartup = true;
  bool get checkOnStartup => _checkOnStartup;
  int _checkIntervalMinutes = 60;
  DateTime? _lastCheckTime;

  final ValueNotifier<UpdateInfo?> availableUpdateNotifier = ValueNotifier(null);
  final ValueNotifier<bool> isDownloadingNotifier = ValueNotifier(false);
  final ValueNotifier<double> downloadProgressNotifier = ValueNotifier(0);
  final ValueNotifier<String?> downloadErrorNotifier = ValueNotifier(null);

  static const int _maxManifestBytes = 1024 * 1024; // 1 MB
  static const int _maxInstallerBytes = 512 * 1024 * 1024; // 512 MB
  static final RegExp _sha256Regex = RegExp(r'^[a-fA-F0-9]{64}$');

  static bool _isLoopbackHost(String host) {
    final lower = host.toLowerCase();
    return lower == 'localhost' || lower == '127.0.0.1' || lower == '::1';
  }

  static bool _isAllowedUpdateUri(Uri? uri) {
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') return true;
    if (scheme == 'http' && _isLoopbackHost(uri.host)) return true;
    return false;
  }

  Future<Directory> _getStagingDirectory() async {
    final supportDir = await getApplicationSupportDirectory();
    final updatesDir = Directory(p.join(supportDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    return updatesDir;
  }

  Future<http.StreamedResponse> _sendSafeGet(
    http.Client client,
    Uri initialUri, {
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    var currentUri = initialUri;
    final initialIsHttps = initialUri.scheme.toLowerCase() == 'https';
    for (int hop = 0; hop <= 5; hop++) {
      if (!_isAllowedUpdateUri(currentUri)) {
        throw Exception('Download URL must use HTTPS');
      }
      if (initialIsHttps && currentUri.scheme.toLowerCase() != 'https') {
        throw Exception('Insecure HTTPS to HTTP redirect blocked');
      }
      final request = http.Request('GET', currentUri)..followRedirects = false;
      if (headers != null &&
          currentUri.origin.toLowerCase() == initialUri.origin.toLowerCase()) {
        request.headers.addAll(headers);
      }
      final response = await client.send(request).timeout(timeout);
      if (response.statusCode >= 300 && response.statusCode < 400) {
        try {
          await response.stream.drain<void>().timeout(const Duration(seconds: 5));
        } catch (_) {}
        final location = response.headers['location'];
        if (location == null || location.isEmpty) {
          throw Exception('Redirect missing Location header');
        }
        currentUri = currentUri.resolve(location);
        continue;
      }
      return response;
    }
    throw Exception('Too many HTTP redirects');
  }

  void initialize({
    required String serverUrl,
    bool checkOnStartup = true,
    int checkIntervalMinutes = 60,
  }) {
    final clean = serverUrl.trim();
    if (clean.isEmpty) {
      _changeSource(null);
      lastCheckError = null;
      return;
    }
    final uri = Uri.tryParse(clean);
    if (!_isAllowedUpdateUri(uri)) {
      debugPrint('UpdateService: Only HTTPS or localhost server URLs are allowed');
      _changeSource(null);
      lastCheckError = 'URL сервера должен использовать HTTPS (или localhost)';
      return;
    }
    final normalized = uri!.path.toLowerCase().endsWith('.json') || uri.hasQuery
        ? clean
        : (clean.endsWith('/') ? clean : '$clean/');
    _changeSource(normalized);
    _checkOnStartup = checkOnStartup;
    _checkIntervalMinutes = checkIntervalMinutes < 1 ? 1 : checkIntervalMinutes;
    lastCheckError = null;
  }

  Future<UpdateInfo?> checkForUpdate({bool force = false}) async {
    if (_serverUrl == null || _serverUrl!.isEmpty) {
      debugPrint('UpdateService: Server URL not configured');
      lastCheckError = 'Сервер обновлений не настроен';
      return null;
    }

    // Skip if checked recently unless force is true
    if (!force && _lastCheckTime != null) {
      final timeSinceLastCheck = DateTime.now().difference(_lastCheckTime!);
      if (timeSinceLastCheck.inMinutes < _checkIntervalMinutes) {
        return availableUpdateNotifier.value;
      }
    }

    final generation = _sourceGeneration;
    final checkSeq = ++_checkSequence;
    final client = http.Client();
    try {
      final Uri baseUrl;
      final parsedServer = Uri.parse(_serverUrl!);
      if (parsedServer.path.toLowerCase().endsWith('.json')) {
        baseUrl = parsedServer;
      } else if (parsedServer.path.endsWith('/')) {
        baseUrl = parsedServer.replace(path: '${parsedServer.path}version.json');
      } else {
        baseUrl = parsedServer.replace(path: '${parsedServer.path}/version.json');
      }
      // Bypass stale CDN caches (e.g. GitHub raw max-age=300) on manual checks
      final Uri url = force
          ? baseUrl.replace(
              queryParameters: {
                ...baseUrl.queryParameters,
                'ts': DateTime.now().millisecondsSinceEpoch.toString(),
              },
            )
          : baseUrl;

      final response = await _sendSafeGet(
        client,
        url,
        headers: {
          'Accept': 'application/json',
          'Cache-Control': 'no-cache',
          'User-Agent': 'Clavis/$currentDisplayVersion',
        },
        timeout: const Duration(seconds: 10),
      );

      if (response.statusCode != 200) {
        try {
          await response.stream.drain<void>().timeout(const Duration(seconds: 5));
        } catch (_) {}
        debugPrint('UpdateService: Check failed with status ${response.statusCode}');
        lastCheckError = 'Сервер вернул ошибку ${response.statusCode}';
        return null;
      }

      if (response.contentLength != null && response.contentLength! > _maxManifestBytes) {
        try {
          await response.stream.drain<void>().timeout(const Duration(seconds: 5));
        } catch (_) {}
        lastCheckError = 'Манифест обновлений превышает допустимый размер';
        return null;
      }

      final deadline = Stopwatch()..start();
      final bodyBytes = <int>[];
      await for (final chunk in response.stream.timeout(const Duration(seconds: 10))) {
        if (deadline.elapsed > const Duration(seconds: 20)) {
          throw TimeoutException('Manifest download deadline exceeded');
        }
        if (bodyBytes.length + chunk.length > _maxManifestBytes) {
          lastCheckError = 'Манифест обновлений превышает допустимый размер';
          return null;
        }
        bodyBytes.addAll(chunk);
      }

      if (generation != _sourceGeneration || checkSeq != _checkSequence) return null;
      final decoded = jsonDecode(utf8.decode(bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        lastCheckError = 'Некорректный формат манифеста обновлений';
        return null;
      }
      final json = decoded;
      final updateData = platformRelease(json, Platform.operatingSystem);

      if (updateData == null) {
        _lastCheckTime = DateTime.now();
        availableUpdateNotifier.value = null;
        final otherPlatform = const ['linux', 'windows', 'macos'].any(
          (os) => os != Platform.operatingSystem && platformRelease(json, os) != null,
        );
        lastCheckError = otherPlatform ? null : 'В манифесте нет подходящего обновления';
        return null;
      }

      final update = UpdateInfo.fromJson(updateData);
      if (pinnedEd25519PublicKeyBase64.isNotEmpty) {
        final sigRaw = updateData['signature'] ?? json['signature'];
        final sigOk = await verifyManifestSignature(
          manifestVersion: update.version,
          sha256Hex: update.sha256 ?? '',
          signatureBase64: sigRaw is String ? sigRaw : null,
        );
        if (!sigOk) {
          lastCheckError = 'Не удалось проверить цифровую подпись обновления';
          availableUpdateNotifier.value = null;
          return null;
        }
      }
      if (generation != _sourceGeneration || checkSeq != _checkSequence) return null;
      _lastCheckTime = DateTime.now();
      lastCheckError = null;

      // Store update info for access in UI
      if (update.isNewerThan(currentAppVersion)) {
        availableUpdateNotifier.value = update;
        return update;
      }

      availableUpdateNotifier.value = null;
      return null;
    } catch (e) {
      if (generation != _sourceGeneration || checkSeq != _checkSequence) return null;
      debugPrint('UpdateService: Error checking for updates: ${e.runtimeType}');
      lastCheckError = 'Не удалось проверить обновления';
      return null;
    } finally {
      client.close();
    }
  }

  Future<bool> downloadUpdate(UpdateInfo update) async {
    if (_serverUrl == null) return false;
    if (isDownloadingNotifier.value || _installing) return false;
    _verifiedDownload = null;

    final generation = _sourceGeneration;
    final client = http.Client();
    File? updateFile;
    try {
      final serverUri = Uri.parse(_serverUrl!);
      final downloadUri = serverUri.resolve(update.downloadUrl.trim());
      if (update.downloadUrl.trim().isEmpty || !_isAllowedUpdateUri(downloadUri)) {
        throw Exception('Download URL must use HTTPS');
      }
      if (serverUri.scheme.toLowerCase() == 'https' &&
          downloadUri.scheme.toLowerCase() != 'https') {
        throw Exception('Download URL must use HTTPS');
      }
      final isDefaultGitHubSource = serverUri.host.toLowerCase() == 'raw.githubusercontent.com';
      if (isDefaultGitHubSource &&
          !_defaultAllowedDownloadHosts.contains(downloadUri.host.toLowerCase())) {
        throw Exception('Untrusted update download host');
      }
      if (!compatiblePackage(update.downloadUrl, Platform.operatingSystem)) {
        throw const FormatException('Incompatible update package');
      }

      final expectedSha = update.sha256?.trim().toLowerCase() ?? '';
      if (!_sha256Regex.hasMatch(expectedSha)) {
        throw Exception('SHA-256 checksum is required for update verification');
      }

      if (!update.isNewerThan(currentAppVersion)) {
        throw StateError('Update version is not newer than current version');
      }

      isDownloadingNotifier.value = true;
      downloadErrorNotifier.value = null;
      downloadProgressNotifier.value = 0;

      final stagingDir = await _getStagingDirectory();
      var safeVersion = update.version.replaceAll(RegExp(r'[^a-zA-Z0-9\.\+\-]'), '_');
      if (safeVersion.length > 64) {
        safeVersion = safeVersion.substring(0, 64);
      }
      final versionHash = sha256.convert(utf8.encode(update.version)).toString().substring(0, 8);
      final ext = Platform.isWindows ? '.exe' : (Platform.isMacOS ? '.dmg' : '.tar.gz');
      updateFile = File(p.join(stagingDir.path, 'clavis_update_${safeVersion}_$versionHash$ext'));

      // Delete old file if exists
      if (await updateFile.exists()) {
        await updateFile.delete();
      }

      final response = await _sendSafeGet(
        client,
        downloadUri,
        timeout: const Duration(minutes: 5),
      );

      if (response.statusCode != 200) {
        throw Exception('Download failed: ${response.statusCode}');
      }

      if (response.contentLength != null && response.contentLength! > _maxInstallerBytes) {
        throw Exception('Update installer exceeds maximum allowed size');
      }

      final digestSink = _SingleDigestSink();
      final hashInput = sha256.startChunkedConversion(digestSink);
      final fileSink = updateFile.openWrite();
      final deadline = Stopwatch()..start();
      int totalWritten = 0;
      final contentLen = response.contentLength ?? 0;

      try {
        await for (final chunk in response.stream.timeout(const Duration(seconds: 60))) {
          if (generation != _sourceGeneration) {
            throw StateError('Update source changed');
          }
          if (deadline.elapsed > const Duration(minutes: 15)) {
            throw TimeoutException('Update download deadline exceeded');
          }
          totalWritten += chunk.length;
          if (totalWritten > _maxInstallerBytes) {
            throw Exception('Update installer exceeds maximum allowed size');
          }
          hashInput.add(chunk);
          fileSink.add(chunk);
          if (contentLen > 0) {
            downloadProgressNotifier.value = (totalWritten / contentLen).clamp(0.0, 0.99);
          }
        }
        await fileSink.flush();
      } catch (e) {
        await fileSink.close();
        if (await updateFile.exists()) {
          await updateFile.delete();
        }
        rethrow;
      }
      await fileSink.close();
      hashInput.close();

      if (generation != _sourceGeneration) {
        if (await updateFile.exists()) {
          await updateFile.delete();
        }
        throw StateError('Update source changed');
      }

      final computedSha256 = digestSink.value.toString().toLowerCase();
      if (computedSha256 != expectedSha) {
        if (await updateFile.exists()) {
          await updateFile.delete();
        }
        throw Exception('SHA-256 checksum mismatch: expected $expectedSha, got $computedSha256');
      }

      // Verify file exists and has size
      if (!await updateFile.exists() || await updateFile.length() == 0) {
        if (await updateFile.exists()) {
          await updateFile.delete();
        }
        throw Exception('Downloaded file is empty or missing');
      }

      if (generation != _sourceGeneration) {
        await updateFile.delete();
        throw StateError('Update source changed');
      }

      // Save update info for installer only after confirming source generation
      await _saveUpdateMetadata(update, updateFile.path);
      _verifiedDownload = (path: updateFile.path, digest: computedSha256, version: update.version);

      downloadProgressNotifier.value = 1.0;
      isDownloadingNotifier.value = false;
      return true;
    } catch (e) {
      if (updateFile != null && generation != _sourceGeneration) {
        try {
          if (await updateFile.exists()) await updateFile.delete();
        } catch (_) {}
      }
      if (generation == _sourceGeneration) {
        // Platform exceptions can contain signed URLs and local user paths.
        final message = e.toString();
        downloadErrorNotifier.value = message.contains('Download URL must use HTTPS')
            ? 'Download URL must use HTTPS'
            : message.contains('SHA-256')
                ? 'Не удалось проверить SHA-256 обновления'
                : 'Не удалось загрузить обновление';
      }
      isDownloadingNotifier.value = false;
      debugPrint('UpdateService: Download error: ${e.runtimeType}');
      return false;
    } finally {
      client.close();
    }
  }

  Future<void> installUpdate() async {
    if (_installing || isDownloadingNotifier.value) return;
    _installing = true;
    final verified = _verifiedDownload;
    final generation = _sourceGeneration;
    _verifiedDownload = null;
    try {
      if (verified == null) throw StateError('No verified download in this session');
      downloadErrorNotifier.value = null;
      final stagingDir = await _getStagingDirectory();
      final metadataFile = File(p.join(stagingDir.path, 'update_metadata.json'));

      if (!await metadataFile.exists()) {
        throw Exception('Update metadata not found');
      }

      final metadata = jsonDecode(await metadataFile.readAsString()) as Map<String, dynamic>;
      final updatePath = metadata['file_path'];
      final metaVersion = metadata['version'];

      if (updatePath is! String || updatePath != verified.path) {
        throw Exception('Update file path missing');
      }
      if (metaVersion is! String || metaVersion != verified.version) {
        throw Exception('Update version metadata mismatch');
      }

      final realDir = stagingDir.resolveSymbolicLinksSync();
      final canonicalDir = p.canonicalize(realDir);
      final rawFile = File(p.canonicalize(updatePath));
      if (FileSystemEntity.typeSync(rawFile.path, followLinks: false) != FileSystemEntityType.file) {
        throw Exception('Invalid or missing update file');
      }
      final canonicalFile = p.canonicalize(rawFile.resolveSymbolicLinksSync());
      if (!p.isWithin(canonicalDir, canonicalFile)) {
        throw Exception('Invalid update file path outside staging directory');
      }

      final expectedExt = Platform.isWindows ? '.exe' : (Platform.isMacOS ? '.dmg' : '.tar.gz');
      if (!canonicalFile.toLowerCase().endsWith(expectedExt)) {
        throw Exception('Unexpected update installer file extension');
      }
      final file = File(canonicalFile);

      // Re-verify mandatory SHA-256 integrity before installation
      final expectedSha = (metadata['sha256'] as String?)?.trim().toLowerCase() ?? '';
      if (!_sha256Regex.hasMatch(expectedSha)) {
        throw Exception('Missing SHA-256 metadata for update verification');
      }
      final digestSink = _SingleDigestSink();
      final hashInput = sha256.startChunkedConversion(digestSink);
      await for (final chunk in file.openRead()) {
        hashInput.add(chunk);
      }
      hashInput.close();
      final currentSha = digestSink.value.toString().toLowerCase();
      if (currentSha != expectedSha || currentSha != verified.digest || generation != _sourceGeneration) {
        throw Exception('Update file integrity verification failed before install');
      }

      if (Platform.isWindows) {
        try {
          await Process.start(
            canonicalFile,
            ['/VERYSILENT', '/NORESTART'],
            workingDirectory: canonicalDir,
          );
        } on ProcessException catch (pe) {
          // Only elevate on ERROR_ELEVATION_REQUIRED (740), never on AV blocks or corrupt binaries.
          if (pe.errorCode != 740) rethrow;
          // Safe UAC elevation via PowerShell Start-Process reading path from env var (no shell string interpolation)
          final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
          final psExe = '$sysRoot\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';
          final res = await Process.run(
            File(psExe).existsSync() ? psExe : 'powershell.exe',
            [
              '-NoProfile',
              '-NonInteractive',
              '-Command',
              r"Start-Process -FilePath $env:CLAVIS_UPDATE_EXE -ArgumentList '/VERYSILENT','/NORESTART' -Verb RunAs",
            ],
            environment: {'CLAVIS_UPDATE_EXE': canonicalFile},
            workingDirectory: canonicalDir,
          );
          if (res.exitCode != 0) {
            throw Exception('Запуск установщика отменён или завершился с ошибкой');
          }
        }
      } else if (Platform.isMacOS) {
        await Process.start('/usr/bin/open', [canonicalFile]);
      } else if (Platform.isLinux) {
        downloadErrorNotifier.value = 'Обновление загружено. Установите его вручную.';
      }

      // Clean up metadata after launch
      await Future.delayed(const Duration(seconds: 2));
      try {
        if (await metadataFile.exists()) {
          await metadataFile.delete();
        }
      } catch (e) {
        debugPrint('UpdateService: Cleanup warning: ${e.runtimeType}');
      }
    } catch (e) {
      downloadErrorNotifier.value = 'Установка не выполнена. Загрузите обновление заново.';
      debugPrint('UpdateService: Install error: ${e.runtimeType}');
    } finally {
      _installing = false;
    }
  }

  Future<void> _saveUpdateMetadata(UpdateInfo update, String filePath) async {
    final stagingDir = await _getStagingDirectory();
    final metadataFile = File(p.join(stagingDir.path, 'update_metadata.json'));
    final tempFile = File('${metadataFile.path}.tmp');

    final metadata = {
      'version': update.version,
      'file_path': filePath,
      'changelog': update.changelog,
      'downloaded_at': DateTime.now().toIso8601String(),
      'sha256': update.sha256,
    };

    await tempFile.writeAsString(jsonEncode(metadata), flush: true);
    await tempFile.rename(metadataFile.path);
  }

  Future<UpdateInfo?> getDownloadedUpdate() async {
    try {
      final stagingDir = await _getStagingDirectory();
      final metadataFile = File(p.join(stagingDir.path, 'update_metadata.json'));

      if (!await metadataFile.exists()) {
        return null;
      }

      final decoded = jsonDecode(await metadataFile.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final version = decoded['version'];
      final downloadedAt = decoded['downloaded_at'];
      if (version is! String || downloadedAt is! String) return null;
      final parsedDate = DateTime.tryParse(downloadedAt);
      if (parsedDate == null) return null;
      final changelog = decoded['changelog'];
      final sha256 = decoded['sha256'];
      return UpdateInfo(
        version: version,
        downloadUrl: '',
        changelog: changelog is String ? changelog : '',
        isForceUpdate: false,
        releaseDate: parsedDate,
        sha256: sha256 is String ? sha256 : null,
      );
    } catch (e) {
      return null;
    }
  }

  void clearUpdateData() {
    _verifiedDownload = null;
    availableUpdateNotifier.value = null;
    downloadProgressNotifier.value = 0;
    downloadErrorNotifier.value = null;
  }

  String? get programFilesPath {
    if (Platform.isWindows) {
      return Platform.environment['ProgramFiles'] ?? 'C:\\Program Files';
    }
    return null;
  }
}

class _SingleDigestSink implements Sink<Digest> {
  Digest? _value;
  Digest get value => _value!;

  @override
  void add(Digest data) {
    _value = data;
  }

  @override
  void close() {}
}
