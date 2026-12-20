import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

enum LocalSyncStatus {
  savedLocally,
  pendingSynchronization,
  syncedRemote,
  failedRetryPending,
}

extension LocalSyncStatusLabel on LocalSyncStatus {
  String get label {
    switch (this) {
      case LocalSyncStatus.savedLocally:
        return 'Saved locally';
      case LocalSyncStatus.pendingSynchronization:
        return 'Pending synchronization';
      case LocalSyncStatus.syncedRemote:
        return 'Synced';
      case LocalSyncStatus.failedRetryPending:
        return 'Failed / retry pending';
    }
  }
}

class LocalSavedProject {
  final String id;
  final String name;
  final int schemaVersion;
  final String solverVersion;
  final String jsonPayload;
  final int updatedAtMs;
  final LocalSyncStatus syncStatus;

  const LocalSavedProject({
    required this.id,
    required this.name,
    required this.schemaVersion,
    required this.solverVersion,
    required this.jsonPayload,
    required this.updatedAtMs,
    this.syncStatus = LocalSyncStatus.savedLocally,
  });

  factory LocalSavedProject.fromMap(Map<String, dynamic> m) {
    final statusName = m['sync_status'] as String? ?? LocalSyncStatus.savedLocally.name;
    final status = LocalSyncStatus.values.firstWhere(
      (v) => v.name == statusName,
      orElse: () => LocalSyncStatus.savedLocally,
    );
    return LocalSavedProject(
      id: m['id'] as String,
      name: m['name'] as String,
      schemaVersion: (m['schema_version'] as num?)?.toInt() ?? 3,
      solverVersion: (m['solver_version'] as String?) ?? '3.0.0',
      jsonPayload: m['json_payload'] as String,
      updatedAtMs: (m['updated_at'] as num?)?.toInt() ?? 0,
      syncStatus: status,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'schema_version': schemaVersion,
        'solver_version': solverVersion,
        'json_payload': jsonPayload,
        'updated_at': updatedAtMs,
        'sync_status': syncStatus.name,
      };
}

class LocalTouchstoneRecord {
  final String id;
  final String name;
  final String format;
  final String content;
  final int createdAtMs;

  const LocalTouchstoneRecord({
    required this.id,
    required this.name,
    required this.format,
    required this.content,
    required this.createdAtMs,
  });

