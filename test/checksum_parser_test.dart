import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/core/checksum_parser.dart';
import 'package:gitstore/models/gitea_repo.dart';

void main() {
  test('findChecksumAsset prefers per-file .sha256 over SHA256SUMS.txt', () {
    final assets = [
      const GiteaAsset(id: 1, name: 'app.AppImage', size: 10, downloadCount: 0, downloadUrl: 'u1'),
      const GiteaAsset(id: 2, name: 'SHA256SUMS.txt', size: 10, downloadCount: 0, downloadUrl: 'u2'),
      const GiteaAsset(id: 3, name: 'app.AppImage.sha256', size: 10, downloadCount: 0, downloadUrl: 'u3'),
    ];
    expect(findChecksumAsset(assets, 'app.AppImage')?.name, 'app.AppImage.sha256');
    expect(
      findChecksumAsset(assets.sublist(0, 2), 'app.AppImage')?.name,
      'SHA256SUMS.txt',
    );
  });

  test('parseExpectedSha256 handles SHA256SUMS.txt and bare hash', () {
    const h1 = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    const h2 = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
    final sums = '$h1  CanvasUI-0.1.0.apk\n$h2 *./SimpleUI-1.0.2-linux-x86_64.AppImage\n';
    expect(parseExpectedSha256(sums, 'CanvasUI-0.1.0.apk'), h1);
    expect(parseExpectedSha256(sums, 'SimpleUI-1.0.2-linux-x86_64.AppImage'), h2);
    expect(parseExpectedSha256(sums, 'missing.apk'), isNull);
    expect(parseExpectedSha256('$h1\n', 'anything.apk'), h1);
  });
}
