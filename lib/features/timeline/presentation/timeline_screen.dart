import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/ai/local_document_extractor.dart';
import '../../../core/database/models/document_entry.dart';
import '../../vault/presentation/vault_providers.dart';
import 'widgets/timeline_document_card.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Primary Destination: Connected Health History & Memory Timeline
class TimelineScreen extends ConsumerStatefulWidget {
  const TimelineScreen({super.key});

  @override
  ConsumerState<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends ConsumerState<TimelineScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isExtracting = false;
  String _extractingStatus = '';

  final List<String> _filters = [
    'All',
    'Labs',
    'Meds',
    'Visits & discharge',
    'Out of range',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(documentListProvider);
    final selectedFilter = ref.watch(selectedFilterChipProvider);
    final isAbnormalOnly = ref.watch(abnormalOnlyFilterProvider);
    final db = ref.watch(databaseProvider);
    final profileId = ref.watch(activeProfileIdProvider);

    // Apply client-side search query across title, provider, and extracted observations/meds
    final filteredDocs = _searchQuery.isEmpty
        ? documents
        : documents.where((d) {
            final q = _searchQuery.toLowerCase().trim();
            if (d.title.toLowerCase().contains(q) ||
                (d.providerName?.toLowerCase().contains(q) ?? false)) {
              return true;
            }
            final obs = db.getObservationsForDocument(d.id, profileId: profileId);
            if (obs.any((o) =>
                o.rawTestName.toLowerCase().contains(q) ||
                o.canonicalCode.toLowerCase().contains(q) ||
                '${o.valueText} ${o.unit ?? ""}'.toLowerCase().contains(q))) {
              return true;
            }
            final meds = db.getMedicationsForDocument(d.id, profileId: profileId);
            return meds.any((m) =>
                m.drugNameRaw.toLowerCase().contains(q) ||
                (m.genericName?.toLowerCase().contains(q) ?? false));
          }).toList();

    // Group documents by Month/Year
    final groupedDocuments = <String, List<DocumentEntry>>{};
    final monthFormat = DateFormat('MMMM yyyy');

    for (final doc in filteredDocs) {
      final date = doc.reportDate != null
          ? DateTime.fromMillisecondsSinceEpoch(doc.reportDate!)
          : DateTime.fromMillisecondsSinceEpoch(doc.importedAt);
      final key = monthFormat.format(date);
      groupedDocuments.putIfAbsent(key, () => []).add(doc);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Extracting progress notification
            if (_isExtracting) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x1F6FB1FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.electric),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.electric,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _extractingStatus,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.bright,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Top Header: Eyebrow + Title + Subtitle
            const Text('CONNECTED HISTORY', style: AppTypography.eyebrow),
            const SizedBox(height: 6),
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 35,
                  fontWeight: FontWeight.w500,
                  height: 1.06,
                  letterSpacing: -1.8,
                  color: Color(0xFFEEF7FF),
                ),
                children: [
                  TextSpan(text: 'Your health,\n'),
                  TextSpan(
                    text: 'over time.',
                    style: TextStyle(
                      color: Color(0xFF89C6FF),
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Explore every record as part of one connected story.',
              style: TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 14,
                height: 1.5,
                color: Color(0xFF8CA0B1),
              ),
            ),
            const SizedBox(height: 16),

            // Filter Chips (Pills)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _filters.map((filter) {
                  final isSelected = filter == 'Out of range'
                      ? isAbnormalOnly
                      : (selectedFilter == _mapFilterToDbChip(filter) &&
                            !isAbnormalOnly);

                  return Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: GestureDetector(
                      onTap: () {
                        if (filter == 'Out of range') {
                          ref.read(abnormalOnlyFilterProvider.notifier).state =
                              !isAbnormalOnly;
                        } else {
                          ref.read(abnormalOnlyFilterProvider.notifier).state =
                              false;
                          ref.read(selectedFilterChipProvider.notifier).state =
                              _mapFilterToDbChip(filter);
                        }
                        ref.read(documentListProvider.notifier).refresh();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.blue
                              : const Color(0x0AFFFFFF),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.blue
                                : const Color(0x1FCADDEF),
                          ),
                        ),
                        child: Text(
                          filter,
                          style: TextStyle(
                            fontFamily: AppTypography.fontSans,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: isSelected
                                ? AppColors.ink
                                : const Color(0xFF869AA9),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // Search Bar
            Container(
              decoration: BoxDecoration(
                color: const Color(0x0AFFFFFF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x1FCADDEF)),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim();
                  });
                },
                style: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 14,
                  color: AppColors.bright,
                ),
                decoration: InputDecoration(
                  hintText: 'Search labs, tests, medicines…',
                  hintStyle: const TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 14,
                    color: AppColors.muted,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 16,
                    color: AppColors.muted,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.clear,
                            size: 16,
                            color: AppColors.muted,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Document Feed or Empty State
            if (filteredDocs.isEmpty)
              _buildEmptyState(context)
            else
              ...groupedDocuments.keys.map((monthKey) {
                final docsInMonth = groupedDocuments[monthKey]!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Month Label
                    Padding(
                      padding: const EdgeInsets.only(
                        top: 14,
                        bottom: 8,
                        left: 4,
                      ),
                      child: Text(
                        monthKey.toUpperCase(),
                        style: const TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 9,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 1.08,
                          color: AppColors.muted,
                        ),
                      ),
                    ),

                    // Document List
                    ...docsInMonth.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final doc = entry.value;
                      final isLast = idx == docsInMonth.length - 1;
                      final observations = db.getObservationsForDocument(
                        doc.id,
                        profileId: profileId,
                      );

                      return TimelineDocumentCard(
                        document: doc,
                        observations: observations,
                        isLastInGroup: isLast,
                        onExtractTap: () => _extractFactsForDocument(doc),
                        onDeleteTap: () => _confirmDeleteDocument(doc),
                        onTap: () {
                          context.push(
                            '/provenance-viewer',
                            extra: {'documentId': doc.id, 'initialPage': 1},
                          );
                        },
                        onObservationTap: (obs) {
                          if (obs.confidence < 0.85 && !obs.isUserVerified) {
                            context.push('/review-screen', extra: obs).then((
                              _,
                            ) {
                              ref.read(documentListProvider.notifier).refresh();
                            });
                          } else {
                            context.push(
                              '/provenance-viewer',
                              extra: {
                                'documentId': doc.id,
                                'initialPage': obs.pageNum,
                                'highlightBbox': obs.boundingBox,
                                'testName': obs.canonicalCode,
                                'observationId': obs.id,
                                'testValue':
                                    '${obs.valueText} ${obs.unit ?? ""}',
                              },
                            );
                          }
                        },
                      );
                    }),
                  ],
                );
              }),
          ],
        ),
      ),
    );
  }

  String _mapFilterToDbChip(String filter) {
    switch (filter) {
      case 'Labs':
        return 'Lab Reports';
      case 'Meds':
        return 'Prescriptions';
      case 'Visits & discharge':
        return 'Discharge Summaries';
      default:
        return 'All';
    }
  }

  Widget _buildEmptyState(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: const Color(0x08FFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x1FCADDEF)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: Color(0x1F6FB1FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.history_edu_outlined,
              size: 32,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Your Health Timeline is Clean',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.bright,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'No records yet. Tap + to scan or upload your first report, or load sample records to test.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 14,
              height: 1.5,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () async {
              await ref.read(documentListProvider.notifier).seedDemoData();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Sample lab reports loaded into vault!'),
                    backgroundColor: AppColors.soft,
                  ),
                );
              }
            },
            icon: const Icon(Icons.dataset_outlined, size: 16),
            label: const Text('Load Sample Lab Reports'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              foregroundColor: AppColors.ink,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontFamily: AppTypography.fontSans,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteDocument(DocumentEntry doc) async {
    await showModalBottomSheet<void>(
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: const Color(0x33CADDEF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const Text(
                  'Delete this document?',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: AppColors.bright,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '“${doc.title}” and its linked clinical facts will be permanently removed from the vault. Citations that point to it will disappear.',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 14,
                    height: 1.5,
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
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Document and linked facts deleted.'),
                          backgroundColor: AppColors.soft,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Delete Document'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0x33D9773F),
                    foregroundColor: const Color(0xFFFFB0A0),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: Color(0x4DD9773F)),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.softText,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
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

  Future<void> _extractFactsForDocument(DocumentEntry doc) async {
    setState(() {
      _isExtracting = true;
      _extractingStatus = 'Extracting facts from "${doc.title}"...';
    });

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
      final factCount = summary.observations.length;

      ref.read(documentListProvider.notifier).refresh();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              factCount > 0
                  ? 'Extracted $factCount lab facts from "${doc.title}"!'
                  : 'No numeric lab facts identified in "${doc.title}".',
            ),
            backgroundColor: factCount > 0 ? AppColors.soft : AppColors.review,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Extraction failed: $e'),
            backgroundColor: AppColors.high,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isExtracting = false;
          _extractingStatus = '';
        });
      }
    }
  }
}
