import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/ai/local_document_extractor.dart';
import '../../../core/database/models/document_entry.dart';
import '../../../core/database/models/observation_entry.dart';
import '../../../shared/widgets/swaiva_icon_button.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Document Provenance Viewer matching the Swaiva HTML reference design.
/// Includes interactive pinch-to-zoom canvas, electric blue bounding-box highlight (`.pg-hl`),
/// multi-page switcher pills, and tap-to-locate citations.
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
                  ? '${summary.observations.length} facts extracted and linked to document!'
                  : 'No numeric lab facts identified in this document.',
            ),
            backgroundColor: summary.observations.isNotEmpty
                ? AppColors.soft
                : AppColors.review,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Extraction notice: $e'),
            backgroundColor: AppColors.high,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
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
    final observations = db.getObservationsForDocument(widget.documentId, profileId: profileId);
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
    final provider = doc?.providerName ?? 'Clinical Laboratory';
    final reportDate = doc?.reportDate != null
        ? DateFormat('dd MMM yyyy')
              .format(DateTime.fromMillisecondsSinceEpoch(doc!.reportDate!))
        : 'Date not detected';
    final totalPages = doc?.pageCount ?? 1;

    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: SwaivaIconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.bright,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$provider · $reportDate · Page $_currentPage',
              style: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 8.5,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SwaivaIconButton(
              icon: const Icon(
                Icons.delete_outline,
                size: 18,
                color: Color(0xFFFFB0A0),
              ),
              onPressed: () => _confirmDeleteDocument(doc),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Page Switcher Row: P1, P2 ... + Zoom button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                ...List.generate(totalPages, (i) {
                  final p = i + 1;
                  final isCurrent = _currentPage == p;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _currentPage = p;
                          _currentBbox = null;
                          _highlightedObservation = null;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? AppColors.blue
                              : const Color(0x0AFFFFFF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isCurrent
                                ? AppColors.blue
                                : const Color(0x1FCADDEF),
                          ),
                        ),
                        child: Text(
                          'P$p',
                          style: TextStyle(
                            fontFamily: AppTypography.fontMono,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: isCurrent
                                ? AppColors.ink
                                : const Color(0xFF869AA9),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                const Spacer(),
                GestureDetector(
                  onTap: _toggleZoom,
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: _isZoomed
                          ? AppColors.blue
                          : const Color(0x0AFFFFFF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x1FCADDEF)),
                    ),
                    child: Icon(
                      Icons.zoom_in_rounded,
                      size: 16,
                      color: _isZoomed
                          ? AppColors.ink
                          : const Color(0xFF869AA9),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Main Page Canvas Area
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.electric),
                  )
                : _error != null
                ? Center(
                    child: Text(
                      'Error decrypting document: $_error',
                      style: const TextStyle(
                        color: AppColors.high,
                        fontSize: 12,
                      ),
                    ),
                  )
                : InteractiveViewer(
                    transformationController: _transformController,
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: AspectRatio(
                          aspectRatio: 1 / 1.414, // A4 ratio
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFFBFCFD),
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x80000000),
                                  blurRadius: 30,
                                  offset: Offset(0, 10),
                                ),
                              ],
                            ),
                            child: _buildDocumentContent(
                              doc,
                              observations,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),

          // Bottom Extracted Facts & Citations List
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: Color(0xFF0F1722),
                border: Border(top: BorderSide(color: Color(0x1FCADDEF))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'EXTRACTED FROM THIS DOCUMENT · TAP TO LOCATE',
                    style: AppTypography.eyebrow,
                  ),
                  const SizedBox(height: 10),

                  if (observations.isEmpty)
                    Row(
                      children: [
                        const Text(
                          'No facts extracted yet.',
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 10,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (doc != null)
                          InkWell(
                            onTap: () => _extractFactsNow(doc),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x266FB1FF),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.electric),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.auto_awesome,
                                    size: 12,
                                    color: AppColors.electric,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'Extract Facts Now',
                                    style: TextStyle(
                                      fontFamily: AppTypography.fontSans,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.electric,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    )
                  else
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: observations.map((obs) {
                          final isHighlighted =
                              _highlightedObservation?.id == obs.id ||
                              (_currentTestName == obs.canonicalCode) ||
                              (widget.testValue != null &&
                                  widget.testValue!.contains(obs.valueText) &&
                                  (_currentTestName == null ||
                                      _currentTestName == obs.canonicalCode));

                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _currentPage = obs.pageNum;
                                  _currentBbox = obs.boundingBox;
                                  _currentTestName = obs.canonicalCode;
                                  _highlightedObservation = obs;
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: isHighlighted
                                      ? AppColors.blue
                                      : const Color(0x146FB1FF),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isHighlighted
                                        ? AppColors.blue
                                        : const Color(0x406FB1FF),
                                    width: isHighlighted ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Text(
                                  '${obs.rawTestName} ${obs.valueText}'
                                  '${obs.unit == null || obs.unit!.isEmpty ? '' : ' ${obs.unit}'}'
                                  ' · p${obs.pageNum}',
                                  style: TextStyle(
                                    fontFamily: AppTypography.fontMono,
                                    fontSize: 11.0,
                                    fontWeight: FontWeight.w600,
                                    color: isHighlighted
                                        ? AppColors.ink
                                        : AppColors.blue,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                // "Correct this value" button when a fact is highlighted
                if (_highlightedObservation != null) ...[
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: () {
                      context
                          .push(
                            '/review-screen',
                            extra: _highlightedObservation,
                          )
                          .then((_) => ref.refresh(documentListProvider));
                    },
                    icon: const Icon(Icons.check_circle_outline, size: 14),
                    label: const Text('Correct this value'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0x14FFFFFF),
                      foregroundColor: AppColors.bright,
                      minimumSize: const Size(double.infinity, 38),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Color(0x24CADDEF)),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

  Widget _buildDocumentContent(
    DocumentEntry? doc,
    List<ObservationEntry> observations,
  ) {
    Widget content;
    final isImage = _decryptedBytes != null &&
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
          final boxW = ((_currentBbox![2] - _currentBbox![0]) * w).clamp(24.0, w);
          final boxH = ((_currentBbox![3] - _currentBbox![1]) * h).clamp(16.0, h);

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
                    color: const Color(0x336FB1FF),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: AppColors.electric,
                      width: 2.0,
                    ),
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

  Widget _buildSimulatedPage(
    DocumentEntry? doc,
    List<ObservationEntry> observations,
  ) {
    final docId = doc?.id;
    final pageObs = observations
        .where((o) => o.pageNum == _currentPage)
        .toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doc?.providerName ?? 'NABL ACCREDITED LABORATORY',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1F4F7D),
                      ),
                    ),
                    const Text(
                      'Clinical Diagnostic Division',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 6.5,
                        color: Color(0xFF7A8A97),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                doc?.reportDate != null
                    ? DateFormat('dd MMM yyyy').format(
                        DateTime.fromMillisecondsSinceEpoch(doc!.reportDate!),
                      )
                    : '',
                style: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 7,
                  color: Color(0xFF7A8A97),
                ),
              ),
            ],
          ),
          const Divider(color: Color(0xFF3479B9), thickness: 1.5, height: 12),

          // Meta
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Patient: Alex R. · 34 Y / M',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 7.5,
                    color: Color(0xFF4A5B69),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Lab ID: #${(docId != null && docId.length >= 8) ? docId.substring(0, 8).toUpperCase() : (docId ?? "").toUpperCase()}',
                style: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 7,
                  color: Color(0xFF4A5B69),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Text(
            doc?.title.toUpperCase() ?? 'DIAGNOSTIC REPORT',
            style: const TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: Color(0xFF1D2A36),
            ),
          ),
          const SizedBox(height: 8),

          // Table Header
          Container(
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE3E9EE))),
            ),
            child: const Row(
              children: [
                Expanded(flex: 3, child: Text('TEST', style: _tblHdrStyle)),
                Expanded(flex: 2, child: Text('RESULT', style: _tblHdrStyle)),
                Expanded(flex: 2, child: Text('UNIT', style: _tblHdrStyle)),
                Expanded(
                  flex: 2,
                  child: Text('REF. RANGE', style: _tblHdrStyle),
                ),
              ],
            ),
          ),

          // Table Rows
          if (pageObs.isEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Encrypted clinical document page verified.',
                  style: TextStyle(fontSize: 8, color: Color(0xFF7A8A97)),
                ),
              ),
            ),
          ] else ...[
            ...pageObs.map((obs) {
              final isHighlighted =
                  _highlightedObservation?.id == obs.id ||
                  (_currentTestName == obs.canonicalCode) ||
                  (widget.testValue != null &&
                      widget.testValue!.contains(obs.valueText) &&
                      (_currentTestName == null ||
                          _currentTestName == obs.canonicalCode));

              final isAbnormal =
                  obs.abnormalFlag == AbnormalFlag.high ||
                  obs.abnormalFlag == AbnormalFlag.low;

              return GestureDetector(
                onTap: () {
                  setState(() {
                    _currentPage = obs.pageNum;
                    _currentBbox = obs.boundingBox;
                    _currentTestName = obs.canonicalCode;
                    _highlightedObservation = obs;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isHighlighted
                        ? const Color(0x1F2F86E6)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                    border: isHighlighted
                        ? Border.all(
                            color: const Color(0x662F86E6),
                            width: 1.0,
                          )
                        : const Border(
                            bottom: BorderSide(color: Color(0xFFF0F4F8)),
                          ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          obs.rawTestName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 7.5,
                            fontWeight: isHighlighted
                                ? FontWeight.w700
                                : FontWeight.normal,
                            color: isHighlighted
                                ? const Color(0xFF1F4F7D)
                                : const Color(0xFF1D2A36),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            key: isHighlighted
                                ? const Key('provenance-highlight-box')
                                : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: isHighlighted
                                  ? const Color(0xFF2F86E6)
                                  : (isAbnormal
                                      ? const Color(0x1FB04A1C)
                                      : Colors.transparent),
                              borderRadius: BorderRadius.circular(3),
                              boxShadow: isHighlighted
                                  ? const [
                                      BoxShadow(
                                        color: Color(0x332F86E6),
                                        blurRadius: 4,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              obs.valueText,
                              style: TextStyle(
                                fontFamily: AppTypography.fontSans,
                                fontSize: 7.5,
                                fontWeight: FontWeight.w800,
                                color: isHighlighted
                                    ? Colors.white
                                    : (isAbnormal
                                        ? const Color(0xFFB04A1C)
                                        : const Color(0xFF1D2A36)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          obs.unit ?? '',
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 7,
                            color: isHighlighted
                                ? const Color(0xFF1D2A36)
                                : const Color(0xFF5D7080),
                            fontWeight: isHighlighted
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          obs.refRangeRaw ?? '',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 7,
                            color: Color(0xFF5D7080),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],

          const Spacer(),
          // Footer
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Swaiva Source Render · AES-256 Vault',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 6.5,
                    color: Color(0xFF9AA8B3),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Page $_currentPage of ${doc?.pageCount ?? 1}',
                style: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 6.5,
                  color: Color(0xFF9AA8B3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static const TextStyle _tblHdrStyle = TextStyle(
    fontFamily: AppTypography.fontSans,
    fontSize: 6.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
    color: Color(0xFF7A8A97),
  );

  void _confirmDeleteDocument(DocumentEntry? doc) {
    if (doc == null) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            decoration: const BoxDecoration(
              color: Color(0xFF10171F),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              border: Border(top: BorderSide(color: Color(0x24CADDEF), width: 1)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Delete this document?',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.bright,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '“${doc.title}” will be removed from your encrypted vault and all citations deleted.',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 11,
                    color: Color(0xFF8CA0B1),
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await ref
                        .read(documentVaultRepositoryProvider)
                        .deleteDocument(doc.id);
                    ref.read(documentListProvider.notifier).refresh();
                    if (mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.delete_forever, size: 16),
                  label: const Text('Delete document'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0x33D9773F),
                    foregroundColor: const Color(0xFFFFB0A0),
                    minimumSize: const Size(double.infinity, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
