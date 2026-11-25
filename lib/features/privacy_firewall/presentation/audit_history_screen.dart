import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/security/pii_scrubber.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../../shared/widgets/swaiva_badge.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Screen displaying the immutable local audit history of all Cloud AI disclosures
/// matching the Swaiva HTML reference design.
class AuditHistoryScreen extends ConsumerWidget {
  const AuditHistoryScreen({super.key});

  String _cleanDestination(String provider) {
    if (provider.contains('Cloud Run') ||
        provider.contains('Gemini') ||
        provider.contains('Relay')) {
      return 'Secure Google Cloud AI';
    }
    return provider;
  }

  String _cleanIntent(String rawIntent) {
    final upper = rawIntent.toUpperCase().trim();
    if (upper == 'VISIT_BRIEF' || upper.contains('VISIT')) {
      return 'Doctor Visit Preparation';
    }
    if (upper == 'COMPLEX_QA' ||
        upper.contains('QA') ||
        upper.contains('QUESTION')) {
      return 'Health Question';
    }
    return rawIntent;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final profileId = ref.watch(activeProfileIdProvider);
    final logs = db.getAllConsentLogs(profileId: profileId);
    final dateFormat = DateFormat('dd/MM/yyyy, hh:mm a');

    final c = context.sw;

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Column(
          children: [
            const ScreenBar(
              title: 'Privacy & audit history',
              subtitle: 'Every Privacy Firewall decision, kept on this phone',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
                children: [
                  const PathBanner(
                    tone: PathTone.local,
                    icon: Icons.shield_outlined,
                    text:
                        'Cloud AI only runs when you tap “Approve & Send Once”. '
                        'Both approvals and cancellations are recorded here, '
                        'on your phone.',
                  ),
                  const SizedBox(height: 14),
                  if (logs.isEmpty)
                    const EmptyState(
                      title: 'No disclosures yet',
                      body:
                          'Everything so far has been processed on this '
                          'phone.',
                    )
                  else
                    for (final log in logs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _AuditCard(
                          intent: _cleanIntent(log.queryIntent),
                          approved:
                              log.userDecision == UserDecision.approvedOnce,
                          decision: log.userDecision.value,
                          meta:
                              '${dateFormat.format(DateTime.fromMillisecondsSinceEpoch(log.timestamp))}'
                              ' · ${_cleanDestination(log.destinationProvider)}',
                          hash: log.payloadSha256.length > 16
                              ? '${log.payloadSha256.substring(0, 16)}…'
                              : log.payloadSha256,
                          readable: PiiScrubber.formatPayloadAsUserReadableText(
                            log.disclosedFieldsJson,
                            defaultIntent: log.queryIntent,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One decision: purpose, badge, time and destination, audit hash, and
/// the readable payload behind a disclosure.
class _AuditCard extends StatelessWidget {
  final String intent;
  final bool approved;
  final String decision;
  final String meta;
  final String hash;
  final String readable;
  const _AuditCard({
    required this.intent,
    required this.approved,
    required this.decision,
    required this.meta,
    required this.hash,
    required this.readable,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final mono = TextStyle(
      fontFamily: AppTypography.fontMono,
      fontSize: 11,
      height: 1.5,
      color: c.textMuted,
    );
    return SwTile(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconChip(
                approved ? Icons.cloud_upload_outlined : Icons.block_outlined,
                tone: approved ? IconChipTone.violet : IconChipTone.blue,
                size: 32,
                iconSize: 16,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      intent,
                      style: AppTypography.cardTitle.copyWith(color: c.text),
                    ),
                    const SizedBox(height: 3),
                    Text(meta, style: mono),
                    Text('Audit Hash: $hash', style: mono),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SwaivaBadge(
                text: decision,
                type: approved ? BadgeType.blue : BadgeType.neutral,
              ),
            ],
          ),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 10),
              iconColor: c.textSoft,
              collapsedIconColor: c.textMuted,
              title: Text(
                approved
                    ? 'View what was sent'
                    : 'View what would have been sent',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.link,
                ),
              ),
              children: [
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.surfaceSub,
                    borderRadius: BorderRadius.circular(14),
                    border: c.isLight ? null : Border.all(color: c.line),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      readable,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: c.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
