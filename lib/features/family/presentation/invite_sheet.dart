import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../shared/widgets/sw_components.dart';
import '../data/family_backend.dart';
import '../data/family_local_store.dart';
import '../domain/pairing_service.dart';
import 'family_providers.dart';

/// Phone A: shows the one-time QR with a countdown and Cancel, and closes
/// with the pair once phone B has scanned it.
class InviteSheet extends ConsumerStatefulWidget {
  final PendingInvite invite;
  const InviteSheet({super.key, required this.invite});

  /// Returns the new pair, or null if cancelled or expired.
  ///
  /// Styled like `showSwSheet`, but it cannot be dismissed by a tap or a
  /// drag: closing must go through Cancel so the invite is deleted.
  static Future<LocalPair?> show(BuildContext context, PendingInvite invite) {
    return showSwSheet<LocalPair>(
      context,
      (_) => InviteSheet(invite: invite),
      dismissible: false,
    );
  }

  @override
  ConsumerState<InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<InviteSheet> {
  StreamSubscription<RemotePair?>? _sub;
  Timer? _tick;
  Duration _left = Duration.zero;
  bool _paired = false;
  bool _completing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _update();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _update());
    final backend = ref.read(familyBackendProvider);
    _sub = backend?.watchPair(widget.invite.hash).listen(
      _onPair,
      onError: (Object _) {},
    );
  }

  /// [_completing] guards against the stream firing again while the pair is
  /// being saved. [_paired] is set only once it is saved.
  Future<void> _onPair(RemotePair? pair) async {
    if (pair == null || _paired || _completing) return;
    _completing = true;
    try {
      final local = await ref
          .read(pairingServiceProvider)
          ?.completeAsInviter(pair);
      _paired = local != null;
      if (mounted && local != null) Navigator.of(context).pop(local);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not finish pairing. Cancel and try again.',
        );
      }
    } finally {
      _completing = false;
    }
  }

  void _update() {
    final left = widget.invite.expiresAt.difference(DateTime.now());
    if (!mounted) return;
    setState(() => _left = left.isNegative ? Duration.zero : left);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _cancel() async {
    try {
      await ref.read(pairingServiceProvider)?.cancelInvite(widget.invite);
    } catch (_) {
      // An expired invite may already be gone.
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final expired = _left == Duration.zero;
    final mm = _left.inMinutes.toString().padLeft(2, '0');
    final ss = (_left.inSeconds % 60).toString().padLeft(2, '0');
    return SwSheet(
      title: 'Ask your family member to scan this',
      subtitle:
          'In Swaiva on their phone: Family › Scan a code. The code works '
          'once.',
      children: [
        const SizedBox(height: 4),
        Center(
          child: Opacity(
            opacity: expired ? 0.25 : 1,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                // Exception: the QR stays dark on white in both themes so
                // any camera can scan it.
                color: Colors.white,
                borderRadius: BorderRadius.circular(c.isLight ? 26 : 20),
              ),
              child: QrImageView(
                key: const ValueKey('pair-qr'),
                data: widget.invite.qrData,
                size: 220,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          expired ? 'This code expired.' : 'Expires in $mm:$ss',
          key: const ValueKey('pair-countdown'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTypography.fontMono,
            fontSize: 14,
            color: expired ? c.textMuted : c.text,
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            key: const ValueKey('pair-error'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: c.dangerFg),
          ),
        ],
        const SizedBox(height: 18),
        SwButton.ghost(
          expired ? 'Close' : 'Cancel',
          key: const ValueKey('pair-cancel'),
          onPressed: _cancel,
        ),
      ],
    );
  }
}
