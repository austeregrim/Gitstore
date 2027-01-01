import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/core/asset_matcher.dart';
import 'package:gitstore/models/gitea_repo.dart';
import 'package:gitstore/models/platform_info.dart';

GiteaAsset _asset(String name) => GiteaAsset(
      id: name.hashCode,
      name: name,
      size: 1024,
      downloadCount: 0,
      downloadUrl: 'https://example.com/$name',
    );

void main() {
  const androidArm64 = PlatformInfo(
    platform: DevicePlatform.android,
    arch: CpuArch.arm64,
    androidAbis: ['arm64-v8a', 'armeabi-v7a'],
  );

  const androidX64 = PlatformInfo(
    platform: DevicePlatform.android,
    arch: CpuArch.x86_64,
    androidAbis: ['x86_64'],
  );

  const debianX64 = PlatformInfo(
    platform: DevicePlatform.linux,
    arch: CpuArch.x86_64,
    linuxDistro: LinuxDistroInfo(
      distroId: 'Debian GNU/Linux 13',
      hasApt: true,
      hasFlatpak: true,
      hasPkexec: true,
    ),
  );

  const bazziteX64 = PlatformInfo(
    platform: DevicePlatform.linux,
    arch: CpuArch.x86_64,
    linuxDistro: LinuxDistroInfo(
      distroId: 'Bazzite',
      isImmutableOstree: true,
      hasFlatpak: true,
      hasRpmOstree: true,
      hasPkexec: true,
    ),
  );

  const linuxArm64 = PlatformInfo(
    platform: DevicePlatform.linux,
    arch: CpuArch.arm64,
    linuxDistro: LinuxDistroInfo(distroId: 'Debian ARM64', hasApt: true),
  );

  test('CanvasUI: picks APK on Android, rejects helper zip on Linux', () {
    final assets = [
      _asset('CanvasUI-0.1.0.apk'),
      _asset('comfyui-canvasui-helper-0.1.0.zip'),
      _asset('SHA256SUMS.txt'),
    ];
    expect(matchAssets(assets, androidArm64).map((m) => m.asset.name), [
      'CanvasUI-0.1.0.apk',
    ]);
    expect(matchAssets(assets, debianX64), isEmpty);
  });

  test('OrbPals: matches APK on Android and right-arch raw binary on Linux', () {
    final assets = [
      _asset('OrbPals.apk'),
      _asset('OrbPals.arm64'),
      _asset('OrbPals.x86_64'),
    ];
    expect(matchAssets(assets, androidArm64).single.asset.name, 'OrbPals.apk');
    expect(matchAssets(assets, debianX64).single.asset.name, 'OrbPals.x86_64');
    expect(matchAssets(assets, debianX64).single.format, AssetFormat.rawBinary);
    expect(matchAssets(assets, linuxArm64).single.asset.name, 'OrbPals.arm64');
  });

  test('pioneer-expanse: ABI filtering on Android, AppImage > archive on Linux', () {
    final assets = [
      _asset('pioneer-expanse-v2026.12.30-expanse-android-arm64-v8a.apk'),
      _asset('Pioneer_Expanse-x86_64.AppImage'),
      _asset('pioneer-linux-x64-v2026.12.30-expanse.tar.gz'),
    ];
    expect(
      matchAssets(assets, androidArm64).single.asset.name,
      'pioneer-expanse-v2026.12.30-expanse-android-arm64-v8a.apk',
    );
    expect(matchAssets(assets, androidX64), isEmpty);

    final linuxMatched = matchAssets(assets, debianX64);
    expect(linuxMatched.map((m) => m.asset.name).toList(), [
      'Pioneer_Expanse-x86_64.AppImage',
      'pioneer-linux-x64-v2026.12.30-expanse.tar.gz',
    ]);
  });

  test('Simple_UI: picks AppImage on Linux, rejects macOS/Windows/skill zip', () {
    final assets = [
      _asset('SHA256SUMS.txt'),
      _asset('SimpleUI-1.0.2-linux-x86_64.AppImage'),
      _asset('SimpleUI-1.0.2-macos-arm64.dmg'),
      _asset('SimpleUI-1.0.2-windows-x86_64.exe'),
      _asset('simple-ui-layout-skill-1.0.2.zip'),
    ];
    expect(matchAssets(assets, androidArm64), isEmpty);
    final linuxMatched = matchAssets(assets, debianX64);
    expect(linuxMatched.single.asset.name, 'SimpleUI-1.0.2-linux-x86_64.AppImage');
  });

  test('Bazzite OSTree prioritizes AppImage > Flatpak > raw > archive > RPM', () {
    final assets = [
      _asset('demo-x86_64.rpm'),
      _asset('demo-linux-x86_64.tar.gz'),
      _asset('demo.x86_64'),
      _asset('demo.flatpak'),
      _asset('demo-x86_64.AppImage'),
    ];
    final ranked = matchAssets(assets, bazziteX64);
    expect(ranked.map((m) => m.format).toList(), [
      AssetFormat.appImage,
      AssetFormat.flatpak,
      AssetFormat.rawBinary,
      AssetFormat.archive,
      AssetFormat.rpm,
    ]);
    expect(ranked.last.requiresReboot, isTrue);
  });
}
