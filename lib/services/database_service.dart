import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/gitea_repo.dart';
import '../models/gitstore_manifest.dart';
import '../models/installed_app.dart';
import '../models/server_config.dart';

class DatabaseService {
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    if (Platform.isLinux) {
      sqfliteFfiInit();
      final supportDir = await getApplicationSupportDirectory();
      if (!await supportDir.exists()) {
        await supportDir.create(recursive: true);
      }
      final dbPath = p.join(supportDir.path, 'gitstore.db');
      return databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
    }
    final dbDir = await sqflite.getDatabasesPath();
    final dbPath = p.join(dbDir, 'gitstore.db');
    return sqflite.openDatabase(
      dbPath,
      version: 2,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE servers (
        id TEXT PRIMARY KEY,
        label TEXT NOT NULL,
        base_url TEXT NOT NULL,
        provider TEXT NOT NULL DEFAULT 'gitea',
        allow_self_signed INTEGER NOT NULL DEFAULT 0,
        owner_filter TEXT NOT NULL DEFAULT '',
        repo_filter TEXT NOT NULL DEFAULT '',
        topic_filter TEXT NOT NULL DEFAULT '',
        has_token INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE cached_repos (
        server_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        json_payload TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (server_id, full_name)
      )
    ''');
    await db.execute('''
      CREATE TABLE cached_releases (
        server_id TEXT NOT NULL,
        repo_full_name TEXT NOT NULL,
        json_payload TEXT NOT NULL,
        fetched_at TEXT NOT NULL,
        PRIMARY KEY (server_id, repo_full_name)
      )
    ''');
    await db.execute('''
      CREATE TABLE cached_manifests (
        server_id TEXT NOT NULL,
        repo_full_name TEXT NOT NULL,
        json_payload TEXT NOT NULL,
        fetched_at TEXT NOT NULL,
        PRIMARY KEY (server_id, repo_full_name)
      )
    ''');
    await db.execute('''
      CREATE TABLE installed_apps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        server_id TEXT NOT NULL,
        repo_full_name TEXT NOT NULL,
        install_method TEXT NOT NULL,
        installed_tag TEXT NOT NULL,
        installed_release_id INTEGER NOT NULL DEFAULT 0,
        installed_version_name TEXT NOT NULL,
        installed_version_code INTEGER,
        installed_asset_name TEXT NOT NULL,
        installed_asset_sha256 TEXT,
        android_package_id TEXT,
        android_cert_sha256 TEXT,
        linux_install_path TEXT,
        linux_exec_path TEXT,
        linux_desktop_file TEXT,
        linux_symlink_path TEXT,
        linux_system_package_name TEXT,
        installed_at TEXT NOT NULL,
        UNIQUE (server_id, repo_full_name)
      )
    ''');
    await db.execute('''
      CREATE TABLE app_preferences (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE http_etags (
        cache_key TEXT PRIMARY KEY,
        etag TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE servers ADD COLUMN provider TEXT NOT NULL DEFAULT 'gitea'",
      );
      await db.execute(
        "ALTER TABLE servers ADD COLUMN repo_filter TEXT NOT NULL DEFAULT ''",
      );
      await db.execute('''
        CREATE TABLE IF NOT EXISTS http_etags (
          cache_key TEXT PRIMARY KEY,
          etag TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
    }
  }

  // --- Servers ---
  Future<List<ServerConfig>> getServers() async {
    final db = await database;
    final rows = await db.query('servers', orderBy: 'created_at ASC');
    return rows.map(ServerConfig.fromMap).toList();
  }

  Future<void> upsertServer(ServerConfig server) async {
    final db = await database;
    await db.insert(
      'servers',
      server.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteServer(String serverId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('servers', where: 'id = ?', whereArgs: [serverId]);
      await txn.delete('cached_repos', where: 'server_id = ?', whereArgs: [serverId]);
      await txn.delete('cached_releases', where: 'server_id = ?', whereArgs: [serverId]);
      await txn.delete('cached_manifests', where: 'server_id = ?', whereArgs: [serverId]);
      await txn.delete('http_etags', where: 'cache_key LIKE ?', whereArgs: ['$serverId::%']);
    });
  }

  // --- Cache ---
  Future<void> replaceCachedRepos(String serverId, List<GiteaRepo> repos) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.delete('cached_repos', where: 'server_id = ?', whereArgs: [serverId]);
      for (final repo in repos) {
        await txn.insert('cached_repos', {
          'server_id': serverId,
          'full_name': repo.fullName,
          'json_payload': jsonEncode(repo.toJson()),
          'updated_at': now,
        });
      }
    });
  }

  Future<List<GiteaRepo>> getCachedRepos(String serverId) async {
    final db = await database;
    final rows = await db.query(
      'cached_repos',
      where: 'server_id = ?',
      whereArgs: [serverId],
    );
    return rows
        .map((r) => GiteaRepo.fromJson(
            jsonDecode(r['json_payload']! as String) as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveCachedReleases(
    String serverId,
    String repoFullName,
    List<GiteaRelease> releases,
  ) async {
    final db = await database;
    await db.insert(
      'cached_releases',
      {
        'server_id': serverId,
        'repo_full_name': repoFullName,
        'json_payload': jsonEncode(releases.map((r) => r.toJson()).toList()),
        'fetched_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<GiteaRelease>> getCachedReleases(
    String serverId,
    String repoFullName,
  ) async {
    final db = await database;
    final rows = await db.query(
      'cached_releases',
      where: 'server_id = ? AND repo_full_name = ?',
      whereArgs: [serverId, repoFullName],
    );
    if (rows.isEmpty) return const [];
    final decoded = jsonDecode(rows.first['json_payload']! as String);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(GiteaRelease.fromJson)
        .toList();
  }

  Future<void> saveCachedManifest(
    String serverId,
    String repoFullName,
    GitstoreManifest? manifest,
  ) async {
    final db = await database;
    if (manifest == null) {
      await db.delete(
        'cached_manifests',
        where: 'server_id = ? AND repo_full_name = ?',
        whereArgs: [serverId, repoFullName],
      );
      return;
    }
    await db.insert(
      'cached_manifests',
      {
        'server_id': serverId,
        'repo_full_name': repoFullName,
        'json_payload': jsonEncode(manifest.toJson()),
        'fetched_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<GitstoreManifest?> getCachedManifest(
    String serverId,
    String repoFullName,
  ) async {
    final db = await database;
    final rows = await db.query(
      'cached_manifests',
      where: 'server_id = ? AND repo_full_name = ?',
      whereArgs: [serverId, repoFullName],
    );
    if (rows.isEmpty) return null;
    final decoded = jsonDecode(rows.first['json_payload']! as String);
    if (decoded is! Map<String, dynamic>) return null;
    return GitstoreManifest.fromJson(decoded);
  }

  Future<void> clearCache() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('cached_repos');
      await txn.delete('cached_releases');
      await txn.delete('cached_manifests');
      await txn.delete('http_etags');
    });
  }

  // --- ETags ---
  Future<String?> getEtag(String key) async {
    final db = await database;
    final rows = await db.query(
      'http_etags',
      where: 'cache_key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['etag'] as String?;
  }

  Future<void> saveEtag(String key, String etag) async {
    final db = await database;
    await db.insert(
      'http_etags',
      {
        'cache_key': key,
        'etag': etag,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- Installed Apps ---
  Future<List<InstalledAppRecord>> getInstalledApps() async {
    final db = await database;
    final rows = await db.query('installed_apps');
    return rows.map(InstalledAppRecord.fromMap).toList();
  }

  Future<void> upsertInstalledApp(InstalledAppRecord record) async {
    final db = await database;
    final map = record.toMap()..remove('id');
    await db.insert(
      'installed_apps',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteInstalledApp(String serverId, String repoFullName) async {
    final db = await database;
    await db.delete(
      'installed_apps',
      where: 'server_id = ? AND repo_full_name = ?',
      whereArgs: [serverId, repoFullName],
    );
  }

  // --- Preferences ---
  Future<String?> getPref(String key) async {
    final db = await database;
    final rows = await db.query(
      'app_preferences',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setPref(String key, String value) async {
    final db = await database;
    await db.insert(
      'app_preferences',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
