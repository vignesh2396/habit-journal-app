import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_updater.dart';

const MethodChannel _updaterChannel =
    MethodChannel('dev.local.habit_journal_app/updater');
const int _maxRedirects = 6;

bool isUpdaterSupportedImpl() => Platform.isAndroid;

Future<AppVersionInfo> getAppInfoImpl() async {
  if (!Platform.isAndroid) {
    return const AppVersionInfo(
      versionName: AppUpdater.fallbackVersionName,
      versionCode: AppUpdater.fallbackVersionCode,
    );
  }
  try {
    final map = await _updaterChannel.invokeMapMethod<String, dynamic>('getAppInfo');
    if (map == null) {
      return const AppVersionInfo(
        versionName: AppUpdater.fallbackVersionName,
        versionCode: AppUpdater.fallbackVersionCode,
      );
    }
    final abis = (map['supportedAbis'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    return AppVersionInfo(
      versionName: map['versionName'] as String? ?? AppUpdater.fallbackVersionName,
      versionCode: (map['versionCode'] as num?)?.toInt() ?? AppUpdater.fallbackVersionCode,
      supportedAbis: abis,
    );
  } catch (_) {
    return const AppVersionInfo(
      versionName: AppUpdater.fallbackVersionName,
      versionCode: AppUpdater.fallbackVersionCode,
    );
  }
}

Future<HttpClientResponse> _getWithValidatedRedirects(
  HttpClient client,
  String initialUrl, {
  Map<String, String> headers = const {},
}) async {
  var currentUrl = initialUrl;
  for (var hop = 0; hop <= _maxRedirects; hop++) {
    if (!AppUpdater.isAllowedDownloadUrl(currentUrl)) {
      throw HttpException('Blocked non-GitHub or non-HTTPS URL: $currentUrl');
    }
    final uri = Uri.parse(currentUrl);
    final req = await client.getUrl(uri);
    req.followRedirects = false;
    req.headers.set(HttpHeaders.userAgentHeader, 'habit-journal-app');
    headers.forEach((k, v) => req.headers.set(k, v));
    final res = await req.close();
    if (res.isRedirect &&
        const [301, 302, 303, 307, 308].contains(res.statusCode)) {
      final location = res.headers.value(HttpHeaders.locationHeader);
      await res.drain<void>();
      if (location == null || location.isEmpty) {
        throw const HttpException('Redirect response missing Location header.');
      }
      currentUrl = uri.resolve(location).toString();
      continue;
    }
    return res;
  }
  throw const HttpException('Too many redirects while contacting GitHub.');
}

Future<UpdateCheckResult> checkLatestReleaseImpl(String repoSlug) async {
  if (!AppUpdater.isValidRepoSlug(repoSlug)) {
    throw const FormatException('Enter repository as owner/repo.');
  }
  final current = await getAppInfoImpl();
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final res = await _getWithValidatedRedirects(
      client,
      'https://api.github.com/repos/$repoSlug/releases/latest',
      headers: const {
        HttpHeaders.acceptHeader: 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
    );
    final body = await utf8.decoder.bind(res).join();
    if (res.statusCode == 404) {
      throw HttpException(
        'No published release found for "$repoSlug". Ensure repo is public and has a Release.',
      );
    }
    if (res.statusCode != 200) {
      throw HttpException('GitHub returned HTTP ${res.statusCode}.');
    }

    final json = jsonDecode(body) as Map<String, dynamic>;
    final tagName = json['tag_name'] as String? ?? '';
    if (tagName.isEmpty) {
      throw const FormatException('Latest release is missing tag_name.');
    }

    final rawAssets = (json['assets'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final asset = AppUpdater.pickApkAsset(
      assets: rawAssets,
      supportedAbis: current.supportedAbis,
    );
    if (asset == null) {
      throw HttpException('Release $tagName does not contain an APK asset.');
    }

    final latest = ReleaseInfo(
      tagName: tagName,
      notes: (json['body'] as String? ?? '').trim(),
      htmlUrl: json['html_url'] as String? ?? '',
      assetName: asset.assetName,
      downloadUrl: asset.downloadUrl,
      sizeBytes: asset.sizeBytes,
      sha256Hex: asset.sha256Hex,
      sha256AssetUrl: asset.sha256AssetUrl,
    );
    final isNewer = AppUpdater.isNewerVersion(
      currentName: current.versionName,
      currentCode: current.versionCode,
      remoteTag: tagName,
    );
    return UpdateCheckResult(
      current: current,
      latest: latest,
      isUpdateAvailable: isNewer,
    );
  } finally {
    client.close(force: true);
  }
}

Future<bool> canInstallPackagesImpl() async {
  if (!Platform.isAndroid) return false;
  return await _updaterChannel.invokeMethod<bool>('canInstallPackages') ?? false;
}

Future<void> openInstallPermissionSettingsImpl() async {
  if (!Platform.isAndroid) return;
  await _updaterChannel.invokeMethod<void>('openInstallPermissionSettings');
}

Future<String> downloadAndVerifyApkImpl(
  ReleaseInfo release, {
  void Function(int receivedBytes, int totalBytes)? onProgress,
}) async {
  if (!Platform.isAndroid) {
    throw UnsupportedError('In-app APK updates are only available on Android.');
  }
  if (!AppUpdater.isAllowedDownloadUrl(release.downloadUrl)) {
    throw HttpException('Refusing untrusted download URL: ${release.downloadUrl}');
  }

  final cacheDir = await getTemporaryDirectory();
  final updatesDir = Directory(p.join(cacheDir.path, 'updates'));
  if (await updatesDir.exists()) {
    await updatesDir.delete(recursive: true);
  }
  await updatesDir.create(recursive: true);

  final partFile = File(p.join(updatesDir.path, 'update.apk.part'));
  final finalFile = File(p.join(updatesDir.path, 'update.apk'));

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    String? expectedSha256 = release.sha256Hex;
    if (expectedSha256 == null && release.sha256AssetUrl != null) {
      final hashRes = await _getWithValidatedRedirects(
        client,
        release.sha256AssetUrl!,
      );
      final hashBody = await utf8.decoder.bind(hashRes).join();
      if (hashRes.statusCode == 200) {
        expectedSha256 = AppUpdater.extractSha256Hex(hashBody);
      }
    }

    final res = await _getWithValidatedRedirects(client, release.downloadUrl);
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpException('APK download failed (HTTP ${res.statusCode}).');
    }

    final totalBytes =
        res.contentLength > 0 ? res.contentLength : release.sizeBytes;
    var received = 0;
    final sink = partFile.openWrite();
    try {
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, totalBytes);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    if (expectedSha256 != null) {
      final digest = await sha256.bind(partFile.openRead()).first;
      final actualHex = digest.toString().toLowerCase();
      if (actualHex != expectedSha256.toLowerCase()) {
        if (await partFile.exists()) await partFile.delete();
        throw const HttpException(
          'Downloaded APK failed SHA-256 checksum verification.',
        );
      }
    }

    await partFile.rename(finalFile.path);
    return finalFile.path;
  } catch (_) {
    if (await partFile.exists()) {
      await partFile.delete();
    }
    rethrow;
  } finally {
    client.close(force: true);
  }
}

Future<void> launchInstallerImpl(String apkPath) async {
  if (!Platform.isAndroid) return;
  await _updaterChannel.invokeMethod<void>('installApk', {'path': apkPath});
}
