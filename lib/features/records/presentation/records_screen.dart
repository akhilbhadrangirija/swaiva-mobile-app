import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/sw_components.dart';
import '../../vault/presentation/document_ingestion_service.dart';

/// The Records tab (Emerald, D-052): add a record, this phone's owner card,
/// the paired family phone and the recently added records. Page 1 of plan
/// 005 fills it in.
class RecordsScreen extends ConsumerWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 180),
      children: [
        const SubviewHeader(eyebrow: 'Your', title: 'Records'),
        const SizedBox(height: 12),
        SwButton(
          'Add a record',
          key: const Key('records-add'),
          icon: Icons.add_rounded,
          onPressed: () => DocumentIngestionService.showAddRecordSheet(
            context: context,
            ref: ref,
            onDone: () => context.go('/timeline'),
          ),
        ),
      ],
    );
  }
}
