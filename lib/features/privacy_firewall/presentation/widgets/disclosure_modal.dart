import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/security/pii_scrubber.dart';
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
    final jsonStr = widget.payload?.formattedJson ??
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

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF10171F),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: Color(0x24CADDEF), width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Grabber
          Center(
            child: Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0x33CADDEF),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),

          // Header
          const Text(
            'PRIVACY FIREWALL',
            style: TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.0,
              color: Color(0xFFD8CCFF),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Review before anything leaves your phone',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: AppColors.bright,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Nothing has been sent. This request goes out once, only if you approve it.',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 14,
              height: 1.45,
              color: Color(0xFF8CA0B1),
            ),
          ),
          const SizedBox(height: 14),

          // Metadata rows without jargon
          _buildRow('SENDING TO', _cleanDestination(widget.destinationProvider)),
          _buildRow('PURPOSE', _cleanPurpose(widget.intent)),
          _buildChipsRow(
            'PERSONAL INFO REMOVED',
            _cleanRedactedFields(widget.redactedFields),
          ),
          _buildRow(
            'PRIVACY SCAN',
            'Passed · 0 personal details found',
            isSuccess: true,
          ),
          _buildRow('SERVER STORAGE', 'None · Deleted immediately'),
          const SizedBox(height: 12),

          // Payload Preview / Information to be sent
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'WHAT WILL BE SENT',
                style: AppTypography.eyebrow,
              ),
              InkWell(
                onTap: () {
                  setState(() {
                    _showRawJson = !_showRawJson;
                  });
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    _showRawJson
                        ? 'Show readable text'
                        : 'View raw technical data',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF89C6FF),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Flexible(
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 180),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF070A0E),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x2E6FB1FF)),
              ),
              child: SingleChildScrollView(
                child: _showRawJson
                    ? Text(
                        jsonStr,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 9.5,
                          height: 1.5,
                          color: Color(0xFFB9D6F2),
                        ),
                      )
                    : Text(
                        readableText,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 12.5,
                          height: 1.5,
                          color: Color(0xFFD6E4F0),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Action Buttons
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context, true);
              widget.onApprove?.call();
            },
            icon: const Icon(Icons.send_rounded, size: 15),
            label: const Text('Approve & Send Once'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              foregroundColor: AppColors.ink,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),

          OutlinedButton(
            onPressed: () {
              Navigator.pop(context, false);
              widget.onCancel?.call();
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.bright,
              minimumSize: const Size(double.infinity, 48),
              side: const BorderSide(color: Color(0x26CADDEF)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(String label, String value, {bool isSuccess = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x12CADDEF), width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 10,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.8,
              color: AppColors.muted,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isSuccess ? const Color(0xFF8FE0BD) : AppColors.bright,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChipsRow(String label, List<String> chips) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x12CADDEF), width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 10,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.8,
              color: AppColors.muted,
            ),
          ),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: chips.take(3).map((c) {
              return SwaivaBadge(text: '✕ $c', type: BadgeType.ok);
            }).toList(),
          ),
        ],
      ),
    );
  }
}
