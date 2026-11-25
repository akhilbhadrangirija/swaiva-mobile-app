import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bumped by the Home "Visit brief" tile; Ask opens the brief when it
/// changes (the brief lives inside the Ask screen).
final visitBriefRequestProvider = StateProvider<int>((ref) => 0);
