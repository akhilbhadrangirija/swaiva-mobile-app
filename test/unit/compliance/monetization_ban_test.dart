import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PRD QA Checklist: Zero Monetization Artifacts Audit (Section 6)', () {
    final forbiddenKeywords = [
      'in_app_purchase',
      'purchases_flutter',
      'stripe_payment',
      'razorpay',
      'com.android.billingclient',
      'subscription_tier',
      'paywall',
      'feature_gating',
    ];

    // Check pubspec.yaml
    final pubspecFile = File('pubspec.yaml');
    expect(pubspecFile.existsSync(), isTrue);
    final pubspecContent = pubspecFile.readAsStringSync().toLowerCase();

    for (final keyword in forbiddenKeywords) {
      expect(
        pubspecContent.contains(keyword),
        isFalse,
        reason:
            'Forbidden monetization dependency detected in pubspec.yaml: $keyword',
      );
    }

    // Check lib directory
    final libDir = Directory('lib');
    final dartFiles = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

    for (final file in dartFiles) {
      final content = file.readAsStringSync().toLowerCase();
      for (final keyword in forbiddenKeywords) {
        expect(
          content.contains(keyword),
          isFalse,
          reason:
              'Forbidden monetization artifact found in ${file.path}: $keyword',
        );
      }
    }
  });
}
