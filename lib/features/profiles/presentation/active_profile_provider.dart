import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/models/profile_entry.dart';

/// The profile whose timeline, answers and visit brief are shown. Every
/// profile-scoped provider watches this, so switching rebuilds them with the
/// new id. Milestone 3 adds the switcher UI and persistence.
final activeProfileIdProvider = StateProvider<int>((ref) => ProfileIds.self);
