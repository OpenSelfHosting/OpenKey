import 'dart:typed_data';

import 'package:openkey/src/src.dart';

/// Attachment storage. The community client does not implement add/read.
///
/// The official app registers [OfficialAttachmentService] as this type.
class AttachmentService {
  AttachmentService(
    ApiClient api,
    VaultSession session,
    CryptoService crypto,
    VaultMetadataStore metadata,
  );

  static const maxBytes = 20 * 1024 * 1024;

  FutureFailureOr<AttachmentMeta> addAttachment({
    required String entryUuid,
    required String filename,
    required Uint8List bytes,
    String? contentType,
  }) async {
    return const Left(CommonFailures.officialAppOnly);
  }

  FutureFailureOr<Uint8List> readAttachment(AttachmentMeta meta) async {
    return const Left(CommonFailures.officialAppOnly);
  }

  Future<String?> readLocalCipher(String id) async => null;

  Future<void> saveSyncedBlob({
    required String id,
    required String encryptedBlob,
  }) async {}

  Future<void> deleteLocalBlob(String id) async {}

  Map<String, dynamic>? syncPushItem({
    required String entryUuid,
    required AttachmentMeta meta,
    required String cipher,
    int revision = 1,
    bool isDeleted = false,
    String? contentType,
  }) =>
      null;
}
