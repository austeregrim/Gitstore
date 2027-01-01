enum DevicePlatform { android, linux }

enum CpuArch { x86_64, arm64, arm32, x86, unknown }

class LinuxDistroInfo {
  final String distroId;
  final bool isImmutableOstree;
  final bool hasFlatpak;
  final bool hasApt;
  final bool hasDnf;
  final bool hasRpmOstree;
  final bool hasPkexec;

  const LinuxDistroInfo({
    this.distroId = 'linux',
    this.isImmutableOstree = false,
    this.hasFlatpak = false,
    this.hasApt = false,
    this.hasDnf = false,
    this.hasRpmOstree = false,
    this.hasPkexec = false,
  });
}

class PlatformInfo {
  final DevicePlatform platform;
  final CpuArch arch;
  final List<String> androidAbis;
  final LinuxDistroInfo linuxDistro;

  const PlatformInfo({
    required this.platform,
    required this.arch,
    this.androidAbis = const [],
    this.linuxDistro = const LinuxDistroInfo(),
  });

  bool get isAndroid => platform == DevicePlatform.android;
  bool get isLinux => platform == DevicePlatform.linux;

  static CpuArch parseArch(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower == 'x86_64' || lower == 'amd64' || lower == 'x64') {
      return CpuArch.x86_64;
    }
    if (lower == 'aarch64' || lower == 'arm64' || lower == 'arm64-v8a') {
      return CpuArch.arm64;
    }
    if (lower.startsWith('armv7') ||
        lower == 'arm32' ||
        lower == 'armeabi-v7a' ||
        lower == 'armhf') {
      return CpuArch.arm32;
    }
    if (lower == 'i386' || lower == 'i686' || lower == 'x86') {
      return CpuArch.x86;
    }
    return CpuArch.unknown;
  }

  String get displayLabel {
    if (isAndroid) {
      final abi = androidAbis.isNotEmpty ? androidAbis.first : arch.name;
      return 'Android ($abi)';
    }
    final immutable = linuxDistro.isImmutableOstree ? ' • OSTree' : '';
    return '${linuxDistro.distroId} (${arch.name}$immutable)';
  }
}
