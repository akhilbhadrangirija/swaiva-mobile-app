import 'package:flutter/foundation.dart';

/// Above or below the range printed on the report. There is deliberately no
/// field for a value.
enum AlertDirection {
  above,
  below;

  static AlertDirection? tryParse(Object? v) =>
      AlertDirection.values.where((d) => d.name == v).firstOrNull;
}

/// One line of a family alert: a test name and a direction. Typed so that a
/// value or a person's name cannot be added (pairing demo plan, phase 4).
@immutable
class AlertItem {
  final String test;
  final AlertDirection direction;

  const AlertItem(this.test, this.direction);

  Map<String, String> toMap() => {'test': test, 'direction': direction.name};

  static AlertItem? fromMap(Object? m) {
    if (m is! Map) return null;
    final test = m['test'];
    final dir = AlertDirection.tryParse(m['direction']);
    if (test is! String || dir == null || !AlertNames.isSafe(test)) return null;
    return AlertItem(test, dir);
  }

  @override
  bool operator ==(Object other) =>
      other is AlertItem && other.test == test && other.direction == direction;

  @override
  int get hashCode => Object.hash(test, direction);

  @override
  String toString() => 'AlertItem($test, ${direction.name})';
}

/// What a family alert carries: no values, no names, no exact dates.
@immutable
class FamilyAlertContent {
  /// Generic label such as "lab report"; never the report title or lab.
  final String reportLabel;

  /// "today", "3 days ago"…
  final String relativeDate;
  final List<AlertItem> items;

  const FamilyAlertContent({
    required this.reportLabel,
    required this.relativeDate,
    required this.items,
  });

  static const int maxItems = 10;
}

/// Test names allowed in an alert: letters, digits and simple punctuation,
/// short, with no digits long enough to be a value or an ID.
class AlertNames {
  AlertNames._();

  static final RegExp _shape = RegExp(r"^[A-Za-z][A-Za-z0-9 ()\-/,.'+]{1,47}$");

  static bool isSafe(String name) =>
      _shape.hasMatch(name) && !RegExp(r'\d{3,}').hasMatch(name);
}
