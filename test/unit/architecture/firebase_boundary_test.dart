import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the privacy architecture:
/// - only `CloudGateway` may import `firebase_ai` (no other path to Gemini);
/// - no Firebase product that stores or transmits health data, and no
///   accounts, is used anywhere.
void main() {
  const gatewayPath = 'lib/core/cloud/cloud_gateway.dart';

  const forbiddenPackages = [
    'cloud_firestore',
    'firebase_database',
    'firebase_analytics',
    'firebase_crashlytics',
    'firebase_messaging',
    'firebase_storage',
    'firebase_auth',
    'firebase_performance',
    'firebase_in_app_messaging',
  ];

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
