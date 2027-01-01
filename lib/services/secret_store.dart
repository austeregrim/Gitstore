import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

class SecretStore {
  static const _channel = MethodChannel('com.austeregrim.gitstore/platform');

  File _linuxTokenFile() {
    final xdg = Platform.environment['XDG_CONFIG_HOME'];
    final base = (xdg != null && xdg.isNotEmpty)
        ? xdg
        : p.join(Platform.environment['HOME'] ?? '.', '.config');
    return File(p.join(base, 'gitstore', 'tokens.json'));
  }

  Future<void> saveToken(String serverId, String token) async {
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('saveSecret', {
        'key': 'token_$serverId',
        'value': token,
      });
      return;
    }
    final file = _linuxTokenFile();
    await _ensureSecureDir(file.parent);
    final data = await _readLinuxMap(file);
    data[serverId] = token;
    await file.writeAsString(jsonEncode(data), flush: true);
    await Process.run('chmod', ['600', file.path]);
  }

  Future<String?> readToken(String serverId) async {
    if (Platform.isAndroid) {
      return _channel.invokeMethod<String>('readSecret', {
        'key': 'token_$serverId',
      });
    }
    final file = _linuxTokenFile();
    final data = await _readLinuxMap(file);
    final value = data[serverId];
    return value is String && value.isNotEmpty ? value : null;
  }

  Future<void> deleteToken(String serverId) async {
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('deleteSecret', {
        'key': 'token_$serverId',
      });
      return;
    }
    final file = _linuxTokenFile();
    if (!await file.exists()) return;
    final data = await _readLinuxMap(file);
    data.remove(serverId);
    await file.writeAsString(jsonEncode(data), flush: true);
    await Process.run('chmod', ['600', file.path]);
  }

  Future<void> _ensureSecureDir(Directory dir) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    await Process.run('chmod', ['700', dir.path]);
  }

  Future<Map<String, dynamic>> _readLinuxMap(File file) async {
    if (!await file.exists()) return <String, dynamic>{};
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}
