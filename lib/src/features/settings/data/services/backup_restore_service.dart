import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:openkey/src/core/crypto/crypto_service.dart';
import 'package:openkey/src/core/crypto/vault_session.dart';
import 'package:openkey/src/core/database/database_manager.dart';
import 'package:openkey/src/core/services/vault_metadata_store.dart';
import 'package:openkey/src/features/settings/data/services/backup_restore_exception.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stages reported while restoring an encrypted vault backup.
enum BackupRestoreStage {
  verifyingPassword,
  decrypting,
  writingVault,
  unlocking,
}

/// Encrypted `.okbak` backup API. The community client does not implement it.
class BackupRestoreService {
  BackupRestoreService({
    required DatabaseManager databaseManager,
    required VaultSession session,
    required VaultMetadataStore metadata,
    required CryptoService crypto,
    required SharedPreferences preferences,
  });

  static const formatId = 'openkey-vault-backup';
  static const formatVersion = 1;
  static const fileExtension = 'okbak';
  static const magic = 'OKBK01';

  String suggestedBackupFileName() {
    final stamp = DateTime.now().toUtc().toIso8601String().split('T').first;
    return 'openkey-backup-$stamp.$fileExtension';
  }

  Future<Uint8List> createEncryptedBackupBytes() async {
    throw const BackupRestoreException(
      'Encrypted backups are available in the official OpenKey app.',
    );
  }

  Future<SecretKey> restoreEncryptedBackupBytes({
    required List<int> bytes,
    required String masterPassword,
    void Function(BackupRestoreStage stage)? onProgress,
  }) async {
    throw const BackupRestoreException(
      'Encrypted backups are available in the official OpenKey app.',
    );
  }

  Future<Uint8List> createCloneArchiveBytes() async {
    throw const BackupRestoreException(
      'Vault clone is available in the official OpenKey app.',
    );
  }

  Future<void> installCloneArchiveBytes(List<int> zipBytes) async {
    throw const BackupRestoreException(
      'Vault clone is available in the official OpenKey app.',
    );
  }

  String? peekBackupEmail(List<int> bytes) => null;
}
