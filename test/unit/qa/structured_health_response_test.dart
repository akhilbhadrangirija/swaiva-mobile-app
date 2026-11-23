import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/models/chat_message_entry.dart';
import 'package:swaiva_app/features/qa/domain/grounded_qa_service.dart';
import 'package:swaiva_app/features/qa/domain/models/structured_health_response.dart';

void main() {
  group('StructuredHealthResponse Unit Tests', () {
    test('Multiple readings with identical reference ranges displays common range once', () {
      final msg = ChatMessageEntry(
        id: 'msg-test-common-ref',
        role: 'assistant',
        content: 'Your fasting glucose has tracked over time.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement:
                'Fasting Blood Sugar: 95 mg/dL [Ref: 70 - 99] on 2025-02-20 (SRL Diagnostics)',
            observationId: 'obs-1',
            documentId: 'doc-1',
            pageNum: 1,
            boundingBox: [0.1, 0.2, 0.8, 0.25],
          ),
          CitedFact(
            statement:
                'Fasting Blood Sugar: 104 mg/dL [Ref: 70 - 99] on 2025-08-10 (Apollo Diagnostics)',
            observationId: 'obs-2',
            documentId: 'doc-2',
            pageNum: 1,
            boundingBox: [0.1, 0.2, 0.8, 0.25],
          ),
          CitedFact(
            statement:
                'Fasting Blood Sugar: 110 mg/dL [Ref: 70 - 99] on 2026-01-15 (Dr. Lal PathLabs)',
            observationId: 'obs-3',
            documentId: 'doc-3',
            pageNum: 1,
            boundingBox: [0.1, 0.2, 0.8, 0.25],
          ),
        ],
        trend: ChatTrendSummary(
          canonicalCode: 'GLUCOSE_FASTING',
          testName: 'Fasting Blood Sugar',
          unit: 'mg/dL',
          deltaFromPrevious: 6.0,
          percentChangeFromPrevious: 5.769,
        ),
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      expect(response.hasLabResults, isTrue);
      expect(response.labSections.length, 1);

      final section = response.labSections.first;
      expect(section.hasCommonReferenceRange, isTrue);
      expect(section.commonReferenceRange, '70 - 99');
      expect(section.readings.length, 3);

      expect(section.readings[0].valueNumeric, 95.0);
      expect(section.readings[0].status, LabStatus.normal);
      expect(section.readings[1].valueNumeric, 104.0);
      expect(section.readings[1].status, LabStatus.aboveRange);
      expect(section.readings[2].valueNumeric, 110.0);
      expect(section.readings[2].status, LabStatus.aboveRange);
    });

    test('Multiple readings with different reference ranges preserves individual ranges', () {
      final msg = ChatMessageEntry(
        id: 'msg-test-diff-ref',
        role: 'assistant',
        content: 'Fasting glucose results across different assays.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement:
                'Fasting Blood Sugar: 95 mg/dL [Ref: 70 - 99] on 2025-02-20 (SRL Diagnostics)',
            observationId: 'obs-1',
            documentId: 'doc-1',
            pageNum: 1,
            boundingBox: [0.1, 0.2, 0.8, 0.25],
          ),
          CitedFact(
            statement:
                'Fasting Blood Sugar: 104 mg/dL [Ref: 74 - 106] on 2025-08-10 (Apollo Diagnostics)',
            observationId: 'obs-2',
            documentId: 'doc-2',
            pageNum: 1,
            boundingBox: [0.1, 0.2, 0.8, 0.25],
          ),
        ],
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      final section = response.labSections.first;

      // When reference ranges differ, hasCommonReferenceRange is false
      expect(section.hasCommonReferenceRange, isFalse);
      expect(section.commonReferenceRange, isNull);

      // Individual ranges are preserved on each reading
      expect(section.readings[0].formattedRefRange, '70 - 99');
      expect(section.readings[1].formattedRefRange, '74 - 106');
    });

    test('Missing reference ranges handled gracefully without crashing', () {
      final msg = ChatMessageEntry(
        id: 'msg-test-no-ref',
        role: 'assistant',
        content: 'Glucose result without printed range.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement: 'Fasting Blood Sugar was 98 mg/dL on 2026-01-15 (Apollo Diagnostics)',
            observationId: 'obs-1',
            documentId: 'doc-1',
            pageNum: 1,
            boundingBox: [0.1, 0.2, 0.8, 0.25],
          ),
        ],
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      final section = response.labSections.first;
      expect(section.hasCommonReferenceRange, isFalse);
      expect(section.readings.first.formattedRefRange, isNull);
      expect(section.readings.first.valueNumeric, 98.0);
    });

    test('Missing source information provides clean fallbacks', () {
      final msg = ChatMessageEntry(
        id: 'msg-test-no-source',
        role: 'assistant',
        content: 'Glucose reading without provider name.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement: 'HbA1c: 6.8%',
            observationId: '',
            documentId: '',
            pageNum: 1,
            boundingBox: [],
          ),
        ],
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      expect(response.sources.length, 1);
      expect(response.sources.first.labName, 'Laboratory Report');
      expect(response.sources.first.formattedCitation, contains('Page 1'));
    });

    test('Invalid or missing dates formats as Undated without breaking sort', () {
      final msg = ChatMessageEntry(
        id: 'msg-test-no-date',
        role: 'assistant',
        content: 'Test with missing date.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement: 'TSH: 2.5 mIU/L (Dr. Lal PathLabs)',
            observationId: 'obs-tsh',
            documentId: 'doc-tsh',
            pageNum: 2,
            boundingBox: [],
          ),
        ],
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      final reading = response.labSections.first.readings.first;
      expect(reading.date, isNull);
      expect(reading.formattedDate, 'Undated');
      expect(response.sources.first.formattedCitation, contains('Undated'));
    });

    test('Trend calculation accurately computes delta between latest two readings', () {
      final msg = ChatMessageEntry(
        id: 'msg-test-trend',
        role: 'assistant',
        content: 'Glucose history across 3 reports.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement:
                'Fasting Blood Sugar: 95 mg/dL on 2025-02-20 (SRL Diagnostics)',
            observationId: 'obs-1',
            documentId: 'doc-1',
            pageNum: 1,
            boundingBox: [],
          ),
          CitedFact(
            statement:
                'Fasting Blood Sugar: 104 mg/dL on 2025-08-10 (Apollo Diagnostics)',
            observationId: 'obs-2',
            documentId: 'doc-2',
            pageNum: 1,
            boundingBox: [],
          ),
          CitedFact(
            statement:
                'Fasting Blood Sugar: 110 mg/dL on 2026-01-15 (Dr. Lal PathLabs)',
            observationId: 'obs-3',
            documentId: 'doc-3',
            pageNum: 1,
            boundingBox: [],
          ),
        ],
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      final trend = response.labSections.first.trend;
      expect(trend, isNotNull);

      // Latest two readings: 104 -> 110 = +6.0 mg/dL
      expect(trend!.delta, 6.0);
      expect(trend.previousValue, 104.0);
      expect(trend.latestValue, 110.0);
      expect(trend.percentChange, closeTo(5.769, 0.01));
      expect(trend.formattedDelta, '+6 mg/dL');

      // Earliest to latest (across all 3 readings): 95 -> 110 = +15.0 mg/dL
      expect(trend.totalReadings, 3);
      expect(trend.earliestValue, 95.0);
      expect(trend.overallDelta, 15.0);
      expect(trend.overallPercentChange, closeTo(15.789, 0.01));
      expect(trend.formattedOverall, contains('Across all 3 readings: 95 → 110 mg/dL · +15'));
    });

    test('Trend calculation with insufficient data (< 2 readings) does not invent trend', () {
      final msg = ChatMessageEntry(
        id: 'msg-test-single',
        role: 'assistant',
        content: 'Single report reading.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement: 'Fasting Blood Sugar: 98 mg/dL on 2026-01-15 (Apollo Diagnostics)',
            observationId: 'obs-1',
            documentId: 'doc-1',
            pageNum: 1,
            boundingBox: [],
          ),
        ],
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      expect(response.hasLabResults, isTrue);
      // Insufficient readings: trend should be null, never invented
      expect(response.hasTrend, isFalse);
      expect(response.labSections.first.trend, isNull);
    });

    test('Zero previous value handled safely without division by zero NaN or Infinity', () {
      final msg = ChatMessageEntry(
        id: 'msg-test-zero',
        role: 'assistant',
        content: 'Zero baseline reading.',
        createdAt: 1770000000000,
        citations: [
          CitedFact(
            statement: 'Troponin: 0 ng/mL on 2026-01-01',
            observationId: 'obs-0',
            documentId: 'doc-0',
            pageNum: 1,
            boundingBox: [],
          ),
          CitedFact(
            statement: 'Troponin: 0.5 ng/mL on 2026-01-02',
            observationId: 'obs-1',
            documentId: 'doc-1',
            pageNum: 1,
            boundingBox: [],
          ),
        ],
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      final trend = response.labSections.first.trend;
      expect(trend, isNotNull);
      expect(trend!.delta, 0.5);
      // percentChange should be null rather than double.infinity or NaN
      expect(trend.percentChange, isNull);
      expect(trend.formattedComparison, '0 → 0.5 ng/mL');
    });

    test('Different measurement units preserved correctly', () {
      const units = ['mg/dL', '%', 'mIU/L', 'g/dL', 'mmol/L'];
      for (final u in units) {
        final reading = LabReadingModel(
          testName: 'Sample Test',
          valueNumeric: 12.5,
          valueText: '12.5',
          unit: u,
          documentId: 'doc-u',
        );
        expect(reading.formattedValue, '12.5 $u');
      }
    });

    test('JSON serialization round-trip maintains full fidelity', () {
      const original = StructuredHealthResponse(
        summary: 'Your glucose levels are steady.',
        labSections: [
          LabTrendSectionModel(
            title: 'Fasting Glucose History',
            unit: 'mg/dL',
            hasCommonReferenceRange: true,
            commonReferenceRange: '70–99 mg/dL',
            readings: [
              LabReadingModel(
                testName: 'Fasting Glucose',
                valueNumeric: 95.0,
                valueText: '95',
                unit: 'mg/dL',
                labName: 'SRL Diagnostics',
                refRangeRaw: '70 - 99',
                status: LabStatus.normal,
                sourceIndex: 1,
                documentId: 'doc-1',
                pageNum: 1,
              ),
              LabReadingModel(
                testName: 'Fasting Glucose',
                valueNumeric: 104.0,
                valueText: '104',
                unit: 'mg/dL',
                labName: 'Apollo Diagnostics',
                refRangeRaw: '70 - 99',
                status: LabStatus.aboveRange,
                sourceIndex: 2,
                documentId: 'doc-2',
                pageNum: 1,
              ),
            ],
            trend: TrendInsightModel(
              comparisonPeriod: 'Between latest 2 readings',
              testName: 'Fasting Glucose',
              unit: 'mg/dL',
              delta: 9.0,
              percentChange: 9.47,
              previousValue: 95.0,
              latestValue: 104.0,
              totalReadings: 2,
            ),
          ),
        ],
        sources: [
          SourceCitationModel(
            index: 1,
            labName: 'SRL Diagnostics',
            pageNum: 1,
            documentId: 'doc-1',
          ),
          SourceCitationModel(
            index: 2,
            labName: 'Apollo Diagnostics',
            pageNum: 1,
            documentId: 'doc-2',
          ),
        ],
        rawText: 'Raw fallback text',
      );

      final json = original.toJson();
      final decodedMsg = ChatMessageEntry(
        id: 'json-msg-1',
        role: 'assistant',
        content: '{"summary": "Your glucose levels are steady.", "sections": []}',
        createdAt: 1770000000000,
      );
      final fromMsg = StructuredHealthResponse.fromMessage(decodedMsg);
      expect(fromMsg.summary, 'Your glucose levels are steady.');

      // Verify deserialization from map
      final restored = StructuredHealthResponse.fromJson(json);
      expect(restored.summary, original.summary);
      expect(restored.labSections.length, 1);
      expect(restored.labSections.first.title, 'Fasting Glucose History');
      expect(restored.labSections.first.readings.length, 2);
      expect(restored.labSections.first.trend?.delta, 9.0);
    });

    test('Conversational messages with no lab results marked as conversational', () {
      final msg = ChatMessageEntry(
        id: 'msg-greet',
        role: 'assistant',
        content: 'Hello! I am Swaiva, your private on-device health companion.',
        createdAt: 1770000000000,
        citations: [],
      );

      final response = StructuredHealthResponse.fromMessage(msg);
      expect(response.isConversational, isTrue);
      expect(response.hasLabResults, isFalse);
      expect(response.hasTrend, isFalse);
      expect(response.hasSources, isFalse);
      expect(response.summary, contains('Swaiva'));
    });
  });
}
