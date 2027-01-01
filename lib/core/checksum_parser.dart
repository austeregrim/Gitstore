import 'dart:io';

import 'package:crypto/crypto.dart';

import '../models/gitea_repo.dart';

final _sha256Line = RegExp(
  r'^\s*([a-fA-F0-9]{64})\s+\*?(.+?)\s*$',
);
final _bareSha256 = RegExp(r'^\s*([a-fA-F0-9]{64})\s*$');

/// Finds the best checksum asset in a release for [targetAssetName].
GiteaAsset? findChecksumAsset(List<GiteaAsset> assets, String targetAssetName) {
  final targetLower = targetAssetName.toLowerCase();
  // Prefer per-file checksums first.
  for (final asset in assets) {
    final lower = asset.name.toLowerCase();
    if (lower == '$targetLower.sha256' || lower == '$targetLower.sha256sum') {
      return asset;
    }
  }
  // Then collective SHA256SUMS files.
  for (final asset in assets) {
    final lower = asset.name.toLowerCase();
    if (lower == 'sha256sums.txt' ||
        lower == 'sha256sums' ||
        lower == 'checksums.txt' ||
        lower == 'sha256sum.txt') {
      return asset;
    }
  }
  return null;
}

/// Extracts the expected lowercase hex SHA-256 for [targetAssetName] from
/// checksum file text, or returns null if no entry matches.
String? parseExpectedSha256(String content, String targetAssetName) {
  final lines = content.split(RegExp(r'\r?\n'));
  final targetLower = targetAssetName.toLowerCase();

  for (final line in lines) {
    final match = _sha256Line.firstMatch(line);
    if (match != null) {
      final hash = match.group(1)!.toLowerCase();
      var fileName = match.group(2)!.trim();
      if (fileName.startsWith('./')) fileName = fileName.substring(2);
      final baseName = fileName.split('/').last.toLowerCase();
      if (baseName == targetLower || fileName.toLowerCase() == targetLower) {
        return hash;
      }
    }
  }

  // Handle single-hash per-file `.sha256` contents.
  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    final bare = _bareSha256.firstMatch(trimmed);
    if (bare != null) {
      return bare.group(1)!.toLowerCase();
    }
  }

  return null;
}

/// Streams a file from disk and returns its lowercase hex SHA-256 digest.
Future<String> computeFileSha256(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString().toLowerCase();
}
