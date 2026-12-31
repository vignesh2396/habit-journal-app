import 'package:habit_journal_app/platform/app_updater.dart';
import 'package:test/test.dart';

void main() {
  group('AppUpdater.isValidRepoSlug', () {
    test('accepts standard owner/repo slugs', () {
      expect(AppUpdater.isValidRepoSlug('alice/habit-journal'), isTrue);
      expect(AppUpdater.isValidRepoSlug(' org_1/app.v2 '), isTrue);
    });

    test('rejects invalid slugs and URLs', () {
      expect(AppUpdater.isValidRepoSlug(''), isFalse);
      expect(AppUpdater.isValidRepoSlug('only-name'), isFalse);
      expect(AppUpdater.isValidRepoSlug('a/b/c'), isFalse);
      expect(AppUpdater.isValidRepoSlug('../secret'), isFalse);
      expect(AppUpdater.isValidRepoSlug('https://github.com/a/b'), isFalse);
    });
  });

  group('AppUpdater.isNewerVersion', () {
    test('compares semantic versions properly', () {
      expect(
        AppUpdater.isNewerVersion(
          currentName: '1.0.0',
          currentCode: 1,
          remoteTag: 'v1.0.1',
        ),
        isTrue,
      );
      expect(
        AppUpdater.isNewerVersion(
          currentName: '1.2.0',
          currentCode: 5,
          remoteTag: 'v1.1.9',
        ),
        isFalse,
      );
      expect(
        AppUpdater.isNewerVersion(
          currentName: '1.0.0',
          currentCode: 1,
          remoteTag: 'v1.0.0',
        ),
        isFalse,
      );
    });

    test('compares optional build numbers on equal semver', () {
      expect(
        AppUpdater.isNewerVersion(
          currentName: '1.0.0',
          currentCode: 1,
          remoteTag: 'v1.0.0+2',
        ),
        isTrue,
      );
      expect(
        AppUpdater.isNewerVersion(
          currentName: '1.0.0',
          currentCode: 2,
          remoteTag: 'v1.0.0+2',
        ),
        isFalse,
      );
    });
  });

  group('AppUpdater.isAllowedDownloadUrl', () {
    test('allows HTTPS GitHub domains only', () {
      expect(
        AppUpdater.isAllowedDownloadUrl(
          'https://github.com/owner/repo/releases/download/v1.0.1/app.apk',
        ),
        isTrue,
      );
      expect(
        AppUpdater.isAllowedDownloadUrl(
          'https://objects.githubusercontent.com/some/path',
        ),
        isTrue,
      );
      expect(
        AppUpdater.isAllowedDownloadUrl(
          'http://github.com/owner/repo/releases/download/v1.0.1/app.apk',
        ),
        isFalse,
      );
      expect(
        AppUpdater.isAllowedDownloadUrl('https://evilgithub.com/app.apk'),
        isFalse,
      );
      expect(
        AppUpdater.isAllowedDownloadUrl('https://example.com/app.apk'),
        isFalse,
      );
    });
  });

  group('AppUpdater.pickApkAsset', () {
    const sampleHash =
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

    test('prefers matching ABI and extracts API digest', () {
      final picked = AppUpdater.pickApkAsset(
        supportedAbis: ['arm64-v8a', 'armeabi-v7a'],
        assets: [
          {
            'name': 'app-armeabi-v7a-release.apk',
            'size': 20000000,
            'browser_download_url':
                'https://github.com/o/r/releases/download/v1.0.1/app-armeabi-v7a-release.apk',
          },
          {
            'name': 'app-arm64-v8a-release.apk',
            'size': 24000000,
            'digest': 'sha256:$sampleHash',
            'browser_download_url':
                'https://github.com/o/r/releases/download/v1.0.1/app-arm64-v8a-release.apk',
          },
        ],
      );

      expect(picked, isNotNull);
      expect(picked!.assetName, 'app-arm64-v8a-release.apk');
      expect(picked.sha256Hex, sampleHash);
      expect(picked.sha256AssetUrl, isNull);
    });

    test('falls back to paired .sha256 asset and universal APK', () {
      final picked = AppUpdater.pickApkAsset(
        supportedAbis: ['x86_64'],
        assets: [
          {
            'name': 'app-arm64-v8a-release.apk',
            'size': 24000000,
            'browser_download_url':
                'https://github.com/o/r/releases/download/v1.0.1/app-arm64-v8a-release.apk',
          },
          {
            'name': 'app-release.apk',
            'size': 42000000,
            'browser_download_url':
                'https://github.com/o/r/releases/download/v1.0.1/app-release.apk',
          },
          {
            'name': 'app-release.apk.sha256',
            'size': 82,
            'browser_download_url':
                'https://github.com/o/r/releases/download/v1.0.1/app-release.apk.sha256',
          },
        ],
      );

      expect(picked, isNotNull);
      expect(picked!.assetName, 'app-release.apk');
      expect(picked.sha256Hex, isNull);
      expect(
        picked.sha256AssetUrl,
        'https://github.com/o/r/releases/download/v1.0.1/app-release.apk.sha256',
      );
    });

    test('rejects untrusted non-GitHub download URLs', () {
      final picked = AppUpdater.pickApkAsset(
        supportedAbis: ['arm64-v8a'],
        assets: [
          {
            'name': 'app-arm64-v8a-release.apk',
            'size': 24000000,
            'browser_download_url': 'https://attacker.example/app.apk',
          },
        ],
      );
      expect(picked, isNull);
    });
  });

  group('AppUpdater.extractSha256Hex', () {
    test('parses sha256sum lines and API digests', () {
      const hash =
          'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789';
      expect(AppUpdater.extractSha256Hex('sha256:${hash.toUpperCase()}'), hash);
      expect(
        AppUpdater.extractSha256Hex('$hash  app-arm64-v8a-release.apk\n'),
        hash,
      );
      expect(AppUpdater.extractSha256Hex('not-a-hash'), isNull);
    });
  });
}
