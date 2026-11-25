import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/features/vault/presentation/document_ingestion_service.dart';

void main() {
  test(
    'a second import while one runs is refused, then allowed again',
    () async {
      final first = Completer<int?>();
      final running = DocumentIngestionService.exclusive(() => first.future);
      expect(DocumentIngestionService.isImporting, isTrue);

      var busy = 0;
      var secondRan = false;
      final second = await DocumentIngestionService.exclusive(() async {
        secondRan = true;
        return 1;
      }, onBusy: () => busy++);
      expect(second, isNull);
      expect(secondRan, isFalse);
      expect(busy, 1);

      first.complete(3);
      expect(await running, 3);
      expect(DocumentIngestionService.isImporting, isFalse);

      final third = await DocumentIngestionService.exclusive(() async => 2);
      expect(third, 2);
    },
  );

  test('a failed import releases the guard', () async {
    await expectLater(
      DocumentIngestionService.exclusive<int>(
        () async => throw StateError('x'),
      ),
      throwsStateError,
    );
    expect(DocumentIngestionService.isImporting, isFalse);
  });
}