  factory LocalTouchstoneRecord.fromMap(Map<String, dynamic> m) =>
      LocalTouchstoneRecord(
        id: m['id'] as String,
        name: m['name'] as String,
        format: (m['format'] as String?) ?? 's1p',
        content: m['content'] as String,
        createdAtMs: (m['created_at'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'format': format,
        'content': content,
        'created_at': createdAtMs,
      };
}

/// Durable local storage service backed by SQLite (`sqflite` on Android/iOS,
/// IndexedDB-backed `sqlite3.wasm` via `sqflite_common_ffi_web` on Web, and
/// FFI/SharedPreferences fallback on headless test hosts).
///
/// Strictly separates offline personal records from institutional remote sync.
class LocalDatabaseService {
  LocalDatabaseService._();
  static final LocalDatabaseService instance = LocalDatabaseService._();

  static const String _dbName = 'smith_chart_local_v3.db';
  static const int _schemaVersion = 1;
  static const String _fallbackProjectsKey = 'local_db_projects_backup_v1';
  static const String _fallbackTouchstoneKey = 'local_db_touchstone_backup_v1';

  Database? _db;
  bool _usingMemoryOrPrefsFallback = false;
  bool _initialized = false;

  bool get isSqliteActive => _db != null && !_usingMemoryOrPrefsFallback;

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    try {
      if (kIsWeb) {
        databaseFactory = databaseFactoryFfiWeb;
        _db = await openDatabase(
          _dbName,
          version: _schemaVersion,
          onCreate: _onCreate,
        );
      } else if (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS) {
        final dbRoot = await getDatabasesPath();
        final dbPath = p.join(dbRoot, _dbName);
        _db = await openDatabase(
          dbPath,
          version: _schemaVersion,
          onCreate: _onCreate,
        );
      } else {
        // Headless desktop / VM unit tests fall back cleanly to SharedPreferences
        // unless SQLite native bindings are present on Android/iOS/macOS or Web.
        _usingMemoryOrPrefsFallback = true;
      }
      _usingMemoryOrPrefsFallback = false;
    } catch (e) {
      // Fallback cleanly to SharedPreferences store in restricted test environments.
      _usingMemoryOrPrefsFallback = true;
      debugPrint('LocalDatabaseService SQLite fallback active: $e');
    }
    _initialized = true;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS saved_projects (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        schema_version INTEGER NOT NULL,
        solver_version TEXT NOT NULL,
        json_payload TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        sync_status TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS s1p_s2p_cache (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        format TEXT NOT NULL,
        content TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ai_chat_messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        role TEXT NOT NULL,
        markdown TEXT NOT NULL,
        tier_badge TEXT,
        provenance TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS kv_metadata (
        k TEXT PRIMARY KEY,
        v TEXT NOT NULL
      )
    ''');
  }

  Future<void> saveProject(LocalSavedProject project) async {
    await ensureInitialized();
    if (!_usingMemoryOrPrefsFallback && _db != null) {
      await _db!.insert(
        'saved_projects',
        project.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }
    final list = await listProjects();
    final idx = list.indexWhere((e) => e.id == project.id);
    final updated = List<LocalSavedProject>.from(list);
    if (idx >= 0) {
      updated[idx] = project;
    } else {
      updated.insert(0, project);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _fallbackProjectsKey,
      jsonEncode(updated.map((e) => e.toMap()).toList()),
    );
  }

  Future<List<LocalSavedProject>> listProjects() async {
    await ensureInitialized();
    if (!_usingMemoryOrPrefsFallback && _db != null) {
      final rows = await _db!.query(
        'saved_projects',
        orderBy: 'updated_at DESC',
      );
      return rows.map(LocalSavedProject.fromMap).toList();
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_fallbackProjectsKey);
    if (raw == null || raw.isEmpty) return const [];
    final list = (jsonDecode(raw) as List).whereType<Map<String, dynamic>>();
    final items = list.map(LocalSavedProject.fromMap).toList();
    items.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return items;
  }

  Future<void> deleteProject(String id) async {
    await ensureInitialized();
    if (!_usingMemoryOrPrefsFallback && _db != null) {
      await _db!.delete('saved_projects', where: 'id = ?', whereArgs: [id]);
      return;
    }
    final updated = (await listProjects()).where((e) => e.id != id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _fallbackProjectsKey,
      jsonEncode(updated.map((e) => e.toMap()).toList()),
    );
  }

  Future<void> saveTouchstoneDataset(LocalTouchstoneRecord record) async {
    await ensureInitialized();
    if (!_usingMemoryOrPrefsFallback && _db != null) {
      await _db!.insert(
        's1p_s2p_cache',
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }
    final list = await listTouchstoneDatasets();
    final updated = [
      record,
      ...list.where((e) => e.id != record.id),
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _fallbackTouchstoneKey,
      jsonEncode(updated.take(15).map((e) => e.toMap()).toList()),
    );
  }

  Future<List<LocalTouchstoneRecord>> listTouchstoneDatasets() async {
    await ensureInitialized();
    if (!_usingMemoryOrPrefsFallback && _db != null) {
      final rows = await _db!.query(
        's1p_s2p_cache',
        orderBy: 'created_at DESC',
      );
      return rows.map(LocalTouchstoneRecord.fromMap).toList();
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_fallbackTouchstoneKey);
    if (raw == null || raw.isEmpty) return const [];
    return (jsonDecode(raw) as List)
        .whereType<Map<String, dynamic>>()
        .map(LocalTouchstoneRecord.fromMap)
        .toList();
  }

  Future<String> exportPersonalBackupJson() async {
    final projects = await listProjects();
    final touchstones = await listTouchstoneDatasets();
    return jsonEncode({
      'backupSchemaVersion': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'projects': projects.map((e) => e.toMap()).toList(),
      'touchstones': touchstones.map((e) => e.toMap()).toList(),
    });
  }

  Future<int> importPersonalBackupJson(String jsonStr) async {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    final rawProjects = map['projects'] as List? ?? const [];
    final rawTouchstones = map['touchstones'] as List? ?? const [];
    int imported = 0;
    for (final item in rawProjects.whereType<Map<String, dynamic>>()) {
      await saveProject(LocalSavedProject.fromMap(item));
      imported++;
    }
    for (final item in rawTouchstones.whereType<Map<String, dynamic>>()) {
      await saveTouchstoneDataset(LocalTouchstoneRecord.fromMap(item));
      imported++;
    }
    return imported;
  }

  /// Resets in-memory handle for clean unit test isolation.
  Future<void> resetForTest() async {
    try {
      await _db?.close();
    } catch (_) {}
    _db = null;
    _initialized = false;
    _usingMemoryOrPrefsFallback = false;
  }
}
