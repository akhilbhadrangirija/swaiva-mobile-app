import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../../app/config/app_constants.dart';
import '../../../app/theme/app_typography.dart';
import '../../../app/theme/appearance.dart';
import '../../../app/theme/swaiva_colors.dart';
import '../../../core/ai/local_ai_model_manager.dart';
import '../../../core/ai/writer/writer_preference.dart';
import '../../../core/ai/writer/writer_providers.dart';
import '../../../core/ai/writer/writer_selector.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/security/app_lock_provider.dart';
import '../../../shared/widgets/sw_cards.dart';
import '../../../shared/widgets/sw_components.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../family/presentation/family_providers.dart';
import '../../privacy_center/presentation/answer_writer_section.dart';
import '../../privacy_center/presentation/cloud_privacy_section.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Privacy Center ("You"), following the design's `renderYou`: heading,
/// privacy visual, this phone's AI path, then the settings groups.
class PrivacyVaultCenterScreen extends ConsumerStatefulWidget {
  const PrivacyVaultCenterScreen({super.key});

  @override
  ConsumerState<PrivacyVaultCenterScreen> createState() =>
      _PrivacyVaultCenterScreenState();
}

class _PrivacyVaultCenterScreenState
    extends ConsumerState<PrivacyVaultCenterScreen> {
  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final lockState = ref.watch(appLockProvider);
    final lockNotifier = ref.read(appLockProvider.notifier);
    final documents = ref.watch(documentListProvider);
    final db = ref.watch(databaseProvider);
    final profileId = ref.watch(activeProfileIdProvider);
    final consentLogs = db.getAllConsentLogs(profileId: profileId);
    final pair = ref.watch(familyPairProvider);
    final sendLog = db.getSendLog(profileId: profileId);
    final approvedCount = consentLogs
        .where((l) => l.userDecision == UserDecision.approvedOnce)
        .length;

    final providerCount = documents
        .map((d) => d.providerName ?? 'Local')
        .toSet()
        .length;

    // Pushed from elsewhere (/privacy-vault): show a back bar. As the You
    // tab, the shell's header is already above.
    final pushed = ModalRoute.of(context)?.canPop ?? false;

    Future<void> setLock(bool on) async {
      await lockNotifier.setAppLockEnabled(on);
      if (mounted) {
        _toast(
          on ? 'Biometric App Lock enabled' : 'Biometric App Lock disabled',
        );
      }
    }

    String profileMeta() {
      final name = db.getSetting('user_profile_name');
      final age = db.getSetting('user_profile_age');
      final sex = db.getSetting('user_profile_sex');
      final parts = [
        if (name != null && name.isNotEmpty) name,
        if (age != null && age.isNotEmpty) '$age Y',
        if (sex != null && sex.isNotEmpty) sex,
      ];
      return parts.isEmpty ? 'Add your details' : parts.join(' · ');
    }

    return Scaffold(
      backgroundColor: pushed ? c.ground : Colors.transparent,
      body: SafeArea(
        top: pushed,
        bottom: false,
        child: Column(
          children: [
            if (pushed)
              const ScreenBar(
                title: 'Privacy Center',
                subtitle: 'Records stay on this phone',
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, pushed ? 4 : 6, 20, 180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: SubviewHeader(
                        eyebrow: 'Your space',
                        title: 'Private by design',
                      ),
                    ),
                    const SizedBox(height: 14),
                    _PrivacyVisual(
                      recordCount: documents.length,
                      paired: pair != null ? 1 : 0,
                      cloudCalls: sendLog.length,
                    ),

                    const GroupTitle('This phone'),
                    const _PhoneCard(),

                    // Who writes Ask answers: automatic, Gemma or Gemini.
                    const AnswerWriterSection(),

                    const GroupTitle('On-device model'),
                    _buildAiModelCard(context),

                    // Cloud AI consent switches + send log (spec: Privacy Center)
                    const CloudPrivacySection(),

                    if (pair != null) ...[
                      GroupTitle(
                        'Family',
                        trailing: SwPillButton(
                          'Manage',
                          onTap: () => context.go('/family'),
                        ),
                      ),
                      SwListCard(
                        key: const ValueKey('you-family-card'),
                        leading: SwAvatar(
                          name: pair.displayName,
                          family: true,
                          size: 40,
                        ),
                        title: 'Paired with ${pair.displayName}',
                        meta: 'Alerts only · one pair per phone',
                        showChevron: true,
                        onTap: () => context.go('/family'),
                      ),
                    ],

                    const GroupTitle('Appearance'),
                    const AppearanceSetting(),

                    const GroupTitle('Security & data'),
                    _gap(
                      SwToggleCard(
                        icon: Icons.lock_outline,
                        title: 'On-device processing',
                        value: true,
                        semanticLabel: 'On-device processing',
                        onChanged: (_) => _toast('Always on'),
                        onInfo: () => showSwInfo(
                          context,
                          title: 'On-device processing',
                          points: const [
                            SwInfoPoint(
                              icon: Icons.lock_outline,
                              text:
                                  'Always active. Zero data egress without '
                                  'approval.',
                            ),
                          ],
                        ),
                      ),
                    ),
                    _gap(
                      SwToggleCard(
                        icon: Icons.fingerprint,
                        title: 'Biometric App Lock',
                        meta: lockState.noScreenLock
                            ? 'No screen lock on this phone'
                            : 'Fingerprint or PIN',
                        value: lockState.isEnabled,
                        semanticLabel: 'Biometric App Lock',
                        onChanged: setLock,
                        onInfo: () => showSwInfo(
                          context,
                          title: 'Biometric App Lock',
                          points: [
                            const SwInfoPoint(
                              icon: Icons.fingerprint,
                              text:
                                  'Fingerprint or PIN on launch and after 60s '
                                  'in the background.',
                            ),
                            if (lockState.noScreenLock)
                              const SwInfoPoint(
                                icon: Icons.settings_outlined,
                                text:
                                    'Set a PIN or fingerprint in Android '
                                    'Settings › Security first.',
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (lockState.isEnabled && !lockState.noScreenLock)
                      _gap(
                        SwListCard(
                          icon: Icons.lock_clock_outlined,
                          title: 'Lock vault now',
                          showChevron: true,
                          onTap: lockNotifier.lock,
                        ),
                      ),
                    _gap(
                      SwListCard(
                        icon: Icons.shield_outlined,
                        title: 'Privacy & audit history',
                        meta: consentLogs.isEmpty
                            ? 'Nothing sent'
                            : '$approvedCount sent · '
                                  '${consentLogs.length - approvedCount} cancelled',
                        showChevron: true,
                        onTap: () => context.push('/audit-history'),
                      ),
                    ),
                    _gap(
                      SwListCard(
                        icon: Icons.ios_share_rounded,
                        title: 'Export all data',
                        showChevron: true,
                        onTap: () => _handleExportData(context),
                      ),
                    ),
                    SwTile(
                      color: c.dangerBg,
                      radius: c.radiusTile,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      onTap: () => _confirmWipeVault(context),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 22,
                              color: c.dangerFg,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                'Wipe vault',
                                style: AppTypography.cardTitle.copyWith(
                                  color: c.dangerFg,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: c.dangerFg,
                            ),
                          ],
                        ),
                      ),
                    ),

                    const GroupTitle('Profile & records'),
                    _gap(
                      SwListCard(
                        icon: Icons.person_outline,
                        title: 'Your profile',
                        meta: profileMeta(),
                        showChevron: true,
                        onTap: () => _showProfileSheet(context),
                      ),
                    ),
                    _gap(
                      SwListCard(
                        icon: Icons.description_outlined,
                        title: 'Connected sources',
                        meta:
                            '$providerCount source(s) · '
                            '${documents.length} files',
                        showChevron: true,
                        onTap: () => context.go('/timeline'),
                      ),
                    ),
                    SwListCard(
                      icon: Icons.explore_outlined,
                      title: 'App tour',
                      showChevron: true,
                      onTap: () => context.push('/onboarding'),
                    ),

                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Not medical advice',
                            style: AppTypography.cardSub.copyWith(
                              color: c.textMuted,
                            ),
                          ),
                          SwInfoButton(
                            onTap: () => showSwInfo(
                              context,
                              title: 'Not medical advice',
                              points: const [
                                SwInfoPoint(
                                  icon: Icons.medical_information_outlined,
                                  text: AppConstants.generalSafetyDisclaimer,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gap(Widget child) =>
      Padding(padding: const EdgeInsets.only(bottom: 8), child: child);

  Widget _buildAiModelCard(BuildContext context) {
    final c = context.sw;
    final modelState = ref.watch(localAiModelManagerProvider);
    final modelNotifier = ref.read(localAiModelManagerProvider.notifier);
    final installed = modelState.status == ModelDownloadStatus.installed;

    // Same layout as the compact card in the Ask "AI for Ask" sheet.
    return SwTile(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconChip(
                Icons.memory_rounded,
                tone: IconChipTone.violet,
                size: 38,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Gemma on this phone',
                  style: AppTypography.cardTitle.copyWith(color: c.text),
                ),
              ),
              SwInfoButton(
                onTap: () => showSwInfo(
                  context,
                  title: 'Gemma on this phone',
                  points: const [
                    SwInfoPoint(
                      icon: Icons.memory_rounded,
                      text: 'Optional download, Wi-Fi recommended',
                    ),
                    SwInfoPoint(
                      icon: Icons.wifi_off_rounded,
                      text: 'Works offline; nothing is sent',
                    ),
                    SwInfoPoint(
                      icon: Icons.check_circle_outline_rounded,
                      text: 'Swaiva still works without it',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (modelState.status == ModelDownloadStatus.downloading) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: modelState.progress,
                minHeight: 6,
                backgroundColor: c.line,
                valueColor: AlwaysStoppedAnimation<Color>(c.primary),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    modelState.formattedProgress,
                    style: AppTypography.chip.copyWith(color: c.textMuted),
                  ),
                ),
                TextButton(
                  onPressed: modelNotifier.cancelDownload,
                  style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                  child: Text('Cancel', style: TextStyle(color: c.dangerFg)),
                ),
              ],
            ),
          ] else if (installed) ...[
            Row(
              children: [
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SwStatusChip(
                      'Installed · 2.58 GB',
                      tone: SwTone.ok,
                      icon: Icons.check_circle_rounded,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SwButton.ghost(
                  'Delete',
                  icon: Icons.delete_outline,
                  small: true,
                  expand: false,
                  onPressed: () async {
                    await modelNotifier.deleteModel();
                    if (mounted) _toast('Model deleted');
                  },
                ),
              ],
            ),
          ] else ...[
            if (modelState.errorMessage != null) ...[
              Text(
                modelState.errorMessage!,
                style: TextStyle(fontSize: 12, height: 1.4, color: c.dangerFg),
              ),
              const SizedBox(height: 8),
            ],
            const Align(
              alignment: Alignment.centerLeft,
              child: SwStatusChip('2.58 GB', icon: Icons.sd_storage_outlined),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SwButton(
                  'Download',
                  icon: Icons.download_rounded,
                  small: true,
                  expand: false,
                  // Real download; checked against the pinned SHA-256.
                  onPressed: () =>
                      modelNotifier.startDownload(allowCellular: false),
                ),
                SwButton.ghost(
                  'Import file',
                  icon: Icons.file_upload_outlined,
                  small: true,
                  expand: false,
                  onPressed: () async {
                    final picked = await FilePicker.platform.pickFiles(
                      type: FileType.any,
                    );
                    final path = picked?.files.single.path;
                    if (path != null) {
                      await modelNotifier.importLocalModelFile(File(path));
                    }
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _handleExportData(BuildContext context) async {
    try {
      final exportDir = await getTemporaryDirectory();
      final destinationDir =
          '${exportDir.path}/swaiva_export_${DateTime.now().millisecondsSinceEpoch}';
      final exportFile = await ref
          .read(documentVaultRepositoryProvider)
          .exportAllData(targetDirectory: Directory(destinationDir));
      if (mounted) _toast('Export complete: written to ${exportFile.path}');
    } catch (e) {
      if (mounted) _toast('Export error: $e');
    }
  }

  void _confirmWipeVault(BuildContext context) {
    _showRootSheet<void>(
      context,
      (ctx) => SwSheet(
        title: 'Wipe the entire vault?',
        subtitle:
            'Deletes all documents, values and audit history. No cloud '
            'backup: export first.',
        children: [
          const SizedBox(height: 4),
          SwButton.danger(
            'Wipe vault',
            icon: Icons.delete_forever,
            onPressed: () async {
              Navigator.pop(ctx);
              // Unpair first so the other phone stops sending alerts. Offline
              // or failed: the wipe still forgets the pair on this phone.
              try {
                await ref.read(pairingServiceProvider)?.unpair();
              } catch (_) {}
              await ref.read(documentVaultRepositoryProvider).wipeVault();
              if (!mounted) return;
              ref.read(documentListProvider.notifier).refresh();
              ref.read(familyPairProvider.notifier).refresh();
              ref.read(familyInboxProvider.notifier).refresh();
              _toast('Vault wiped');
            },
          ),
          const SizedBox(height: 8),
          SwButton.ghost('Cancel', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }

  void _showProfileSheet(BuildContext context) {
    final db = ref.read(databaseProvider);
    final nameController = TextEditingController(
      text: db.getSetting('user_profile_name') ?? '',
    );
    final ageController = TextEditingController(
      text: db.getSetting('user_profile_age') ?? '',
    );
    String selectedSex = db.getSetting('user_profile_sex') ?? 'Other';

    _showRootSheet<void>(
      context,
      (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final c = context.sw;
          InputDecoration field(String label) => InputDecoration(
            labelText: label,
            labelStyle: TextStyle(color: c.textMuted),
            filled: true,
            fillColor: c.field,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: c.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: c.line),
            ),
          );
          final inputStyle = TextStyle(color: c.text, fontSize: 14);
          return SwSheet(
            title: 'Your profile',
            subtitle: 'Stored on this phone only',
            children: [
              TextField(
                controller: nameController,
                style: inputStyle,
                decoration: field('Name'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: ageController,
                      keyboardType: TextInputType.number,
                      style: inputStyle,
                      decoration: field('Age'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InputDecorator(
                      decoration: field('Sex').copyWith(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: selectedSex,
                          isExpanded: true,
                          dropdownColor: c.sheet,
                          style: inputStyle,
                          items: const [
                            DropdownMenuItem(
                              value: 'Male',
                              child: Text('Male'),
                            ),
                            DropdownMenuItem(
                              value: 'Female',
                              child: Text('Female'),
                            ),
                            DropdownMenuItem(
                              value: 'Other',
                              child: Text('Other'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setSheetState(() => selectedSex = val);
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SwButton(
                'Save',
                onPressed: () {
                  final name = nameController.text.trim();
                  final age = ageController.text.trim();
                  if (name.isNotEmpty) {
                    // Writes profiles.display_name and the legacy setting.
                    ref.read(profilesProvider.notifier).renameSelf(name);
                  }
                  if (age.isNotEmpty) {
                    db.setSetting('user_profile_age', age);
                  }
                  db.setSetting('user_profile_sex', selectedSex);
                  Navigator.pop(ctx);
                  setState(() {});
                  _toast('Profile saved');
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

/// [showSwSheet] on the root navigator, so the sheet covers the tab bar.
Future<T?> _showRootSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showSwSheet<T>(context, builder, useRootNavigator: true);

/// Hero card (`.privacy-hero`): lock ring, the promise, three stat tiles and
/// where the vault lives.
class _PrivacyVisual extends StatelessWidget {
  final int recordCount;
  final int paired;
  final int cloudCalls;
  const _PrivacyVisual({
    required this.recordCount,
    required this.paired,
    required this.cloudCalls,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return SwCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.heroEm, width: 2),
                ),
                padding: const EdgeInsets.all(3),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.highlightSoft,
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 24,
                    color: c.heroEm,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Records stay on this phone',
                      style: AppTypography.h3.copyWith(color: c.title),
                    ),
                    const SizedBox(height: 6),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: SwChip(
                        'AES-256 vault',
                        icon: Icons.shield_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SwStatCard(
                  value: '$recordCount',
                  label: 'Records',
                  icon: Icons.description_outlined,
                  tint: IconChipTone.blue,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SwStatCard(
                  value: '$paired',
                  label: 'Paired phone',
                  icon: Icons.phone_android_rounded,
                  tint: IconChipTone.indigo,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SwStatCard(
                  value: '$cloudCalls',
                  label: 'Cloud calls',
                  icon: Icons.cloud_outlined,
                  tint: IconChipTone.violet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const SwFadeDivider(),
          const SizedBox(height: 12),
          Row(
            children: [
              const Eyebrow('Vault :'),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Files, index and keys stay here',
                  style: AppTypography.cardSub.copyWith(color: c.textSoft),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `.phone-card`: where this phone's answers are written.
class _PhoneCard extends ConsumerWidget {
  const _PhoneCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(writerPreferenceProvider);
    final flagship = ref.watch(isFlagshipProvider).valueOrNull;
    final modelInstalled =
        ref.watch(localAiModelManagerProvider).status ==
        ModelDownloadStatus.installed;

    final pref = switch (kAiPathOverride) {
      'cloud' => WriterPreference.cloud,
      'ondevice' => WriterPreference.onDevice,
      _ => choice,
    };
    final local = switch (pref) {
      WriterPreference.onDevice => true,
      WriterPreference.cloud => false,
      WriterPreference.auto => flagship ?? true,
    };

    final title = local ? 'Gemma · this phone' : 'Gemini · Google';
    final small = switch ((pref, flagship)) {
      (WriterPreference.auto, null) => 'Checking…',
      (WriterPreference.auto, true) => 'Can run Gemma',
      (WriterPreference.auto, false) => 'Gemma not supported',
      _ => modelInstalled ? 'Model installed' : 'No model yet',
    };

    return SwListCard(
      key: const ValueKey('phone-card'),
      icon: local ? Icons.memory_rounded : Icons.cloud_outlined,
      iconTone: local ? IconChipTone.green : IconChipTone.violet,
      title: title,
      meta: small,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwInfoButton(
            onTap: () => showSwInfo(
              context,
              title: 'This phone',
              points: [
                const SwInfoPoint(
                  icon: Icons.lock_outline_rounded,
                  text: 'Records, files and the search index stay here.',
                ),
                SwInfoPoint(
                  icon: local ? Icons.memory_rounded : Icons.cloud_outlined,
                  text: local
                      ? 'Ask answers are written on this phone.'
                      : 'Switches below send only de-identified facts to '
                            'Google’s Gemini.',
                ),
                if (!local)
                  const SwInfoPoint(
                    icon: Icons.history_rounded,
                    text: 'Each call is logged.',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Appearance: System, Light or Dark, as the design's segmented control.
class AppearanceSetting extends ConsumerWidget {
  const AppearanceSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appearanceProvider);
    return SwSegmented(
      semanticLabel: 'Appearance',
      labels: [for (final a in Appearance.values) a.label],
      selected: Appearance.values.indexOf(current),
      keys: [
        for (final a in Appearance.values) ValueKey('appearance-${a.value}'),
      ],
      onSelected: (i) =>
          ref.read(appearanceProvider.notifier).set(Appearance.values[i]),
    );
  }
}
