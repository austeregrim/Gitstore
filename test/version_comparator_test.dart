import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/core/version_comparator.dart';

void main() {
  group('compareVersions', () {
    test('handles SemVer with and without v prefix', () {
      expect(compareVersions('v0.2.0', 'v0.1.0'), greaterThan(0));
      expect(compareVersions('1.2.1', '1.2.0'), greaterThan(0));
      expect(compareVersions('v1.2.1', '1.2.1'), equals(0));
      expect(compareVersions('1.0', '1.0.0'), equals(0));
      expect(compareVersions('0.9.9', '1.0.0'), lessThan(0));
    });

    test('handles CalVer with flavor suffix', () {
      expect(
        compareVersions('v2026.12.30-expanse', 'v2026.12.29-expanse'),
        greaterThan(0),
      );
      expect(
        compareVersions('v2027.01.05-expanse', 'v2026.12.30-expanse'),
        greaterThan(0),
      );
      expect(
        compareVersions('v2026.12.30-expanse', 'v2026.12.30-expanse'),
        equals(0),
      );
    });

    test('orders prereleases below stable release', () {
      expect(compareVersions('1.0.0-alpha.1', '1.0.0-beta.1'), lessThan(0));
      expect(compareVersions('1.0.0-beta.2', '1.0.0-rc.1'), lessThan(0));
      expect(compareVersions('1.0.0-rc.1', '1.0.0'), lessThan(0));
      expect(compareVersions('1.0.0', '1.0.0-rc.1'), greaterThan(0));
    });
  });

  group('isNewerVersion', () {
    test('detects newer version and skips same release id', () {
      expect(isNewerVersion('v0.2.0', 'v0.1.0'), isTrue);
      expect(isNewerVersion('v0.1.0', 'v0.2.0'), isFalse);
      expect(
        isNewerVersion(
          'nightly-new',
          'nightly-old',
          candidateReleaseId: 42,
          currentReleaseId: 42,
        ),
        isFalse,
      );
      expect(
        isNewerVersion(
          'nightly-new',
          'nightly-old',
          candidateReleaseId: 50,
          currentReleaseId: 42,
        ),
        isTrue,
      );
    });
  });
}
