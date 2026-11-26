import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/database/models/consent_record.dart';
import '../../../core/database/models/send_log_entry.dart';
import '../../../core/security/pii_scrubber.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../consent/domain/purpose_copy.dart';
import '../../privacy_center/presentation/cloud_privacy_section.dart'
    show SendLogRow;
import '../../vault/presentation/vault_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Send log (design `AuditLog`): every cloud call, newest first, filtered by
/// purpose and grouped Today / Earlier; below it the older disclosure
/// decisions. Shows only stored metadata, never what was sent.
class AuditHistoryScreen extends ConsumerStatefulWidget {
  const AuditHistoryScreen({super.key});

  @override
  ConsumerState<AuditHistoryScreen> createState() => _AuditHistoryScreenState();
}

class _AuditHistoryScreenState extends ConsumerState<AuditHistoryScreen> {
  int _filter = 0;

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
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final profileId = ref.watch(activeProfileIdProvider);
    final logs = db.getAllConsentLogs(profileId: profileId);
    final sendLog = db.getSendLog(profileId: profileId);
    final dateFormat = DateFormat('d MMM, hh:mm a');
    final sent = logs
        .where((l) => l.userDecision == UserDecision.approvedOnce)
        .length;

    const purposes = ConsentPurpose.gemini;
    final labels = [
      'All',
      for (final p in purposes) PurposeCopy.of(p).switchLabel,
    ];
    final selected = _filter.clamp(0, labels.length - 1);
    final shown = selected == 0
        ? sendLog
        : [
            for (final e in sendLog)
              if (e.purpose == purposes[selected - 1]) e,
          ];
    final startOfToday = DateTime.now().copyWith(
      hour: 0,
      minute: 0,
      second: 0,
      millisecond: 0,
      microsecond: 0,
    );
    bool isToday(SendLogEntry e) =>
        e.sentAt >= startOfToday.millisecondsSinceEpoch;
    final today = [
      for (final e in shown)
        if (isToday(e)) e,
    ];
    final earlier = [
      for (final e in shown)
        if (!isToday(e)) e,
    ];

    final c = context.sw;

    Widget group(String title, List<SendLogEntry> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupTitle(title),
        SwCard(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const SwFadeDivider(),
                SendLogRow(entry: rows[i]),
              ],
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        child: Column(
          children: [
            const ScreenBar(title: 'Send log'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                children: [
                  const SubviewHeader(
                    eyebrow: 'Every cloud call',
                    title: 'Send log',
                    lede:
                        'The log records what each call was for and how much '
                        'was sent. It never stores the text that was sent.',
                  ),
                  const SizedBox(height: 8),
                  const PathBanner(
                    tone: PathTone.local,
                    icon: Icons.shield_outlined,
                    text: 'Cloud runs only when you approve; all logged here.',
                  ),
                  const SizedBox(height: 14),
                  if (sendLog.isNotEmpty) ...[
                    FilterPills(
                      labels: labels,
                      selected: selected,
                      onSelected: (i) => setState(() => _filter = i),
                    ),
                    if (today.isNotEmpty) group('Today', today),
                    if (earlier.isNotEmpty) group('Earlier', earlier),
                    if (shown.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 16),
                        child: EmptyState(
                          icon: Icons.cloud_off_outlined,
                          title: 'No calls for this purpose',
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Model name comes from the app\u2019s remote '
                        'configuration and is logged with each call.',
                        style: AppTypography.cardSub.copyWith(
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ],
                  if (sendLog.isEmpty && logs.isEmpty)
                    const EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Nothing sent yet',
                    ),
                  if (logs.isNotEmpty) ...[
                    const GroupTitle('Disclosure decisions'),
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
