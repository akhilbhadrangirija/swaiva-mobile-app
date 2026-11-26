import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/security/pii_scrubber.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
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
    final dateFormat = DateFormat('d MMM, hh:mm a');
    final sent = logs
        .where((l) => l.userDecision == UserDecision.approvedOnce)
        .length;

    final c = context.sw;

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Column(
          children: [
            const ScreenBar(title: 'Audit history'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
                children: [
                  const PathBanner(
                    tone: PathTone.local,
                    icon: Icons.shield_outlined,
                    text: 'Cloud runs only when you approve; all logged here.',
                  ),
                  const SizedBox(height: 12),
                  if (logs.isEmpty)
                    const EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Nothing sent yet',
                    )
                  else ...[
                    SwCardGrid(
                      children: [
                        SwStatCard(
                          value: '$sent',
                          label: 'Sent',
                          icon: Icons.cloud_upload_outlined,
                        ),
                        SwStatCard(
                          value: '${logs.length - sent}',
                          label: 'Cancelled',
                          icon: Icons.block_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (final log in logs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _AuditCard(
                          intent: _cleanIntent(log.queryIntent),
                          approved:
                              log.userDecision == UserDecision.approvedOnce,
                          date: dateFormat.format(
                            DateTime.fromMillisecondsSinceEpoch(log.timestamp),
                          ),
                          destination: _cleanDestination(
                            log.destinationProvider,
                          ),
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One decision: purpose and chips on the card; destination, audit hash and
/// the readable payload behind the expander.
class _AuditCard extends StatelessWidget {
  final String intent;
  final bool approved;
  final String date;
  final String destination;
  final String hash;
  final String readable;
  const _AuditCard({
    required this.intent,
    required this.approved,
    required this.date,
    required this.destination,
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
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconChip(
                approved ? Icons.cloud_upload_outlined : Icons.block_outlined,
                tone: approved ? IconChipTone.violet : IconChipTone.blue,
                size: 32,
                iconSize: 16,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  intent,
                  style: AppTypography.cardTitle.copyWith(color: c.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              SwStatusChip(date, icon: Icons.schedule_outlined),
              SwStatusChip(
                approved ? 'Sent' : 'Cancelled',
                tone: approved ? SwTone.info : SwTone.neutral,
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
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('$destination\nAudit Hash: $hash', style: mono),
                  ),
                ),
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
