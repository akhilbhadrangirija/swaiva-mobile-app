import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/swaiva_colors.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../vault/presentation/vault_providers.dart';

/// The "Adding to your records · this phone" row (design add sheet and
/// review screens): a small avatar from the stored profile name, then the
/// sentence. [suffix] follows the dot, e.g. "this phone" or the report title.
class AddingToRow extends StatelessWidget {
  final String verb;
  final String suffix;
  const AddingToRow({super.key, required this.verb, required this.suffix});

  /// The stored profile name; empty when there is no provider scope (a bare
  /// widget test) or no name saved.
  static String _name(BuildContext context) {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      return (container
                  .read(databaseProvider)
                  .getSetting('user_profile_name') ??
              '')
          .trim();
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final name = _name(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          SwAvatar(name: name, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 13, color: c.text),
                children: [
                  TextSpan(text: '$verb '),
                  const TextSpan(
                    text: 'your records',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: ' · $suffix'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum NoticeTone { info, warn, neutral }

/// A 13px notice box with a leading icon (design info / amber / outlined
/// boxes on the review screens).
class NoticeBox extends StatelessWidget {
  final String text;
  final IconData icon;
  final NoticeTone tone;
  const NoticeBox({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
    this.tone = NoticeTone.info,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final (fg, bg, border) = switch (tone) {
      NoticeTone.info => (c.cloudFg, c.cloudBg, null),
      NoticeTone.warn => (c.warnFg, c.warnBg, null),
      NoticeTone.neutral => (c.textSoft, c.surface, c.line),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: border == null ? null : Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, height: 1.4, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
