import 'dart:typed_data';

import 'package:openkey/src/src.dart';

enum ExportFormat {
  openKeyJson,
  bitwardenJson,
  chromeCsv,
  lastPassCsv,
  onePasswordCsv,
  keePassKdbx,
}

/// Vault export. The community client does not emit plaintext dumps.
class ExportService {
  ExportService(
    CollectionRepository collections,
    EntryRepository entries,
  );

  static const openKeyFormat = 'openkey';
  static const openKeyVersion = 1;

  FutureFailureOr<Uint8List> buildExport(
    ExportFormat format, {
    String? keePassPassword,
    Uint8List? keePassKeyFile,
  }) async {
    return const Left(CommonFailures.officialAppOnly);
  }

  String fileName(ExportFormat format) {
    final stamp = DateTime.now().toIso8601String().split('T').first;
    return switch (format) {
      ExportFormat.openKeyJson => 'openkey-backup-$stamp.json',
      ExportFormat.bitwardenJson => 'openkey-export-$stamp.json',
      ExportFormat.chromeCsv => 'openkey-chrome-$stamp.csv',
      ExportFormat.lastPassCsv => 'openkey-lastpass-$stamp.csv',
      ExportFormat.onePasswordCsv => 'openkey-1password-$stamp.csv',
      ExportFormat.keePassKdbx => 'openkey-keepass-$stamp.kdbx',
    };
  }

  String extension(ExportFormat format) => switch (format) {
        ExportFormat.openKeyJson || ExportFormat.bitwardenJson => 'json',
        ExportFormat.chromeCsv ||
        ExportFormat.lastPassCsv ||
        ExportFormat.onePasswordCsv =>
          'csv',
        ExportFormat.keePassKdbx => 'kdbx',
      };
}
