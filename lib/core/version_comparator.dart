final _leadingV = RegExp(r'^[vV]+(?=\d)');
final _numericCore = RegExp(r'^(\d+(?:\.\d+)*)(.*)$');
final _prereleaseToken = RegExp(
  r'(?:^|[-_.])(alpha|a|beta|b|rc|pre|preview|dev|snapshot|nightly)(?:[-_.]?(\d+))?(?:$|[-_.])',
  caseSensitive: false,
);

class ParsedVersion {
  final String raw;
  final List<int> numericParts;
  final bool isPrerelease;
  final int prereleaseRank;
  final int prereleaseNumber;
  final String suffix;

  const ParsedVersion({
    required this.raw,
    required this.numericParts,
    required this.isPrerelease,
    required this.prereleaseRank,
    required this.prereleaseNumber,
    required this.suffix,
  });

  static ParsedVersion? tryParse(String tag) {
    final cleaned = tag.trim().replaceFirst(_leadingV, '');
    if (cleaned.isEmpty) return null;
    final match = _numericCore.firstMatch(cleaned);
    if (match == null) return null;
    final core = match.group(1)!;
    final rest = (match.group(2) ?? '').trim();
    final parts = core
        .split('.')
        .map(int.tryParse)
        .toList();
    if (parts.any((p) => p == null)) return null;

    var isPre = false;
    var preRank = 100;
    var preNum = 0;
    final preMatch = _prereleaseToken.firstMatch(rest);
    if (preMatch != null) {
      isPre = true;
      final label = preMatch.group(1)!.toLowerCase();
      preRank = switch (label) {
        'dev' || 'nightly' || 'snapshot' => 10,
        'alpha' || 'a' => 20,
        'beta' || 'b' => 30,
        'pre' || 'preview' => 40,
        'rc' => 50,
        _ => 15,
      };
      preNum = int.tryParse(preMatch.group(2) ?? '') ?? 0;
    }

    return ParsedVersion(
      raw: tag,
      numericParts: parts.cast<int>(),
      isPrerelease: isPre,
      prereleaseRank: preRank,
      prereleaseNumber: preNum,
      suffix: rest,
    );
  }
}

/// Returns >0 if [a] > [b], <0 if [a] < [b], 0 if equal, or null if incomparable.
int? compareVersions(String a, String b) {
  final normA = a.trim().toLowerCase();
  final normB = b.trim().toLowerCase();
  if (normA == normB) return 0;

  final pa = ParsedVersion.tryParse(a);
  final pb = ParsedVersion.tryParse(b);
  if (pa == null || pb == null) return null;

  final maxLen = pa.numericParts.length > pb.numericParts.length
      ? pa.numericParts.length
      : pb.numericParts.length;
  for (var i = 0; i < maxLen; i++) {
    final va = i < pa.numericParts.length ? pa.numericParts[i] : 0;
    final vb = i < pb.numericParts.length ? pb.numericParts[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }

  // Same numeric core: stable release > prerelease.
  if (pa.isPrerelease != pb.isPrerelease) {
    return pa.isPrerelease ? -1 : 1;
  }
  if (pa.isPrerelease && pb.isPrerelease) {
    if (pa.prereleaseRank != pb.prereleaseRank) {
      return pa.prereleaseRank.compareTo(pb.prereleaseRank);
    }
    if (pa.prereleaseNumber != pb.prereleaseNumber) {
      return pa.prereleaseNumber.compareTo(pb.prereleaseNumber);
    }
  }
  return 0;
}

/// Determines whether [candidateTag] represents a newer release than [currentTag].
bool isNewerVersion(
  String candidateTag,
  String currentTag, {
  int? candidateReleaseId,
  int? currentReleaseId,
  DateTime? candidatePublishedAt,
  DateTime? currentInstalledAt,
}) {
  if (candidateReleaseId != null &&
      currentReleaseId != null &&
      currentReleaseId > 0 &&
      candidateReleaseId == currentReleaseId) {
    return false;
  }

  final cmp = compareVersions(candidateTag, currentTag);
  if (cmp != null) return cmp > 0;

  // Non-numeric / incomparable tags: fall back to release ID or publish date.
  if (candidateTag.trim() == currentTag.trim()) return false;
  if (candidatePublishedAt != null && currentInstalledAt != null) {
    return candidatePublishedAt.isAfter(currentInstalledAt);
  }
  if (candidateReleaseId != null &&
      currentReleaseId != null &&
      currentReleaseId > 0) {
    return candidateReleaseId > currentReleaseId;
  }
  return false;
}
