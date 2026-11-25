import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// D-038: screens take colours from `context.sw` so both themes work. Raw
/// colour literals are allowed only in the theme itself and in the few
/// places that must look the same in both themes (rendered document pages,
/// the PDF preview, the QR code, fixed decoration).
void main() {
  final dartFiles = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('no screen uses the old dark-only AppColors', () {
    expect(File('lib/app/theme/app_colors.dart').existsSync(), isFalse);
    for (final f in dartFiles) {
      expect(
        f.readAsStringSync().contains('AppColors'),
        isFalse,
        reason: f.path,
      );
    }
  });

  test('raw colour literals stay in the theme and the listed exceptions', () {
    const allowed = {
      'lib/app/theme/swaiva_colors.dart',
      // Dark-only decoration inside `c.isLight` branches (gradients, rings).
      'lib/app/router/app_shell.dart',
      'lib/features/home/presentation/home_screen.dart',
      'lib/features/onboarding/presentation/onboarding_screen.dart',
      'lib/shared/widgets/sw_components.dart',
      'lib/shared/widgets/dashed_rrect_painter.dart',
      // White paper in both themes: document page, PDF preview.
      'lib/features/provenance_viewer/presentation/provenance_viewer_screen.dart',
      'lib/features/qa/presentation/ask_prep_screen.dart',
    };
    final literal = RegExp(r'Color\(0x[0-9A-Fa-f]{8}\)');
    for (final f in dartFiles) {
      final path = f.path.replaceAll(r'\', '/');
      if (allowed.contains(path)) continue;
      expect(
        literal.hasMatch(f.readAsStringSync()),
        isFalse,
        reason: '$path: use a SwaivaColors token',
      );
    }
  });

  test('on-screen text is at least 11 (D-040)', () {
    // The PDF brief and the mock report page in the source viewer are
    // printed paper, not app UI. The logo's tagline is part of the logo.
    const allowed = {
      'lib/features/appointment_prep/domain/visit_brief_service.dart',
      'lib/features/provenance_viewer/presentation/provenance_viewer_screen.dart',
    };
    final small = RegExp(r'fontSize:\s*([0-9]+(?:\.[0-9]+)?)\s*[,)]');
    for (final f in dartFiles) {
      final path = f.path.replaceAll(r'\', '/');
      if (allowed.contains(path)) continue;
      for (final m in small.allMatches(f.readAsStringSync())) {
        final size = double.parse(m.group(1)!);
        if (path == 'lib/app/router/app_shell.dart' && size == 7) continue;
        expect(size, greaterThanOrEqualTo(11), reason: '$path: ${m.group(0)}');
      }
    }
  });
}
