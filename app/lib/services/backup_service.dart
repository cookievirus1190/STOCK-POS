import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../core/database/migrations.dart';
import '../core/database/pos_database.dart';
import '../core/utils/business_date.dart';
import '../models/models.dart';

/// Offline SQLite Backup & Restore service.
///
/// Features:
/// - "Backup now" exports a consistent snapshot of the SQLite DB via the share sheet.
/// - Automatic daily rotating backups (keeps the 7 most recent days) in app-external storage.
/// - Pre-restore validation (SQLite header, integrity check, schema version, table presence, row counts).
/// - Safe WAL-aware restore (closes DB, cleans `-wal` & `-shm` sidecars, replaces file, reopens).
class BackupService {
  static const int maxRotatingBackups = 7;

  /// Resolves the directory used for automatic daily rotating backups
  /// (prefers Android app-external storage, falls back to app documents).
  Future<Directory> resolveRotatingBackupDirectory({
    Directory? overrideDir,
  }) async {
    if (overrideDir != null) {
      if (!await overrideDir.exists()) {
        await overrideDir.create(recursive: true);
      }
      return overrideDir;
    }

    Directory? baseDir;
    if (Platform.isAndroid) {
      try {
        baseDir = await getExternalStorageDirectory();
      } catch (_) {
        baseDir = null;
      }
    }
    baseDir ??= await getApplicationDocumentsDirectory();

    final backupsDir = Directory(p.join(baseDir.path, 'backups'));
    if (!await backupsDir.exists()) {
      await backupsDir.create(recursive: true);
    }
    return backupsDir;
  }

  /// Creates a consistent, self-contained SQLite `.db` backup file at [destinationPath].
  /// Works cleanly with WAL-mode on-disk databases as well as `:memory:` test databases.
  Future<File> exportDatabaseSnapshot(
    PosDatabase posDb, {
    required String destinationPath,
  }) async {
    final destFile = File(destinationPath);
    if (!await destFile.parent.exists()) {
      await destFile.parent.create(recursive: true);
    }
    if (await destFile.exists()) {
      await destFile.delete();
    }

    final escapedPath = destinationPath.replaceAll("'", "''");
    try {
      // VACUUM INTO creates a clean, single-file snapshot without WAL sidecars
      // and works on both on-disk WAL DBs and :memory: DBs.
      await posDb.db.execute("VACUUM INTO '$escapedPath'");
      if (await destFile.exists() && await destFile.length() > 0) {
        return destFile;
      }
    } catch (_) {
      // Fallback for older SQLite builds without VACUUM INTO: checkpoint WAL + copy.
    }

    if (posDb.dbPath == inMemoryDatabasePath) {
      throw UnsupportedError(
        'Cannot file-copy an in-memory database when VACUUM INTO is unavailable.',
      );
    }

    await posDb.checkpointWal();
    return File(posDb.dbPath).copy(destinationPath);
  }

