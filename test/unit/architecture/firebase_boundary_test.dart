import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the privacy architecture:
/// - only `CloudGateway` may import `firebase_ai` (no other path to Gemini);
/// - the pairing demo's Firebase products (anonymous auth, Firestore for
///   pairs and value-free alerts, messaging for the push) are imported only
///   by its two backend files (D-030);
/// - no other Firebase product that stores or transmits health data.
void main() {
  const gatewayPath = 'lib/core/cloud/cloud_gateway.dart';

  const forbiddenPackages = [
    'firebase_database',
    'firebase_analytics',
    'firebase_crashlytics',
    'firebase_storage',
    'firebase_performance',
    'firebase_in_app_messaging',
  ];

  /// Allowed for the pairing demo, and only in these files.
  const familyPackages = {
    'firebase_auth': ['lib/features/family/data/firestore_family_backend.dart'],
    'cloud_firestore': [
      'lib/features/family/data/firestore_family_backend.dart',
    ],
    'firebase_messaging': ['lib/features/family/data/family_push.dart'],
  };

  List<File> dartFilesUnder(String dir) => Directory(dir)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  String rel(File f) => f.path.replaceAll(r'\', '/');

  test('only CloudGateway imports package:firebase_ai', () {
    final offenders = dartFilesUnder('lib')
        .where((f) => rel(f) != gatewayPath)
        .where((f) => f.readAsStringSync().contains('package:firebase_ai/'))
        .map(rel)
        .toList();
    expect(offenders, isEmpty,
        reason: 'All Gemini calls must go through $gatewayPath');
  });

  test('no forbidden Firebase products are imported in lib/', () {
    final offenders = <String>[];
    for (final f in dartFilesUnder('lib')) {
      final src = f.readAsStringSync();
      for (final pkg in forbiddenPackages) {
        if (src.contains('package:$pkg/')) offenders.add('${rel(f)} -> $pkg');
      }
    }
    expect(offenders, isEmpty);
  });

  test('pairing demo Firebase packages stay inside the family backend', () {
    final offenders = <String>[];
    for (final f in dartFilesUnder('lib')) {
      final src = f.readAsStringSync();
      familyPackages.forEach((pkg, allowed) {
        if (src.contains('package:$pkg/') && !allowed.contains(rel(f))) {
          offenders.add('${rel(f)} -> $pkg');
        }
      });
    }
    expect(offenders, isEmpty);
  });

  test('no forbidden Firebase products are direct dependencies', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final pkg in forbiddenPackages) {
      expect(
        RegExp('^\\s+$pkg:', multiLine: true).hasMatch(pubspec),
        isFalse,
        reason: '$pkg must not be a direct dependency',
      );
    }
  });

  test('Firebase config files are git-ignored, not committed', () {
    final ignore = File('.gitignore').readAsStringSync();
    expect(ignore, contains('android/app/google-services.json'));
    expect(ignore, contains('lib/firebase_options.dart'));
  });
}
