import 'package:drift/drift.dart';
import 'package:openkey/src/src.dart';

part 'collection_dao.g.dart';

@DriftAccessor(tables: [CollectionTable])
class CollectionDao extends DatabaseAccessor<AppDatabase>
    with _$CollectionDaoMixin {
  CollectionDao(super.db);

  Future<List<CollectionTableData>> getAll() {
    return (select(collectionTable)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
  }

  Stream<List<CollectionTableData>> watchAll() {
    return (select(collectionTable)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<CollectionTableData>> watchByParent(String? parentUuid) {
    final query = select(collectionTable)
      ..where((t) => t.isDeleted.equals(false));
    if (parentUuid == null) {
      query.where((t) => t.parentUuid.isNull());
    } else {
      query.where((t) => t.parentUuid.equals(parentUuid));
    }
    query.orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
    return query.watch();
  }

  Future<List<CollectionTableData>> getByParent(String? parentUuid) {
    final query = select(collectionTable)
      ..where((t) => t.isDeleted.equals(false));
    if (parentUuid == null) {
      query.where((t) => t.parentUuid.isNull());
    } else {
      query.where((t) => t.parentUuid.equals(parentUuid));
    }
    query.orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
    return query.get();
  }

  Future<CollectionTableData?> getByUuid(String uuid) {
    return (select(
      collectionTable,
    )..where((t) => t.uuid.equals(uuid))).getSingleOrNull();
  }

  Future<CollectionTableData> insert(CollectionTableCompanion companion) {
    return into(collectionTable).insertReturning(companion);
  }

  Future<CollectionTableData> updateByUuid(
    String uuid,
    CollectionTableCompanion companion,
  ) async {
    await (update(
      collectionTable,
    )..where((t) => t.uuid.equals(uuid))).write(companion);
    return (await getByUuid(uuid))!;
  }

  /// Reparents folders in one transaction (watchers emit once).
  Future<void> reparentMany({
    required List<String> uuids,
    String? parentUuid,
  }) async {
    if (uuids.isEmpty) return;
    final now = DateTime.now();
    await transaction(() async {
      for (final uuid in uuids) {
        final row = await getByUuid(uuid);
        if (row == null || row.isDeleted) continue;
        await (update(
          collectionTable,
        )..where((t) => t.uuid.equals(uuid))).write(
          CollectionTableCompanion(
            parentUuid: Value(parentUuid),
            isSynced: const Value(false),
            revision: Value(row.revision + 1),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  Future<void> softDelete(String uuid) async {
    await (update(collectionTable)..where((t) => t.uuid.equals(uuid))).write(
      CollectionTableCompanion(
        isDeleted: const Value(true),
        isPurged: const Value(false),
        isSynced: const Value(false),
        updatedAt: Value(DateTime.now()),
        revision: const Value.absent(),
      ),
    );
    final row = await getByUuid(uuid);
    if (row != null) {
      await (update(collectionTable)..where((t) => t.uuid.equals(uuid))).write(
        CollectionTableCompanion(revision: Value(row.revision + 1)),
      );
    }
  }

  /// Soft-deleted folders that are still in Trash (not permanently purged).
  Future<List<CollectionTableData>> getTrash() {
    return (select(collectionTable)
          ..where((t) => t.isDeleted.equals(true) & t.isPurged.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  Stream<List<CollectionTableData>> watchTrash() {
    return (select(collectionTable)
          ..where((t) => t.isDeleted.equals(true) & t.isPurged.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .watch();
  }

  Future<void> restore(String uuid) async {
    final row = await getByUuid(uuid);
    if (row == null || !row.isDeleted || row.isPurged) return;
    await (update(collectionTable)..where((t) => t.uuid.equals(uuid))).write(
      CollectionTableCompanion(
        isDeleted: const Value(false),
        isPurged: const Value(false),
        isSynced: const Value(false),
        revision: Value(row.revision + 1),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Leaves a sync tombstone and hides the row from Trash and quota counts.
  Future<void> purge(String uuid) async {
    final row = await getByUuid(uuid);
    if (row == null || row.isPurged) return;
    await (update(collectionTable)..where((t) => t.uuid.equals(uuid))).write(
      CollectionTableCompanion(
        isDeleted: const Value(true),
        isPurged: const Value(true),
        isSynced: const Value(false),
        revision: Value(row.revision + 1),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Permanently removes folders that were previously kept in Trash.
  Future<void> purgeDeleted() async {
    final rows = await getTrash();
    for (final row in rows) {
      if (ReservedCollections.isReserved(row.uuid)) continue;
      await purge(row.uuid);
    }
  }

  /// Live folders only. Deleted folders are permanent and do not count.
  Future<int> countTowardQuota() {
    final query = selectOnly(collectionTable)
      ..addColumns([collectionTable.uuid.count()])
      ..where(
        collectionTable.isDeleted.equals(false) &
            collectionTable.uuid.isNotIn(ReservedCollections.all.toList()),
      );
    return query
        .map((row) => row.read(collectionTable.uuid.count()) ?? 0)
        .getSingle();
  }

  Future<List<CollectionTableData>> getUnsynced() {
    return (select(
      collectionTable,
    )..where((t) => t.isSynced.equals(false))).get();
  }

  /// All rows including soft-deleted, optionally filtered by [updatedAt] cursor.
  Future<List<CollectionTableData>> getChangedSince(DateTime? since) {
    if (since == null) {
      return select(collectionTable).get();
    }
    return (select(
      collectionTable,
    )..where((t) => t.updatedAt.isBiggerOrEqualValue(since))).get();
  }

  /// Applies a remote collection using last-write-wins by [revision]
  /// (same rule as the server sync upsert).
  Future<void> upsertFromSync(CollectionTableCompanion companion) async {
    final existing = await getByUuid(companion.uuid.value);
    if (existing == null) {
      await into(collectionTable).insert(companion);
      return;
    }
    final remoteRevision = companion.revision.present
        ? companion.revision.value
        : existing.revision;
    if (remoteRevision < existing.revision) return;
    final remoteDeleted = companion.isDeleted.present
        ? companion.isDeleted.value
        : existing.isDeleted;
    // Folders are deleted permanently; a remote delete is stored as purged.
    final next = remoteDeleted
        ? companion.copyWith(isPurged: const Value(true))
        : companion.copyWith(isPurged: const Value(false));
    await (update(
      collectionTable,
    )..where((t) => t.uuid.equals(companion.uuid.value))).write(next);
  }
}
