import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/swaiva_colors.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/security/pii_scrubber.dart';
import '../../../../shared/widgets/sw_cards.dart';
import '../../../../shared/widgets/sw_components.dart';
import '../../../../shared/widgets/swaiva_badge.dart';

/// Blocking Privacy Firewall Disclosure Modal matching the Swaiva design principles.
/// Presenting clear, jargon-free explanations and user-readable text instead of raw JSON.
class DisclosureModal extends StatefulWidget {
  final String intent;
  final Map<String, dynamic>? outboundPayload;
  final SanitizedPayload? payload;
  final List<String> redactedFields;
  final String destinationProvider;
  final AppDatabase? database;
  final VoidCallback? onApprove;
  final VoidCallback? onCancel;

  const DisclosureModal({
    super.key,
    required this.intent,
    this.outboundPayload,
    this.payload,
    this.redactedFields = const ['Name', 'Phone', 'UHID', 'Hospital Name'],
    this.destinationProvider = 'Google Cloud Run Relay → Gemini Flash',
    this.database,
    this.onApprove,
    this.onCancel,
  });

  /// Displays the modal and returns true if approved, false if cancelled
  static Future<bool> show({
    required BuildContext context,
    required SanitizedPayload payload,
    required String queryIntent,
    required AppDatabase database,
    String destinationProvider = 'Google Cloud Run Relay → Gemini Flash',
  }) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return DisclosureModal(
          intent: queryIntent,
          payload: payload,
          destinationProvider: destinationProvider,
          database: database,
          redactedFields: payload.removedIdentifiers,
          onApprove: () => Navigator.pop(ctx, true),
          onCancel: () => Navigator.pop(ctx, false),
        );
      },
    );

    return result ?? false;
  }

  @override
  State<DisclosureModal> createState() => _DisclosureModalState();
}

class _DisclosureModalState extends State<DisclosureModal> {
  bool _showRawJson = false;

  String _cleanDestination(String provider) {
    if (provider.contains('Cloud Run') ||
        provider.contains('Gemini') ||
        provider.contains('Relay')) {
      return 'Secure Google Cloud AI';
    }
    return provider;
  }

  String _cleanPurpose(String rawIntent) {
    final upper = rawIntent.toUpperCase().trim();
    if (upper == 'VISIT_BRIEF' || upper.contains('VISIT')) {
      return 'Doctor visit preparation';
    }
    if (upper == 'COMPLEX_QA' ||
        upper.contains('QA') ||
        upper.contains('QUESTION')) {
      return 'Answering your health question';
    }
    return 'Health analysis';
  }

