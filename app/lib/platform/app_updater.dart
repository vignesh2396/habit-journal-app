import 'app_updater_stub.dart'
    if (dart.library.io) 'app_updater_io.dart';

class AppVersionInfo {
  const AppVersionInfo({
    required this.versionName,
    required this.versionCode,
    this.supportedAbis = const [],
  });

  final String versionName;
  final int versionCode;
  final List<String> supportedAbis;

  String get displayVersion => 'v$versionName+$versionCode';
}

class ReleaseAssetMatch {
  const ReleaseAssetMatch({
    required this.assetName,
    required this.downloadUrl,
    required this.sizeBytes,
    this.sha256Hex,
    this.sha256AssetUrl,
  });

  final String assetName;
  final String downloadUrl;
  final int sizeBytes;
  final String? sha256Hex;
  final String? sha256AssetUrl;
}

class ReleaseInfo {
  const ReleaseInfo({
    required this.tagName,
    required this.notes,
    required this.htmlUrl,
    required this.assetName,
    required this.downloadUrl,
    required this.sizeBytes,
    this.sha256Hex,
    this.sha256AssetUrl,
  });

  final String tagName;
  final String notes;
  final String htmlUrl;
  final String assetName;
  final String downloadUrl;
  final int sizeBytes;
  final String? sha256Hex;
  final String? sha256AssetUrl;
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.current,
    required this.latest,
    required this.isUpdateAvailable,
  });

  final AppVersionInfo current;
  final ReleaseInfo latest;
  final bool isUpdateAvailable;
}

abstract class AppUpdater {
  static const String fallbackVersionName = '1.0.0';
  static const int fallbackVersionCode = 1;

  static final RegExp _repoSlugPattern =
      RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$');
  static final RegExp _sha256Pattern = RegExp(r'\b([a-fA-F0-9]{64})\b');

  static bool get isSupported => isUpdaterSupportedImpl();

  static Future<AppVersionInfo> getAppInfo() => getAppInfoImpl();

  static Future<UpdateCheckResult> checkLatestRelease(String repoSlug) =>
      checkLatestReleaseImpl(repoSlug.trim());

  static Future<bool> canInstallPackages() => canInstallPackagesImpl();

  static Future<void> openInstallPermissionSettings() =>
      openInstallPermissionSettingsImpl();

  static Future<String> downloadAndVerifyApk(
    ReleaseInfo release, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) =>
      downloadAndVerifyApkImpl(release, onProgress: onProgress);

  static Future<void> launchInstaller(String apkPath) =>
      launchInstallerImpl(apkPath);

  static bool isValidRepoSlug(String repo) {
    final trimmed = repo.trim();
    if (!_repoSlugPattern.hasMatch(trimmed)) return false;
    final parts = trimmed.split('/');
    return parts.length == 2 &&
        parts[0] != '.' &&
        parts[0] != '..' &&
        parts[1] != '.' &&
        parts[1] != '..';
  }

  static bool isAllowedDownloadUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'github.com' ||
        host.endsWith('.github.com') ||
        host == 'githubusercontent.com' ||
        host.endsWith('.githubusercontent.com');
  }

  static String? extractSha256Hex(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final match = _sha256Pattern.firstMatch(raw);
    return match?.group(1)?.toLowerCase();
  }

  static ({List<int> core, int? build}) parseVersion(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    int? build;
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx >= 0) {
      build = int.tryParse(cleaned.substring(plusIdx + 1).trim());
      cleaned = cleaned.substring(0, plusIdx);
    }
    // Strip pre-release suffix if present (e.g. 1.2.3-beta.1).
    final dashIdx = cleaned.indexOf('-');
    if (dashIdx >= 0) {
      cleaned = cleaned.substring(0, dashIdx);
    }
    final parts = cleaned
        .split('.')
        .map((p) => int.tryParse(p.trim()) ?? 0)
        .toList();
    while (parts.length < 3) {
      parts.add(0);
    }
    return (core: parts, build: build);
  }

  static bool isNewerVersion({
    required String currentName,
    required int currentCode,
    required String remoteTag,
  }) {
    final current = parseVersion(currentName);
    final remote = parseVersion(remoteTag);
    final maxLen = current.core.length > remote.core.length
        ? current.core.length
        : remote.core.length;
    for (var i = 0; i < maxLen; i++) {
      final c = i < current.core.length ? current.core[i] : 0;
      final r = i < remote.core.length ? remote.core[i] : 0;
      if (r > c) return true;
      if (r < c) return false;
    }
    if (remote.build != null) {
      return remote.build! > currentCode;
    }
    return false;
  }

  static ReleaseAssetMatch? pickApkAsset({
    required List<Map<String, dynamic>> assets,
    required List<String> supportedAbis,
  }) {
    final apkAssets = assets.where((a) {
      final name = (a['name'] as String? ?? '').toLowerCase();
      return name.endsWith('.apk');
    }).toList();
    if (apkAssets.isEmpty) return null;

    final releaseApks = apkAssets.where((a) {
      final name = (a['name'] as String? ?? '').toLowerCase();
      return !name.contains('debug');
    }).toList();
    final candidates = releaseApks.isNotEmpty ? releaseApks : apkAssets;

    Map<String, dynamic>? chosen;
    for (final abi in supportedAbis) {
      final needle = abi.toLowerCase();
      for (final asset in candidates) {
        final name = (asset['name'] as String? ?? '').toLowerCase();
        if (name.contains(needle)) {
          chosen = asset;
          break;
        }
      }
      if (chosen != null) break;
    }

    // Fall back to a universal APK (avoiding mismatched split-ABI APKs).
    if (chosen == null) {
      const knownAbis = ['arm64-v8a', 'armeabi-v7a', 'x86_64', 'x86'];
      for (final asset in candidates) {
        final name = (asset['name'] as String? ?? '').toLowerCase();
        final isAbiSpecific = knownAbis.any(name.contains);
        if (!isAbiSpecific) {
          chosen = asset;
          break;
        }
      }
    }
    chosen ??= candidates.first;

    final assetName = chosen['name'] as String? ?? '';
    final downloadUrl = chosen['browser_download_url'] as String? ?? '';
    if (assetName.isEmpty || !isAllowedDownloadUrl(downloadUrl)) {
      return null;
    }

    final sizeBytes = (chosen['size'] as num?)?.toInt() ?? 0;
    final apiDigest = extractSha256Hex(chosen['digest'] as String?);
    String? sha256AssetUrl;
    if (apiDigest == null) {
      final targetLower = '$assetName.sha256'.toLowerCase();
      for (final asset in assets) {
        final name = (asset['name'] as String? ?? '').toLowerCase();
        if (name == targetLower) {
          final url = asset['browser_download_url'] as String? ?? '';
          if (isAllowedDownloadUrl(url)) {
            sha256AssetUrl = url;
          }
          break;
        }
      }
    }

    return ReleaseAssetMatch(
      assetName: assetName,
      downloadUrl: downloadUrl,
      sizeBytes: sizeBytes,
      sha256Hex: apiDigest,
      sha256AssetUrl: sha256AssetUrl,
    );
  }
}
