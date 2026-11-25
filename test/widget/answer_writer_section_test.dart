import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/writer/writer_preference.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/core/database/models/consent_record.dart';
import 'package:swaiva_app/features/privacy_center/presentation/answer_writer_section.dart';
import 'package:swaiva_app/features/vault/presentation/vault_providers.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.openInMemory());
  tearDown(() => db.dispose());

  Widget wrap() => ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: AnswerWriterSection())),
    ),
  );

  WriterPreference stored() => WriterPreferenceStore(db).read();

  testWidgets('three choices, Automatic by default', (tester) async {
    await tester.pumpWidget(wrap());
    expect(find.text('Automatic'), findsOneWidget);
    expect(find.text('On this phone (Gemma)'), findsOneWidget);
    expect(find.text('Google AI (Gemini)'), findsOneWidget);
    final group = tester.widget<RadioGroup<WriterPreference>>(
      find.byType(RadioGroup<WriterPreference>),
    );
    expect(group.groupValue, WriterPreference.auto);
  });

  testWidgets('choosing Gemma saves it, no consent needed', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.tap(find.text('On this phone (Gemma)'));
    await tester.pumpAndSettle();
    expect(stored(), WriterPreference.onDevice);
    expect(find.text('Explain results with Google AI'), findsNothing);
  });

  testWidgets('choosing Gemini asks for consent; agreeing saves both', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.tap(find.text('Google AI (Gemini)'));
    await tester.pumpAndSettle();
    expect(find.text('Explain results with Google AI'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('consent-agree')));
    await tester.tap(find.byKey(const ValueKey('consent-agree')));
    await tester.pumpAndSettle();
    expect(stored(), WriterPreference.cloud);
    expect(
      db
          .getLatestConsent(profileId: 1, purpose: ConsentPurpose.explain)!
          .granted,
      isTrue,
    );
  });

  testWidgets('declining the notice keeps the old choice', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.tap(find.text('Google AI (Gemini)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('consent-decline')));
    await tester.tap(find.byKey(const ValueKey('consent-decline')));
    await tester.pumpAndSettle();
    expect(stored(), WriterPreference.auto);
  });

  testWidgets('Gemini chosen with consent off shows that Gemma writes', (
    tester,
  ) async {
    WriterPreferenceStore(db).save(WriterPreference.cloud);
    db.insertConsent(
      profileId: 1,
      purpose: ConsentPurpose.explain,
      granted: false,
      noticeVersion: 'v1',
    );
    await tester.pumpWidget(wrap());
    expect(
      find.byKey(const ValueKey('answer-writer-consent-off')),
      findsOneWidget,
    );
  });
}