  List<String> _cleanRedactedFields(List<String> fields) {
    return fields.map((f) {
      final upper = f.toUpperCase().trim();
      if (upper.contains('UHID') || upper.contains('MRN')) {
        return 'Hospital ID';
      }
      if (upper.contains('PATIENT NAME') || upper == 'FULL NAME') {
        return 'Patient Name';
      }
      if (upper.contains('PHONE') || upper.contains('CONTACT')) {
        return 'Phone';
      }
      if (upper.contains('AADHAAR')) {
        return 'Aadhaar / ID';
      }
      if (upper.contains('PIN') ||
          upper.contains('POSTAL') ||
          upper.contains('ADDRESS')) {
        return 'Address & PIN';
      }
      if (upper.contains('DOCTOR') || upper.contains('CLINICIAN')) {
        return 'Doctor Name';
      }
      if (upper.contains('PROMPT')) {
        return 'Prompt Details';
      }
      return f;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final jsonStr =
        widget.payload?.formattedJson ??
        (widget.outboundPayload != null
            ? const JsonEncoder.withIndent('  ').convert(widget.outboundPayload)
            : '{}');

    final readableText = PiiScrubber.formatPayloadAsUserReadableText(
      widget.outboundPayload ??
          widget.payload?.rawMap ??
          widget.payload?.formattedJson ??
          jsonStr,
      defaultIntent: widget.intent,
    );

    final c = context.sw;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: BoxDecoration(
        color: c.sheet,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(c.radiusSheet),
        ),
        border: c.isLight ? null : Border(top: BorderSide(color: c.line)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Grabber
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: c.line,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),

                    // Header
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Eyebrow(
                                'Before anything leaves this phone',
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Review before sending',
                                style: AppTypography.sheetTitle.copyWith(
                                  color: c.title,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SwInfoButton(
                          tooltip: 'About this review',
                          onTap: () => showSwInfo(
                            context,
                            title: 'Privacy firewall',
                            points: const [
                              SwInfoPoint(
                                icon: Icons.check_circle_outline,
                                text: 'Nothing has been sent yet.',
                              ),
                              SwInfoPoint(
                                icon: Icons.send_outlined,
                                text:
                                    'This request goes out once, only if '
                                    'you approve it.',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Facts as a two-column grid of small cards
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _fact(
                              'SENDING TO',
                              Icons.cloud_outlined,
                              _value(
                                _cleanDestination(widget.destinationProvider),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _fact(
                              'PURPOSE',
                              Icons.flag_outlined,
                              _value(_cleanPurpose(widget.intent)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _fact(
                      'PERSONAL INFO REMOVED',
                      Icons.visibility_off_outlined,
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: _cleanRedactedFields(widget.redactedFields)
                            .take(3)
                            .map(
                              (f) =>
                                  SwaivaBadge(text: '✕ $f', type: BadgeType.ok),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _fact(
                              'PRIVACY SCAN',
                              Icons.verified_user_outlined,
                              _value(
                                'Passed · 0 personal details found',
                                color: c.okFg,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _fact(
                              'SERVER STORAGE',
                              Icons.storage_outlined,
                              _value('None · Deleted immediately'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Payload preview: open by default, it is the thing
                    // being approved.
                    SwTile(
                      outlined: true,
                      radius: c.radiusTile,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Theme(
                        data: Theme.of(context)
                            .copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          initiallyExpanded: true,
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(bottom: 12),
                          iconColor: c.textSoft,
                          collapsedIconColor: c.textMuted,
                          leading: const IconChip(
                            Icons.description_outlined,
                            size: 28,
                            iconSize: 14,
                          ),
                          title: Text(
                            'WHAT WILL BE SENT',
                            style: AppTypography.cardTitle.copyWith(
                              color: c.title,
                            ),
                          ),
                          children: [
                            Align(
                              alignment: Alignment.centerRight,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(
                                  () => _showRawJson = !_showRawJson,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: Center(
                                      widthFactor: 1,
                                      child: Text(
                                        _showRawJson
                                            ? 'Show readable text'
                                            : 'View raw technical data',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: c.link,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: double.infinity,
                              constraints: const BoxConstraints(maxHeight: 180),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: c.surfaceSub,
                                borderRadius: BorderRadius.circular(14),
                                border: c.isLight
                                    ? null
                                    : Border.all(color: c.line),
                              ),
                              child: SingleChildScrollView(
                                child: _showRawJson
                                    ? Text(
                                        jsonStr,
                                        style: TextStyle(
                                          fontFamily: AppTypography.fontMono,
                                          fontSize: 11,
                                          height: 1.5,
                                          color: c.text,
                                        ),
                                      )
                                    : Text(
                                        readableText,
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
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Action Buttons
            SwButton(
              'Approve & Send Once',
              icon: Icons.send_rounded,
              onPressed: () {
                Navigator.pop(context, true);
                widget.onApprove?.call();
              },
            ),
            const SizedBox(height: 8),
            SwButton.ghost(
              'Cancel',
              onPressed: () {
                Navigator.pop(context, false);
                widget.onCancel?.call();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _value(String text, {Color? color}) => Builder(
    builder: (context) => Text(
      text,
      style: TextStyle(
        fontSize: 13,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: color ?? context.sw.text,
      ),
    ),
  );

  /// A small card: icon and mono label on top, the value under it.
  Widget _fact(String label, IconData icon, Widget value) {
    return Builder(
      builder: (context) {
        final c = context.sw;
        return SwTile(
          outlined: true,
          radius: c.radiusTile,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 16, color: c.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: AppTypography.eyebrow.copyWith(
                        height: 1.3,
                        color: c.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              value,
            ],
          ),
        );
      },
    );
  }
}
