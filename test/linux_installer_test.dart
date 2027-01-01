import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/core/asset_matcher.dart';
import 'package:gitstore/models/platform_info.dart';
import 'package:gitstore/services/linux_installer.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempRoot;
  late LinuxInstaller installer;
  const platform = PlatformInfo(
    platform: DevicePlatform.linux,
    arch: CpuArch.x86_64,
  );

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('gitstore_linux_test_');
    installer = LinuxInstaller(
      appsDir: Directory(p.join(tempRoot.path, 'apps')),
      binDir: Directory(p.join(tempRoot.path, 'bin')),
      applicationsDir: Directory(p.join(tempRoot.path, 'applications')),
      iconsDir: Directory(p.join(tempRoot.path, 'icons')),
    );
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('installs and uninstalls AppImage with symlink and desktop entry', () async {
    final src = File(p.join(tempRoot.path, 'Demo-x86_64.AppImage'));
    await src.writeAsBytes([0x7f, 0x45, 0x4c, 0x46, 1, 2, 3, 4]);

    final res = await installer.install(
      serverId: 's1',
      repoFullName: 'alice/Demo',
      displayName: 'Demo',
      tagName: 'v1.0.0',
      releaseId: 1,
      assetName: 'Demo-x86_64.AppImage',
      downloadedFile: src,
      format: AssetFormat.appImage,
      platform: platform,
    );

    expect(await File(res.record.linuxExecPath!).exists(), isTrue);
    expect(await Link(res.record.linuxSymlinkPath!).exists(), isTrue);
    expect(await File(res.record.linuxDesktopFile!).exists(), isTrue);
    expect(await installer.isStillInstalled(res.record), isTrue);

    await installer.uninstall(res.record);
    expect(await installer.isStillInstalled(res.record), isFalse);
    expect(await File(res.record.linuxDesktopFile!).exists(), isFalse);
    expect(await Link(res.record.linuxSymlinkPath!).exists(), isFalse);
  });

  test('rejects non-ELF raw binary', () async {
    final bad = File(p.join(tempRoot.path, 'fake.x86_64'));
    await bad.writeAsString('not an elf binary');

    expect(
      () => installer.install(
        serverId: 's1',
        repoFullName: 'alice/Fake',
        displayName: 'Fake',
        tagName: 'v1.0.0',
        releaseId: 2,
        assetName: 'fake.x86_64',
        downloadedFile: bad,
        format: AssetFormat.rawBinary,
        platform: platform,
      ),
      throwsFormatException,
    );
  });

  test('extracts .tar.gz archive and locates ELF executable', () async {
    final archive = Archive()
      ..addFile(ArchiveFile('myapp-1.0/myapp', 8, [0x7f, 0x45, 0x4c, 0x46, 0, 0, 0, 0]))
      ..addFile(ArchiveFile('myapp-1.0/README.txt', 5, 'hello'.codeUnits));
    final tarBytes = TarEncoder().encode(archive);
    final gzBytes = GZipEncoder().encode(tarBytes);

    final src = File(p.join(tempRoot.path, 'myapp-linux-x86_64.tar.gz'));
    await src.writeAsBytes(gzBytes);

    final res = await installer.install(
      serverId: 's1',
      repoFullName: 'alice/myapp',
      displayName: 'MyApp',
      tagName: 'v1.0.0',
      releaseId: 3,
      assetName: 'myapp-linux-x86_64.tar.gz',
      downloadedFile: src,
      format: AssetFormat.archive,
      platform: platform,
    );

    expect(p.basename(res.record.linuxExecPath!), 'myapp');
    expect(await File(res.record.linuxExecPath!).exists(), isTrue);
    expect(await installer.isStillInstalled(res.record), isTrue);
  });
}