  /// Exports a timestamped DB snapshot and opens the system share sheet ("Backup now").
  Future<File> shareBackupNow(PosDatabase posDb, {DateTime? now}) async {
    final tempDir = await getTemporaryDirectory();
    final effectiveNow = now ?? DateTime.now();
    final compactDate = BusinessDateUtil.getReceiptDatePrefix(effectiveNow);
    final hm = BusinessDateUtil.formatTimeHm(
      effectiveNow.toUtc().toIso8601String(),
    ).replaceAll(':', '');
    final fileName = 'simple_pos_backup_${compactDate}_$hm.db';
    final destPath = p.join(tempDir.path, fileName);

    final file = await exportDatabaseSnapshot(posDb, destinationPath: destPath);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Simple POS Database Backup ($compactDate)',
        text: 'Simple POS backup file ($fileName)',
      ),
    );
    return file;
  }

  /// Runs the automatic daily rotating backup (1 per Asia/Manila business date, keeps latest 7).
  Future<File?> runDailyAutoBackupIfNeeded(
    PosDatabase posDb, {
    DateTime? now,
    Directory? overrideBackupDir,
    bool forceOverwriteToday = false,
  }) async {
    final dir = await resolveRotatingBackupDirectory(
      overrideDir: overrideBackupDir,
    );
    final businessDate =
        BusinessDateUtil.getBusinessDateString(now ?? DateTime.now());
    final todayName = 'auto_backup_$businessDate.db';
    final todayPath = p.join(dir.path, todayName);
    final todayFile = File(todayPath);

    File? createdOrExisting;
    if (!await todayFile.exists() || forceOverwriteToday) {
      createdOrExisting = await exportDatabaseSnapshot(
        posDb,
        destinationPath: todayPath,
      );
    } else {
      createdOrExisting = todayFile;
    }

    await _pruneOldAutoBackups(dir);
    return createdOrExisting;
  }

  /// Lists available automatic rotating backups newest-first.
  Future<List<File>> listRotatingBackups({Directory? overrideBackupDir}) async {
    final dir = await resolveRotatingBackupDirectory(
      overrideDir: overrideBackupDir,
    );
    final entities = await dir.list().toList();
    final files = entities
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('auto_backup_') && f.path.endsWith('.db'))
        .toList();
    files.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    return files;
  }

  Future<void> _pruneOldAutoBackups(Directory dir) async {
    final files = await listRotatingBackups(overrideBackupDir: dir);
    if (files.length <= maxRotatingBackups) return;
    for (final stale in files.skip(maxRotatingBackups)) {
      if (await stale.exists()) {
        await stale.delete();
      }
    }
  }

  /// Validates a candidate `.db` backup file before restoring:
  /// - Checks SQLite magic header
  /// - Verifies `PRAGMA integrity_check`
  /// - Verifies schema `user_version` (`1..MigrationRunner.currentVersion`)
  /// - Verifies all required tables exist
  /// - Reads row counts & shop name for confirmation UI
  Future<BackupValidationResult> validateBackupFile(
    String filePath, {
    DatabaseFactory? factory,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return BackupValidationResult(
        isValid: false,
        errorMessage: 'Backup file does not exist.',
        filePath: filePath,
      );
    }

    final length = await file.length();
    if (length < 100) {
      return BackupValidationResult(
        isValid: false,
        errorMessage: 'File is too small to be a valid SQLite database.',
        filePath: filePath,
      );
    }

    // Check 16-byte SQLite 3 magic header: "SQLite format 3\0"
    final headerBytes = await file.openRead(0, 15).fold<List<int>>(
      <int>[],
      (acc, chunk) => acc..addAll(chunk),
    );
    final headerStr = utf8.decode(headerBytes, allowMalformed: true);
    if (!headerStr.startsWith('SQLite format 3')) {
      return BackupValidationResult(
        isValid: false,
        errorMessage: 'Selected file is not a valid SQLite 3 database.',
        filePath: filePath,
      );
    }

    final dbFactory = factory ?? databaseFactory;
    Database? candidate;
    try {
      candidate = await dbFactory.openDatabase(
        filePath,
        options: OpenDatabaseOptions(readOnly: true),
      );

      final integrityRows = await candidate.rawQuery('PRAGMA integrity_check');
      final integrity = integrityRows.isNotEmpty
          ? (integrityRows.first.values.first?.toString() ?? '')
          : '';
      if (integrity.toLowerCase() != 'ok') {
        return BackupValidationResult(
          isValid: false,
          errorMessage: 'Database integrity check failed: $integrity',
          filePath: filePath,
        );
      }

      final versionRows = await candidate.rawQuery('PRAGMA user_version');
      final schemaVersion = versionRows.isNotEmpty
          ? ((versionRows.first.values.first as num?)?.toInt() ?? 0)
          : 0;
      if (schemaVersion < 1 || schemaVersion > MigrationRunner.currentVersion) {
        return BackupValidationResult(
          isValid: false,
          schemaVersion: schemaVersion,
          errorMessage:
              'Unsupported backup schema version ($schemaVersion). Expected version 1..${MigrationRunner.currentVersion}.',
          filePath: filePath,
        );
      }

      final tableRows = await candidate.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final existingTables =
          tableRows.map((r) => r['name'] as String).toSet();
      for (final req in MigrationRunner.requiredTables) {
        if (!existingTables.contains(req)) {
          return BackupValidationResult(
            isValid: false,
            schemaVersion: schemaVersion,
            errorMessage: 'Backup is missing required table "$req".',
            filePath: filePath,
          );
        }
      }

      final itemsCount = Sqflite.firstIntValue(
            await candidate.rawQuery('SELECT COUNT(*) FROM items'),
          ) ??
          0;
      final salesCount = Sqflite.firstIntValue(
            await candidate.rawQuery('SELECT COUNT(*) FROM sales'),
          ) ??
          0;
      final movementsCount = Sqflite.firstIntValue(
            await candidate.rawQuery('SELECT COUNT(*) FROM stock_movements'),
          ) ??
          0;
      final shopRows = await candidate.query(
        'settings',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: [SettingsKeys.shopName],
        limit: 1,
      );
      final shopName = shopRows.isEmpty
          ? 'Simple POS'
          : ((shopRows.first['value'] as String?) ?? 'Simple POS');

      return BackupValidationResult(
        isValid: true,
        schemaVersion: schemaVersion,
        shopName: shopName,
        itemsCount: itemsCount,
        salesCount: salesCount,
        movementsCount: movementsCount,
        filePath: filePath,
      );
    } catch (e) {
      return BackupValidationResult(
        isValid: false,
        errorMessage: 'Failed to read backup file: $e',
        filePath: filePath,
      );
    } finally {
      if (candidate != null && candidate.isOpen) {
        await candidate.close();
      }
    }
  }

  /// Replaces the live database with [backupFilePath] after validating it.
  /// Handles both on-disk WAL databases (closing DB, removing `-wal`/`-shm` sidecars,
  /// replacing `.db`, and reopening) and `:memory:` test databases.
  Future<void> restoreFromBackupFile({
    required PosDatabase posDb,
    required String backupFilePath,
  }) async {
    final validation = await validateBackupFile(
      backupFilePath,
      factory: posDb.factory,
    );
    if (!validation.isValid) {
      throw StateError(validation.errorMessage ?? 'Invalid backup file.');
    }

    if (posDb.dbPath == inMemoryDatabasePath) {
      // In-memory database restore via ATTACH DATABASE
      final escaped = backupFilePath.replaceAll("'", "''");
      await posDb.db.execute("ATTACH DATABASE '$escaped' AS restore_src");
      try {
        await posDb.db.transaction((txn) async {
          await txn.delete('sale_items');
          await txn.delete('stock_movements');
          await txn.delete('sales');
          await txn.delete('day_closures');
          await txn.delete('items');
          await txn.delete('settings');

          await txn.execute(
            'INSERT INTO settings SELECT * FROM restore_src.settings',
          );
          await txn.execute(
            'INSERT INTO items SELECT * FROM restore_src.items',
          );
          await txn.execute(
            'INSERT INTO sales SELECT * FROM restore_src.sales',
          );
          await txn.execute(
            'INSERT INTO sale_items SELECT * FROM restore_src.sale_items',
          );
          await txn.execute(
            'INSERT INTO stock_movements SELECT * FROM restore_src.stock_movements',
          );
          final srcTables = await txn.rawQuery(
            "SELECT name FROM restore_src.sqlite_master WHERE type = 'table' AND name = 'day_closures'",
          );
          if (srcTables.isNotEmpty) {
            await txn.execute(
              'INSERT INTO day_closures SELECT * FROM restore_src.day_closures',
            );
          }
        });
      } finally {
        await posDb.db.execute('DETACH DATABASE restore_src');
      }
      return;
    }

    final livePath = posDb.dbPath;
    await posDb.close();

    // Remove WAL & SHM sidecars so stale pages cannot corrupt the restored DB
    final walFile = File('$livePath-wal');
    final shmFile = File('$livePath-shm');
    if (await walFile.exists()) {
      await walFile.delete();
    }
    if (await shmFile.exists()) {
      await shmFile.delete();
    }

    await File(backupFilePath).copy(livePath);
    await posDb.open();
  }
}

