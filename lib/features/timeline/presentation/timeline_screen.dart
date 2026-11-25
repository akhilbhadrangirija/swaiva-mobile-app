import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_typography.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/ai/local_document_extractor.dart';
import '../../../core/database/models/document_entry.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../../shared/widgets/sw_components.dart';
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

    final c = context.sw;
    final pillIndex = isAbnormalOnly
        ? _filters.indexOf('Out of range')
        : _filters.indexWhere((f) =>
              f != 'Out of range' && _mapFilterToDbChip(f) == selectedFilter);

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
                  color: c.infoBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.infoFg,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _extractingStatus,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.infoFg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // `.subview` heading
            const SubviewHeader(
              eyebrow: 'CONNECTED HISTORY',
              title: 'Your health,\n',
              titleEm: 'over time.',
              lede: 'Every record as part of one connected story.',
            ),

            // `.filters`
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 12),
              child: FilterPills(
                labels: _filters,
                selected: pillIndex < 0 ? 0 : pillIndex,
                onSelected: (i) {
                  final filter = _filters[i];
                  if (filter == 'Out of range') {
                    ref.read(abnormalOnlyFilterProvider.notifier).state =
                        !isAbnormalOnly;
                  } else {
                    ref.read(abnormalOnlyFilterProvider.notifier).state = false;
                    ref.read(selectedFilterChipProvider.notifier).state =
                        _mapFilterToDbChip(filter);
                  }
                  ref.read(documentListProvider.notifier).refresh();
                },
              ),
            ),

            // `.search`
            Container(
              decoration: BoxDecoration(
                color: c.isLight ? c.surface : c.field,
                borderRadius: BorderRadius.circular(16),
                border: c.isLight ? null : Border.all(color: c.line),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim();
                  });
                },
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 13.5,
                  color: c.text,
                ),
                decoration: InputDecoration(
                  hintText: 'Search tests, labs, medicines…',
                  hintStyle: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 13.5,
                    color: c.textMuted,
                  ),
                  prefixIcon: Icon(
                    Icons.search,
                    size: 16,
                    color: c.textMuted,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: Icon(
                            Icons.clear,
                            size: 16,
                            color: c.textMuted,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Document Feed or Empty State
            if (filteredDocs.isEmpty)
              _buildEmptyState(context, _searchQuery.isNotEmpty)
            else
              ...groupedDocuments.keys.map((monthKey) {
                final docsInMonth = groupedDocuments[monthKey]!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // `.month`
                    Padding(
                      padding: const EdgeInsets.only(
                        top: 16,
                        bottom: 8,
                        left: 4,
                      ),
                      child: Eyebrow(monthKey),
                    ),

                    // `.mrec` rows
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

  /// `.empty`. [isSearch] = a search is typed and nothing matches it.
  Widget _buildEmptyState(BuildContext context, bool isSearch) {
    if (isSearch) {
      return const Padding(
        padding: EdgeInsets.only(top: 14),
        child: EmptyState(
          title: 'Nothing matches',
          body: 'Try a test name, lab or medicine.',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: EmptyState(
        title: 'Your Health Timeline is Clean',
        body: 'No records yet. Tap + to scan or upload your first report, '
            'or load sample records to test.',
        action: SwButton(
          'Load Sample Lab Reports',
          icon: Icons.dataset_outlined,
          small: true,
          expand: false,
          onPressed: () async {
            await ref.read(documentListProvider.notifier).seedDemoData();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Sample lab reports loaded into vault!'),
                ),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _confirmDeleteDocument(DocumentEntry doc) async {
    await showSwSheet<void>(
      context,
      (ctx) {
        return SwSheet(
          title: 'Delete this document?',
          subtitle:
              '“${doc.title}” and its linked clinical facts will be permanently removed from the vault. Citations that point to it will disappear.',
          children: [
            const SizedBox(height: 4),
            SwButton.danger(
              'Delete document',
              icon: Icons.delete_outline,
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
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 8),
            SwButton.ghost('Cancel', onPressed: () => Navigator.pop(ctx)),
          ],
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
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Extraction failed: $e'),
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
