import 'package:flutter/material.dart';
import 'package:openkey/dependency_injection.dart';
import 'package:openkey/src/src.dart';

/// Counts live items plus Trash so deleted data still uses free-tier limits.
class VaultQuotaUsage {
  VaultQuotaUsage(this._dbManager);

  final DatabaseManager _dbManager;

  Future<int> count(OpenKeyQuota quota) async {
    if (!_dbManager.isOpen) return 0;
    final db = _dbManager.db;
    return switch (quota) {
      OpenKeyQuota.entries => db.entryDao.countTowardQuota(vaultOnly: true),
      OpenKeyQuota.collections => db.collectionDao.countTowardQuota(),
      OpenKeyQuota.wallets => db.entryDao.countTowardQuota(
        collectionUuid: ReservedCollections.wallets,
      ),
      OpenKeyQuota.secrets => db.entryDao.countTowardQuota(
        collectionUuid: ReservedCollections.secrets,
      ),
      OpenKeyQuota.cryptoWallets => db.entryDao.countTowardQuota(
        collectionUuid: ReservedCollections.crypto,
      ),
    };
  }

  /// Returns false when the free-tier limit is already reached.
  Future<bool> allow(BuildContext context, OpenKeyQuota quota) async {
    final usage = await count(quota);
    if (!context.mounted) return false;
    return OpenKeyProduct.current.allowQuota(context, quota, usage);
  }
}

/// Convenience for create buttons that already have a [BuildContext].
Future<bool> allowVaultQuota(BuildContext context, OpenKeyQuota quota) {
  return sl<VaultQuotaUsage>().allow(context, quota);
}
