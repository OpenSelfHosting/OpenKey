import 'package:flutter_test/flutter_test.dart';
import 'package:openkey/src/core/failures/app_failure.dart';
import 'package:openkey/src/core/types.dart';
import 'package:openkey/src/core/usecases/either.dart';
import 'package:openkey/src/features/import/data/export_service.dart';
import 'package:openkey/src/features/vault/domain/entities/vault_collection.dart';
import 'package:openkey/src/features/vault/domain/entities/vault_entry.dart';
import 'package:openkey/src/features/vault/domain/repositories/vault_repositories.dart';

class _FakeCollections implements CollectionRepository {
  _FakeCollections(this.items);
  final List<VaultCollection> items;

  @override
  FutureFailureOr<List<VaultCollection>> getCollections() async =>
      Right(items);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('not used');
}

class _FakeEntries implements EntryRepository {
  _FakeEntries(this.items);
  final List<VaultEntry> items;

  @override
  FutureFailureOr<List<VaultEntry>> getEntries({
    String? collectionUuid,
  }) async =>
      Right(items);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('not used');
}

void main() {
  const work = VaultCollection(uuid: 'c-work', name: 'Work');
  final sample = VaultEntry(
    uuid: 'e1',
    title: 'GitHub',
    collectionUuid: 'c-work',
    username: 'octocat',
    password: 'p@ss',
    urls: const ['https://github.com'],
  );

  late ExportService exporter;

  setUp(() {
    exporter = ExportService(
      _FakeCollections([work]),
      _FakeEntries([sample]),
    );
  });

  test('community edition does not emit vault dumps', () async {
    final result = await exporter.buildExport(ExportFormat.lastPassCsv);
    result.fold(
      (failure) => expect(failure, CommonFailures.officialAppOnly),
      (_) => fail('community edition must not export'),
    );
  });

  test('keeps export file names', () {
    expect(exporter.extension(ExportFormat.lastPassCsv), 'csv');
    expect(exporter.fileName(ExportFormat.lastPassCsv), contains('lastpass'));
    expect(exporter.extension(ExportFormat.keePassKdbx), 'kdbx');
  });
}
