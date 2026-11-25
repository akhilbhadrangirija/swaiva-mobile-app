import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/document_entry.dart';
import 'package:swaiva_app/core/normalizer/biomarker_dictionary.dart';
import 'package:swaiva_app/features/extraction/domain/draft_result.dart';
import 'package:swaiva_app/features/extraction/domain/draft_saver.dart';

/// Fails the last write of a draft save.
class _FailingUpdateDb extends AppDatabase {
  _FailingUpdateDb() : super(sqlite3.openInMemory());

  bool fail = true;

  @override
  void updateDocument(DocumentEntry doc, {required int profileId}) {
    if (fail) throw StateError('disk full');
    super.updateDocument(doc, profileId: profileId);
  }
}

DocumentEntry _doc(String id) => DocumentEntry(
  id: id,
  title: 'Fictional sugar panel',
  docType: DocType.labReport,
  encryptedFilePath: 'vault/$id.enc',
  mimeType: 'image/jpeg',
  importedAt: DateTime(2026, 11, 23).millisecondsSinceEpoch,
  processingStatus: ProcessingStatus.needsReview,
);

void main() {
  final drafts = [
    DraftResult(testName: 'HbA1c', valueText: '5.2', refText: '4.0-5.6'),
    DraftResult(testName: 'Glucose', valueText: '110', refText: '70-100'),
  ];
  final observedAt = DateTime(2026, 11, 20).millisecondsSinceEpoch;

  test('a failed draft save leaves nothing behind; a retry saves once', () {
    final db = _FailingUpdateDb();
    db.insertDocument(_doc('d1'), profileId: 1);
    final saver = DraftSaver(db: db, dictionary: BiomarkerDictionary(const []));

    expect(
      () => saver.save(
        profileId: 1,
        docId: 'd1',
        drafts: drafts,
        observedAt: observedAt,
        ocrText: 'HbA1c 5.2',
      ),
      throwsStateError,
    );
    expect(db.getObservationsForDocument('d1', profileId: 1), isEmpty);
    expect(
      db.getDocumentById('d1', profileId: 1)!.processingStatus,
      ProcessingStatus.needsReview,
    );

    db.fail = false;
    final n = saver.save(
      profileId: 1,
      docId: 'd1',
      drafts: drafts,
      observedAt: observedAt,
    );
    expect(n, 2);
    expect(db.getObservationsForDocument('d1', profileId: 1), hasLength(2));
    expect(
      db.getDocumentById('d1', profileId: 1)!.processingStatus,
      ProcessingStatus.verified,
    );
  });

  test('transaction nests and rolls back the inner write too', () {
    final db = AppDatabase.openInMemory();
    db.insertDocument(_doc('d2'), profileId: 1);
    expect(
      () => db.transaction(() {
        db.transaction(() => db.setSetting('k', 'v'));
        throw StateError('outer fails');
      }),
      throwsStateError,
    );
    expect(db.getSetting('k'), isNull);

    db.transaction(() => db.transaction(() => db.setSetting('k', 'v')));
    expect(db.getSetting('k'), 'v');
  });
}
