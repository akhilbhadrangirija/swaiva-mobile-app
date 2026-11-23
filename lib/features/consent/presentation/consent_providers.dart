import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../vault/presentation/vault_providers.dart';
import '../data/consent_repository.dart';

final consentRepositoryProvider = Provider<ConsentRepository>((ref) {
  final repo = ConsentRepository(ref.watch(databaseProvider));
  ref.onDispose(repo.dispose);
  return repo;
});
