import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openkey/src/core/database/app_database.dart';
import 'package:openkey/src/core/database/reserved_collections.dart';
import 'package:openkey/src/core/product/openkey_product.dart';
import 'package:openkey/src/core/services/vault_quota_usage.dart';
import 'package:openkey/src/core/database/database_manager.dart';

void main() {
  late AppDatabase db;
  late DatabaseManager manager;
  late VaultQuotaUsage quota;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    manager = DatabaseManager.forTesting(db);
    quota = VaultQuotaUsage(manager);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'soft-deleted vault rows stay in trash and still count toward quota',
    () async {
      await db.entryDao.insert(
        EntryTableCompanion.insert(uuid: 'live', encryptedPayload: 'a'),
      );
      await db.entryDao.insert(
        EntryTableCompanion.insert(uuid: 'gone', encryptedPayload: 'b'),
      );
      await db.collectionDao.insert(
        CollectionTableCompanion.insert(uuid: 'folder', encryptedName: 'n'),
      );

      expect(await quota.count(OpenKeyQuota.entries), 2);
      expect(await quota.count(OpenKeyQuota.collections), 1);

      await db.entryDao.softDelete('gone');
      await db.collectionDao.purge('folder');

      expect(await db.entryDao.getAll(), hasLength(1));
      expect((await db.entryDao.getTrash()).map((r) => r.uuid), ['gone']);
      expect(await db.collectionDao.getTrash(), isEmpty);
      expect((await db.collectionDao.getByUuid('folder'))!.isPurged, isTrue);
      expect(await quota.count(OpenKeyQuota.entries), 2);
      expect(await quota.count(OpenKeyQuota.collections), 0);
    },
  );

  test(
    'restore returns items to the vault; purge drops them from quota',
    () async {
      await db.entryDao.insert(
        EntryTableCompanion.insert(
          uuid: 'card',
          encryptedPayload: 'c',
          collectionUuid: const Value(ReservedCollections.wallets),
        ),
      );
      await db.entryDao.softDelete('card');
      expect(await quota.count(OpenKeyQuota.wallets), 1);

      await db.entryDao.restore('card');
      expect(await db.entryDao.getTrash(), isEmpty);
      expect((await db.entryDao.getByUuid('card'))!.isDeleted, isFalse);
      expect(await quota.count(OpenKeyQuota.wallets), 1);

      await db.entryDao.softDelete('card');
      await db.entryDao.purge('card');
      expect(await db.entryDao.getTrash(), isEmpty);
      expect((await db.entryDao.getByUuid('card'))!.isPurged, isTrue);
      expect(await quota.count(OpenKeyQuota.wallets), 0);
    },
  );

  test(
    'sync upsert keeps a local purge when the server omits is_purged',
    () async {
      await db.entryDao.insert(
        EntryTableCompanion.insert(uuid: 'e1', encryptedPayload: 'p'),
      );
      await db.entryDao.softDelete('e1');
      await db.entryDao.purge('e1');
      final purged = (await db.entryDao.getByUuid('e1'))!;

      await db.entryDao.upsertFromSync(
        EntryTableCompanion(
          uuid: const Value('e1'),
          encryptedPayload: const Value('p'),
          revision: Value(purged.revision),
          isDeleted: const Value(true),
          isSynced: const Value(true),
        ),
      );

      final row = (await db.entryDao.getByUuid('e1'))!;
      expect(row.isDeleted, isTrue);
      expect(row.isPurged, isTrue);
      expect(await db.entryDao.getTrash(), isEmpty);
    },
  );

  test('deleted folders are purged instead of staying in trash', () async {
    await db.collectionDao.insert(
      CollectionTableCompanion.insert(uuid: 'folder', encryptedName: 'n'),
    );
    await db.collectionDao.softDelete('folder');
    expect((await db.collectionDao.getTrash()).map((r) => r.uuid), ['folder']);
    expect(await quota.count(OpenKeyQuota.collections), 0);

    await db.collectionDao.purgeDeleted();
    expect(await db.collectionDao.getTrash(), isEmpty);
    expect((await db.collectionDao.getByUuid('folder'))!.isPurged, isTrue);
  });
}
