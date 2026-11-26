import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/ai/local_document_extractor.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Document Provenance Viewer matching the Swaiva HTML reference design.
/// Pinch-to-zoom page, a box over photos where a value came from, page
/// pills, and tap-to-locate result chips. Laid out like the design's
/// `openDoc`: screen bar, the page on a darker well, results in the dock.
class ProvenanceViewerScreen extends ConsumerStatefulWidget {
  final String documentId;
  final int initialPage;
  final List<double>? highlightBbox;
  final String? testName;
  final String? testValue;

  /// The result to select on opening (e.g. the source tapped in Ask).
  final String? observationId;

  const ProvenanceViewerScreen({
    super.key,
    required this.documentId,
    this.initialPage = 1,
    this.highlightBbox,
    this.testName,
    this.testValue,
    this.observationId,
  });

  @override
  ConsumerState<ProvenanceViewerScreen> createState() =>
      _ProvenanceViewerScreenState();
}

class _ProvenanceViewerScreenState
    extends ConsumerState<ProvenanceViewerScreen> {
  late int _currentPage;
  final TransformationController _transformController =
      TransformationController();
  List<double>? _currentBbox;
  String? _currentTestName;
  ObservationEntry? _highlightedObservation;
  bool _initialSelectionDone = false;

  Uint8List? _decryptedBytes;
  bool _isLoading = true;
  String? _error;
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage;
    _currentBbox = widget.highlightBbox;
    _currentTestName = widget.testName;
    _loadDocument();
  }

  Future<void> _loadDocument() async {
    try {
      final bytes = await ref
          .read(documentVaultRepositoryProvider)
          .getDecryptedDocumentBytes(widget.documentId);
      if (mounted) {
        setState(() {
          _decryptedBytes = Uint8List.fromList(bytes);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _extractFactsNow(DocumentEntry doc) async {
    setState(() => _isLoading = true);
    try {
      final bytes = await ref
          .read(documentVaultRepositoryProvider)
          .getDecryptedDocumentBytes(doc.id);
      final dict = await ref.read(biomarkerDictionaryProvider.future);
      final extractor = LocalDocumentExtractor(dictionary: dict);
      final db = ref.read(databaseProvider);
      final profileId = ref.read(activeProfileIdProvider);

      final summary = await extractor.extractAndSaveDocument(
        docId: doc.id,
        bytes: bytes,
        mimeType: doc.mimeType,
        db: db,
        profileId: profileId,
      );

      ref.read(documentListProvider.notifier).refresh();
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              summary.observations.isNotEmpty
                  ? '${summary.observations.length} results read'
                  : 'No results found',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not read results')));
      }
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _goToPage(int p) {
    setState(() {
      _currentPage = p;
      _currentBbox = null;
      _highlightedObservation = null;
    });
  }

  void _toggleZoom() {
    setState(() {
      _isZoomed = !_isZoomed;
      if (_isZoomed) {
        _transformController.value = Matrix4.diagonal3Values(1.7, 1.7, 1.0);
      } else {
        _transformController.value = Matrix4.identity();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final profileId = ref.watch(activeProfileIdProvider);
    final doc = db.getDocumentById(widget.documentId, profileId: profileId);
    final observations = db.getObservationsForDocument(
      widget.documentId,
      profileId: profileId,
    );
    if (!_initialSelectionDone) {
      _initialSelectionDone = true;
      for (final o in observations) {
        if (o.id == widget.observationId) {
          _highlightedObservation = o;
          _currentPage = o.pageNum;
        }
      }
    }

    final title = doc?.title ?? 'Medical Document';
    final reportDate = doc?.reportDate != null
        ? DateFormat('dd MMM yyyy')
              .format(DateTime.fromMillisecondsSinceEpoch(doc!.reportDate!))
        : 'Date not detected';
    final totalPages = doc?.pageCount ?? 1;

    final c = context.sw;

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenBar(
              title: title,
              subtitle: '$reportDate · decrypted in memory',
              close: true,
              onBack: () => Navigator.pop(context),
              actions: [
                _DeleteButton(onTap: () => _confirmDeleteDocument(doc)),
              ],
            ),

            // Page stepper (only for several pages) and zoom
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  if (totalPages > 1) ...[
                    _StepButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: 'Previous page',
                      onTap: _currentPage > 1
                          ? () => _goToPage(_currentPage - 1)
                          : null,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        '$_currentPage / $totalPages',
                        style: AppTypography.cardSub.copyWith(
                          color: c.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _StepButton(
                      icon: Icons.chevron_right_rounded,
                      tooltip: 'Next page',
                      onTap: _currentPage < totalPages
                          ? () => _goToPage(_currentPage + 1)
                          : null,
                    ),
                  ],
                  const Spacer(),
                  Tooltip(
                    message: _isZoomed ? 'Zoom out' : 'Zoom in',
                    child: _Pill(
                      selected: _isZoomed,
                      onTap: _toggleZoom,
                      child: const Icon(Icons.zoom_in_rounded, size: 16),
                    ),
                  ),
                ],
              ),
            ),

            // The page, on a darker well
            Expanded(
              child: Container(
                color: c.deep,
                child: _isLoading
                    ? Center(child: CircularProgressIndicator(color: c.link))
                    : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Error decrypting document: $_error',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodySmall.copyWith(
                              color: c.textSoft,
                            ),
                          ),
                        ),
                      )
                    : InteractiveViewer(
                        transformationController: _transformController,
                        minScale: 0.8,
                        maxScale: 4.0,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                            child: AspectRatio(
                              aspectRatio: 1 / 1.414, // A4 ratio
                              child: Container(
                                // `.docpage`: a rendered document stays white
                                // paper with dark ink in both themes.
                                decoration: BoxDecoration(
                                  color: _DocInk.paper,
                                  borderRadius: BorderRadius.circular(6),
                                  boxShadow: [
                                    BoxShadow(
                                      color: c.shadow,
                                      blurRadius: c.isLight ? 24 : 30,
                                      offset: Offset(0, c.isLight ? 8 : 10),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: _buildDocumentContent(doc, observations),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ),

            // Results from this document; tap one to find it on the page
            SwDock(
              children: [
                Row(
                  children: [
                    Text(
                      'Results',
                      style: AppTypography.cardTitle.copyWith(color: c.text),
                    ),
                    const SizedBox(width: 8),
                    SwChip('${observations.length}'),
                  ],
                ),
                if (observations.isEmpty)
                  EmptyState(
                    icon: Icons.fact_check_outlined,
                    title: 'No results yet',
                    action: doc == null
                        ? null
                        : SwButton.ghost(
                            'Read results',
                            icon: Icons.auto_awesome,
                            small: true,
                            expand: false,
                            onPressed: () => _extractFactsNow(doc),
                          ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final obs in observations)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _Pill(
                              selected: _isHighlighted(obs),
                              onTap: () => _select(obs),
                              child: Text(
                                '${obs.rawTestName} ${obs.valueText}'
                                '${obs.unit == null || obs.unit!.isEmpty ? '' : ' ${obs.unit}'}'
                                ' · p${obs.pageNum}',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                // "Correct this value" when a result is selected
                if (_highlightedObservation != null)
                  SwButton.ghost(
                    'Correct value',
                    icon: Icons.edit_outlined,
                    small: true,
                    onPressed: () {
                      context
                          .push(
                            '/review-screen',
                            extra: _highlightedObservation,
                          )
                          .then((_) => ref.refresh(documentListProvider));
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool _isHighlighted(ObservationEntry obs) =>
      _highlightedObservation?.id == obs.id ||
      (_currentTestName == obs.canonicalCode) ||
      (widget.testValue != null &&
          widget.testValue!.contains(obs.valueText) &&
          (_currentTestName == null || _currentTestName == obs.canonicalCode));

  void _select(ObservationEntry obs) {
    setState(() {
      _currentPage = obs.pageNum;
      _currentBbox = obs.boundingBox;
      _currentTestName = obs.canonicalCode;
      _highlightedObservation = obs;
    });
  }

  Widget _buildDocumentContent(
    DocumentEntry? doc,
    List<ObservationEntry> observations,
  ) {
    Widget content;
    final isImage =
        _decryptedBytes != null &&
        doc != null &&
        doc.mimeType.startsWith('image/');
    if (isImage) {
      content = Image.memory(
        _decryptedBytes!,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) =>
            _buildSimulatedPage(doc, observations),
      );
    } else {
      content = _buildSimulatedPage(doc, observations);
    }

    // The box marks a position on a photo of the report. The rebuilt page
    // (PDFs, demo reports) has its own layout, so its rows highlight
    // themselves instead; stored positions would not line up with it.
    if (isImage && _currentBbox != null && _currentBbox!.length >= 4) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final left = _currentBbox![0] * w;
          final top = _currentBbox![1] * h;
          final boxW = ((_currentBbox![2] - _currentBbox![0]) * w).clamp(
            24.0,
            w,
          );
          final boxH = ((_currentBbox![3] - _currentBbox![1]) * h).clamp(
            16.0,
            h,
          );

          return Stack(
            children: [
              content,
              Positioned(
                left: left,
                top: top,
                width: boxW,
                height: boxH,
                child: Container(
                  decoration: BoxDecoration(
                    color: _DocInk.boxFill,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: _DocInk.hlBorder, width: 2.0),
                  ),
                ),
              ),
            ],
          );
        },
      );
    }

    return content;
  }

  /// The rebuilt page for PDFs and demo reports (`.docpage` + `.dtab`).
  /// Laid out at a fixed width and scaled down to fit the page box, so long
  /// tables never overflow.
  Widget _buildSimulatedPage(
    DocumentEntry? doc,
    List<ObservationEntry> observations,
  ) {
    final docId = doc?.id;
    final pageObs = observations
        .where((o) => o.pageNum == _currentPage)
        .toList();
    final date = doc?.reportDate != null
        ? DateFormat('dd MMM yyyy')
              .format(DateTime.fromMillisecondsSinceEpoch(doc!.reportDate!))
        : '';
    final labId = (docId != null && docId.length >= 8)
        ? docId.substring(0, 8).toUpperCase()
        : (docId ?? '').toUpperCase();

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 320,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
          child: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 11.5,
              color: _DocInk.ink,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // `.dh`: lab and date, patient on the right
                Container(
                  padding: const EdgeInsets.only(bottom: 8),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: _DocInk.rule, width: 2),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              doc?.providerName ?? 'NABL ACCREDITED LABORATORY',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              date.isEmpty
                                  ? 'Clinical Diagnostic Division'
                                  : 'Report date $date',
                              style: const TextStyle(
                                fontSize: 10,
                                color: _DocInk.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Lab ID #$labId',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 10, height: 1.4),
                      ),
                    ],
                  ),
                ),
                Text(
                  doc?.title ?? 'Diagnostic report',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),

                // `.dtab th`
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: _DocInk.thLine)),
                  ),
                  child: const Row(
                    children: [
                      Expanded(flex: 4, child: Text('TEST', style: _thStyle)),
                      Expanded(flex: 2, child: Text('RESULT', style: _thStyle)),
                      Expanded(flex: 2, child: Text('UNIT', style: _thStyle)),
                      Expanded(
                        flex: 3,
                        child: Text('REF. RANGE', style: _thStyle),
                      ),
                    ],
                  ),
                ),

                if (pageObs.isEmpty)
                  const SizedBox(height: 40)
                else
                  for (final obs in pageObs) _docRow(obs),

                const SizedBox(height: 14),
                Row(
                  children: [
                    const Spacer(),
                    Text(
                      'Page $_currentPage of ${doc?.pageCount ?? 1}',
                      style: const TextStyle(fontSize: 9, color: _DocInk.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One `.dtab` row; the selected one is `.hl` with a `.hltag`.
  Widget _docRow(ObservationEntry obs) {
    final hl = _isHighlighted(obs);
    final flag = switch (obs.abnormalFlag) {
      AbnormalFlag.high => ' H',
      AbnormalFlag.low => ' L',
      _ => '',
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _select(obs),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
        decoration: BoxDecoration(
          color: hl ? _DocInk.hlFill : null,
          border: hl
              ? Border.all(color: _DocInk.hlBorder)
              : const Border(bottom: BorderSide(color: _DocInk.tdLine)),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      obs.rawTestName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (hl)
                    Container(
                      margin: const EdgeInsets.only(left: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: _DocInk.hlTagBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'SOURCE',
                        style: TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 8,
                          fontWeight: FontWeight.w600,
                          color: _DocInk.hlTagFg,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  key: hl ? const Key('provenance-highlight-box') : null,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: obs.valueText,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (flag.isNotEmpty)
                          TextSpan(
                            text: flag,
                            style: const TextStyle(color: _DocInk.abnormal),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: flag.isNotEmpty ? _DocInk.abnormal : _DocInk.ink,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                obs.unit ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                obs.refRangeRaw ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const TextStyle _thStyle = TextStyle(
    fontFamily: AppTypography.fontMono,
    fontSize: 9,
    fontWeight: FontWeight.w600,
    color: _DocInk.muted,
  );

  void _confirmDeleteDocument(DocumentEntry? doc) {
    if (doc == null) return;
    showSwSheet<void>(
      context,
      (ctx) => SwSheet(
        title: 'Delete this document?',
        subtitle: 'Removed from this phone. Answers lose this source.',
        children: [
          const SizedBox(height: 4),
          SwButton.danger(
            'Delete document',
            icon: Icons.delete_forever,
            onPressed: () async {
              Navigator.pop(ctx);
              await ref
                  .read(documentVaultRepositoryProvider)
                  .deleteDocument(doc.id);
              ref.read(documentListProvider.notifier).refresh();
              if (mounted) Navigator.pop(context);
            },
          ),
          const SizedBox(height: 8),
          SwButton.ghost('Keep it', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }
}

/// Colours of the rendered document page. A document looks the same in
/// both themes (white paper, dark ink), so these are fixed on purpose
/// (brief exception), as in the design's `.docpage` / `.dtab` / `.hl`.
class _DocInk {
  _DocInk._();
  static const paper = Color(0xFFFFFFFF);
  static const ink = Color(0xFF2A2D33);
  static const muted = Color(0xFF6B6F76);
  static const rule = Color(0xFF4A4F57);
  static const thLine = Color(0xFFDADCE1);
  static const tdLine = Color(0xFFECEEF1);
  static const hlFill = Color(0x2410B981);
  static const hlBorder = Color(0xFF10B981);
  static const hlTagBg = Color(0xFF047857);
  static const hlTagFg = Color(0xFFFFFFFF);
  static const boxFill = Color(0x2410B981); // box drawn over a photo
  static const abnormal = Color(0xFFB42318);
}

/// Pill used for pages, zoom and result chips: filled with the primary
/// colour when selected; 44px tall tap area.
class _Pill extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  const _Pill({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final fg = selected ? c.onPrimary : c.infoFg;
    final r = BorderRadius.circular(c.isLight ? 16 : 12);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? c.primary : c.infoBg,
              borderRadius: r,
              border: c.isLight
                  ? null
                  : Border.all(color: selected ? c.primary : c.line),
            ),
            child: IconTheme.merge(
              data: IconThemeData(color: fg),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 44px chevron button for the page stepper.
class _StepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  const _StepButton({required this.icon, required this.tooltip, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            icon,
            size: 24,
            color: onTap == null ? c.textMuted.withValues(alpha: 0.4) : c.text,
          ),
        ),
      ),
    );
  }
}

/// Round 44px delete button for the screen bar.
class _DeleteButton extends StatelessWidget {
  final VoidCallback onTap;
  const _DeleteButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Tooltip(
      message: 'Delete document',
      child: Material(
        color: c.isLight ? c.surface : c.tile,
        shape: CircleBorder(
          side: c.isLight ? BorderSide.none : BorderSide(color: c.line),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(Icons.delete_outline, size: 18, color: c.dangerFg),
          ),
        ),
      ),
    );
  }
}
