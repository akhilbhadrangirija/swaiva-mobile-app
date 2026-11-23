import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/security/pii_scrubber.dart';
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

    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Privacy & audit history',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.bright,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Every Privacy Firewall decision, kept on this phone',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 12,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Shield Banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0x1F3D9A7A), // rgba(61, 154, 122, 0.12)
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 16,
                    color: Color(0xFF8FE0BD),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Cloud AI only runs when you tap “Approve & Send Once”. Both approvals and cancellations are recorded here, on your phone.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 12,
                        height: 1.45,
                        color: Color(0xFF8FE0BD),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (logs.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0x24CADDEF)),
                ),
                child: const Center(
                  child: Text(
                    'No disclosures yet. Everything so far has been processed on this phone.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 14,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                ),
              )
            else
              ...logs.map((log) {
                final isApproved =
                    log.userDecision == UserDecision.approvedOnce;
                final dateStr = dateFormat.format(
                  DateTime.fromMillisecondsSinceEpoch(log.timestamp),
                );

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceGlass,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x1ACADDEF)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top Row: Intent + Status Badge
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _cleanIntent(log.queryIntent),
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.bright,
                            ),
                          ),
                          SwaivaBadge(
                            text: log.userDecision.value,
                            type: isApproved
                                ? BadgeType.blue
                                : BadgeType.neutral,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),

                      // Timestamp & Destination
                      Text(
                        '$dateStr · ${_cleanDestination(log.destinationProvider)}',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 9,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 2),

                      // Audit Hash
                      Text(
                        'Audit Hash: ${log.payloadSha256.length > 16 ? "${log.payloadSha256.substring(0, 16)}…" : log.payloadSha256}',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 8,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Collapsible details (readable text)
                      Theme(
                        data: Theme.of(context)
                            .copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: EdgeInsets.zero,
                          title: Text(
                            isApproved
                                ? 'View what was sent'
                                : 'View what would have been sent',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontSans,
                              fontSize: 12,
                              color: AppColors.softText,
                            ),
                          ),
                          children: [
                            Container(
                              width: double.infinity,
                              constraints: const BoxConstraints(maxHeight: 200),
                              margin: const EdgeInsets.only(top: 6),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF070A0E),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0x2E6FB1FF),
                                ),
                              ),
                              child: SingleChildScrollView(
                                child: Text(
                                  PiiScrubber.formatPayloadAsUserReadableText(
                                    log.disclosedFieldsJson,
                                    defaultIntent: log.queryIntent,
                                  ),
                                  style: const TextStyle(
                                    fontFamily: AppTypography.fontSans,
                                    fontSize: 12,
                                    height: 1.5,
                                    color: Color(0xFFD6E4F0),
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
              }),
          ],
        ),
      ),
    );
  }
}
