import 'dart:io';

import 'package:flutter/services.dart';

import '../models/platform_info.dart';

class PlatformDetector {
  static const _channel = MethodChannel('com.austeregrim.gitstore/platform');

  Future<PlatformInfo> detect() async {
    if (Platform.isAndroid) {
      List<String> abis = const [];
      try {
        final raw = await _channel.invokeListMethod<String>('getDeviceAbis');
        if (raw != null) abis = raw;
      } catch (_) {}
      final arch = abis.isNotEmpty
          ? PlatformInfo.parseArch(abis.first)
          : CpuArch.arm64;
      return PlatformInfo(
        platform: DevicePlatform.android,
        arch: arch,
        androidAbis: abis,
      );
    }

    // Linux detection.
    var rawArch = 'x86_64';
    try {
      final res = await Process.run('uname', ['-m']);
      if (res.exitCode == 0) {
        rawArch = (res.stdout as String).trim();
      }
    } catch (_) {}

    var distroId = 'linux';
    try {
      final osRelease = File('/etc/os-release');
      if (await osRelease.exists()) {
        final lines = await osRelease.readAsLines();
        for (final line in lines) {
          if (line.startsWith('PRETTY_NAME=')) {
            distroId = line.substring(12).replaceAll('"', '').trim();
            break;
          }
          if (line.startsWith('ID=')) {
            distroId = line.substring(3).replaceAll('"', '').trim();
          }
        }
      }
    } catch (_) {}

    final isOstree = await File('/run/ostree-booted').exists();
    final hasFlatpak = await _hasCommand('flatpak');
    final hasApt = await _hasCommand('apt-get') && await _hasCommand('dpkg-deb');
    final hasDnf = await _hasCommand('dnf');
    final hasRpmOstree = await _hasCommand('rpm-ostree');
    final hasPkexec = await _hasCommand('pkexec');

    return PlatformInfo(
      platform: DevicePlatform.linux,
      arch: PlatformInfo.parseArch(rawArch),
      linuxDistro: LinuxDistroInfo(
        distroId: distroId,
        isImmutableOstree: isOstree,
        hasFlatpak: hasFlatpak,
        hasApt: hasApt,
        hasDnf: hasDnf,
        hasRpmOstree: hasRpmOstree,
        hasPkexec: hasPkexec,
      ),
    );
  }

  Future<bool> _hasCommand(String cmd) async {
    try {
      final res = await Process.run('which', [cmd]);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}
