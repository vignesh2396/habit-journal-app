import 'app_updater.dart';

bool isUpdaterSupportedImpl() => false;

Future<AppVersionInfo> getAppInfoImpl() async => const AppVersionInfo(
      versionName: AppUpdater.fallbackVersionName,
      versionCode: AppUpdater.fallbackVersionCode,
    );

Future<UpdateCheckResult> checkLatestReleaseImpl(String repoSlug) {
  throw UnsupportedError('In-app APK updates are only available on Android.');
}

Future<bool> canInstallPackagesImpl() async => false;

Future<void> openInstallPermissionSettingsImpl() async {}

Future<String> downloadAndVerifyApkImpl(
  ReleaseInfo release, {
  void Function(int receivedBytes, int totalBytes)? onProgress,
}) {
  throw UnsupportedError('In-app APK updates are only available on Android.');
}

Future<void> launchInstallerImpl(String apkPath) {
  throw UnsupportedError('In-app APK updates are only available on Android.');
}
