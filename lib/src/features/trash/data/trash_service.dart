import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:openkey/dependency_injection.dart';
import 'package:openkey/src/src.dart';

/// Lists, restores, and permanently empties soft-deleted vault rows.
class TrashService {
  TrashService(this._dbManager, this._session, this._crypto);

  final DatabaseManager _dbManager;
  final VaultSession _session;
  final CryptoService _crypto;

  Stream<List<TrashItem>> watchItems() {
    if (!_dbManager.isOpen) return const Stream.empty();
    late final StreamController<List<TrashItem>> controller;
    StreamSubscription<List<EntryTableData>>? entrySub;
    var epoch = 0;

    Future<void> emit() async {
      final myEpoch = ++epoch;
      try {
        final items = await listItems();
        if (myEpoch != epoch || controller.isClosed) return;
        controller.add(items);
      } catch (e, st) {
        okDebugLog('TrashService.watchItems failed: $e\n$st');
      }
    }

    controller = StreamController<List<TrashItem>>(
      onListen: () {
        entrySub = _dbManager.db.entryDao.watchTrash().listen((_) => emit());
      },
      onCancel: () async {
        await entrySub?.cancel();
      },
    );
    return controller.stream;
  }

  Future<List<TrashItem>> listItems() async {
    if (!_dbManager.isOpen || !_session.isUnlocked) return const [];
    await _dbManager.db.collectionDao.purgeDeleted();
    final entries = await _dbManager.db.entryDao.getTrash();
    final items = <TrashItem>[];

    for (final row in entries) {
      try {
        items.add(await _entryItem(row));
      } catch (e, st) {
        okDebugLog('TrashService entry decrypt failed: $e\n$st');
      }
    }

    items.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    return items;
  }

  /// Loads a single trash row for read-only details. Purged rows stay hidden.
  Future<TrashItem?> getItem(String uuid) async {
    if (!_dbManager.isOpen || !_session.isUnlocked) return null;
    final entry = await _dbManager.db.entryDao.getByUuid(uuid);
    if (entry != null && entry.isDeleted && !entry.isPurged) {
      try {
        return await _entryItem(entry);
      } catch (e, st) {
        okDebugLog('TrashService.getItem entry decrypt failed: $e\n$st');
        return null;
      }
    }
    return null;
  }

  Future<void> restore(TrashItem item) => restoreMany([item]);

  Future<void> restoreMany(List<TrashItem> items) async {
    for (final item in items) {
      if (item.isCollection) {
        await _restoreCollection(item.uuid);
      } else {
        await _restoreEntry(item.uuid);
      }
    }
    if (items.isNotEmpty) _scheduleSync();
  }

  Future<void> purge(TrashItem item) => purgeMany([item]);

  Future<void> purgeMany(List<TrashItem> items) async {
    for (final item in items) {
      if (item.isCollection) {
        await _dbManager.db.collectionDao.purge(item.uuid);
      } else {
        await _dbManager.db.entryDao.purge(item.uuid);
      }
    }
    if (items.isNotEmpty) _scheduleSync();
  }

  Future<void> empty() async {
    await _dbManager.db.collectionDao.purgeDeleted();
    final entries = await _dbManager.db.entryDao.getTrash();
    for (final row in entries) {
      await _dbManager.db.entryDao.purge(row.uuid);
    }
    _scheduleSync();
  }

  Future<TrashItem> _entryItem(EntryTableData row) async {
    final json = await _crypto.decryptString(
      key: _session.vaultKey,
      ciphertext: row.encryptedPayload,
    );
    final payload = jsonDecode(json) as Map<String, dynamic>;
    final collectionUuid = row.collectionUuid;
    if (collectionUuid == ReservedCollections.wallets) {
      final card = WalletCard.fromPayload(uuid: row.uuid, payload: payload);
      return TrashItem(
        kind: TrashItemKind.card,
        uuid: row.uuid,
        title: card.displayName,
        subtitle: card.holder,
        deletedAt: row.updatedAt,
        card: card,
      );
    }
    if (collectionUuid == ReservedCollections.crypto) {
      final wallet = CryptoWallet.fromPayload(uuid: row.uuid, payload: payload);
      return TrashItem(
        kind: TrashItemKind.cryptoWallet,
        uuid: row.uuid,
        title: wallet.displayName,
        subtitle: wallet.network.label,
        deletedAt: row.updatedAt,
        cryptoWallet: wallet,
      );
    }
    if (collectionUuid == ReservedCollections.secrets) {
      final secret = DevSecret.fromPayload(uuid: row.uuid, payload: payload);
      return TrashItem(
        kind: TrashItemKind.secret,
        uuid: row.uuid,
        title: secret.displayName,
        subtitle: secret.username,
        deletedAt: row.updatedAt,
        secret: secret,
      );
    }
    final entry = VaultEntry.fromPayload(
      uuid: row.uuid,
      collectionUuid: row.collectionUuid,
      payload: payload,
    );
    return TrashItem(
      kind: TrashItemKind.entry,
      uuid: row.uuid,
      title: entry.title,
      subtitle: entry.username,
      deletedAt: row.updatedAt,
      entry: entry,
    );
  }

  Future<void> _restoreEntry(String uuid) async {
    final row = await _dbManager.db.entryDao.getByUuid(uuid);
    if (row == null) return;
    await _dbManager.db.entryDao.restore(uuid);
    final folder = row.collectionUuid;
    if (folder == null ||
        folder.isEmpty ||
        ReservedCollections.isReserved(folder)) {
      return;
    }
    final collection = await _dbManager.db.collectionDao.getByUuid(folder);
    if (collection == null || collection.isDeleted || collection.isPurged) {
      await _dbManager.db.entryDao.updateByUuid(
        uuid,
        EntryTableCompanion(
          collectionUuid: const Value(null),
          isSynced: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }
  }

  Future<void> _restoreCollection(String uuid) async {
    if (ReservedCollections.isReserved(uuid)) return;
    final row = await _dbManager.db.collectionDao.getByUuid(uuid);
    if (row == null) return;
    await _dbManager.db.collectionDao.restore(uuid);
    final parent = row.parentUuid;
    if (parent == null || parent.isEmpty) return;
    final parentRow = await _dbManager.db.collectionDao.getByUuid(parent);
    if (parentRow == null || parentRow.isDeleted || parentRow.isPurged) {
      await _dbManager.db.collectionDao.updateByUuid(
        uuid,
        CollectionTableCompanion(
          parentUuid: const Value(null),
          isSynced: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }
  }

  void _scheduleSync() {
    if (sl.isRegistered<SyncService>()) {
      unawaited(sl<SyncService>().syncIfConnected());
    }
    OpenKeyProduct.current.onSyncIfConnected();
  }
}
