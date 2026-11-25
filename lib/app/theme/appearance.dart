import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../features/vault/presentation/vault_providers.dart';

/// Light, dark or follow the phone (D-038). Stored in `app_settings`.
enum Appearance {
  system('system', ThemeMode.system, 'System'),
  light('light', ThemeMode.light, 'Light'),
  dark('dark', ThemeMode.dark, 'Dark');

  final String value;
  final ThemeMode mode;
  final String label;
  const Appearance(this.value, this.mode, this.label);

  static Appearance parse(String? value) => Appearance.values.firstWhere(
    (a) => a.value == value,
    orElse: () => Appearance.system,
  );
}

class AppearanceStore {
  static const key = 'appearance';

  final AppDatabase db;
  AppearanceStore(this.db);

  Appearance read() => Appearance.parse(db.getSetting(key));
  void save(Appearance a) => db.setSetting(key, a.value);
}

class AppearanceNotifier extends StateNotifier<Appearance> {
  final AppearanceStore? _store;

  AppearanceNotifier(this._store) : super(_store?.read() ?? Appearance.system);

  void set(Appearance a) {
    _store?.save(a);
    state = a;
  }
}

final appearanceProvider =
    StateNotifierProvider<AppearanceNotifier, Appearance>((ref) {
      AppearanceStore? store;
      try {
        store = AppearanceStore(ref.watch(databaseProvider));
      } catch (_) {
        // No database (some widget tests): follow the phone.
      }
      return AppearanceNotifier(store);
    });
