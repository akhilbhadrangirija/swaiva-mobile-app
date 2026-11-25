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
import '../../../shared/widgets/sw_components.dart';
import '../../../shared/widgets/swaiva_badge.dart';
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
        _toast(on ? 'Biometric App Lock enabled' : 'Biometric App Lock disabled');
      }
    }

    final chevron = Icon(
      Icons.chevron_right_rounded,
      size: 20,
      color: c.textMuted,
    );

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
                padding: EdgeInsets.fromLTRB(14, pushed ? 4 : 6, 14, 110),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SubviewHeader(
                      eyebrow: 'Your space · Privacy Center',
                      title: 'Private by design.',
                    ),
                    _PrivacyVisual(recordCount: documents.length),

                    const GroupTitle('This phone'),
                    const _PhoneCard(),

                    const GroupTitle('Appearance'),
                    const AppearanceSetting(),

                    // Who writes Ask answers: automatic, Gemma or Gemini.
                    const AnswerWriterSection(),

                    // Cloud AI consent switches + send log (spec: Privacy Center)
                    const CloudPrivacySection(),

                    const GroupTitle('On-device AI engine · opt-in download'),
                    _buildAiModelCard(context),

                    const GroupTitle('Security & data'),
                    SettingsGroup(
                      children: [
                        SettingRow(
                          icon: Icons.lock_outline,
                          title: 'On-device processing',
                          subtitle: 'Your health data stays local by default',
                          trailing: const SwToggle(
                            value: true,
                            semanticLabel: 'On-device processing',
                          ),
                          onTap: () => _toast(
                            'On-device processing is always active. Zero data '
                            'egress without approval.',
                          ),
                        ),
                        SettingRow(
                          icon: Icons.fingerprint,
                          title: 'Biometric App Lock',
                          subtitle: lockState.noScreenLock
                              ? 'This phone has no screen lock, so Swaiva cannot '
                                    'lock. Set a PIN or fingerprint in Android '
                                    'Settings › Security to use it.'
                              : 'Fingerprint or PIN on launch and after 60s background',
                          trailing: SwToggle(
                            value: lockState.isEnabled,
                            semanticLabel: 'Biometric App Lock',
                            onChanged: setLock,
                          ),
                          onTap: () => setLock(!lockState.isEnabled),
                        ),
                        if (lockState.isEnabled && !lockState.noScreenLock)
                          SettingRow(
                            icon: Icons.lock_clock_outlined,
                            title: 'Lock vault now',
                            subtitle:
                                'Shield health records and require biometric unlock',
                            trailing: chevron,
                            onTap: lockNotifier.lock,
                          ),
                        SettingRow(
                          icon: Icons.shield_outlined,
                          title: 'Privacy & audit history',
                          subtitle: consentLogs.isEmpty
                              ? 'No cloud requests yet · 100% local'
                              : '$approvedCount sent · '
                                    '${consentLogs.length - approvedCount} cancelled',
                          trailing: chevron,
                          onTap: () => context.push('/audit-history'),
                        ),
                        SettingRow(
                          icon: Icons.ios_share_rounded,
                          title: 'Export all data',
                          subtitle:
                              'swaiva_export.json + decrypted original documents',
                          trailing: chevron,
                          onTap: () => _handleExportData(context),
                        ),
                        SettingRow(
                          icon: Icons.delete_outline,
                          title: 'Wipe vault',
                          subtitle:
                              'Permanently delete all records and encryption keys',
                          danger: true,
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: c.dangerFg,
                          ),
                          onTap: () => _confirmWipeVault(context),
                        ),
                      ],
                    ),

                    const GroupTitle('Profile & records'),
                    SettingsGroup(
                      children: [
                        SettingRow(
                          icon: Icons.person_outline,
                          title: 'Your profile',
                          subtitle:
                              '${db.getSetting("user_profile_name") ?? "Alex"} · '
                              '${db.getSetting("user_profile_age") ?? "34"} Y / '
                              '${db.getSetting("user_profile_sex") ?? "Male"}',
                          trailing: chevron,
                          onTap: () => _showProfileSheet(context),
                        ),
                        SettingRow(
                          icon: Icons.description_outlined,
                          title: 'Connected sources',
                          subtitle:
                              '$providerCount health record source(s) · '
                              '${documents.length} files',
                          trailing: chevron,
                          onTap: () => context.go('/timeline'),
                        ),
                        SettingRow(
                          icon: Icons.explore_outlined,
                          title: 'App tour & onboarding',
                          subtitle: 'Review Swaiva privacy, trends, and features',
                          trailing: chevron,
                          onTap: () => context.push('/onboarding'),
                        ),
                      ],
                    ),

                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                      child: Text(
                        AppConstants.generalSafetyDisclaimer,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 12,
                          height: 1.45,
                          color: c.textMuted,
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
    );
  }

  Widget _buildAiModelCard(BuildContext context) {
    final c = context.sw;
    final modelState = ref.watch(localAiModelManagerProvider);
    final modelNotifier = ref.read(localAiModelManagerProvider.notifier);
    final installed = modelState.status == ModelDownloadStatus.installed;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(c.isLight ? 26 : 22),
        border: c.isLight ? null : Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconChip(
                Icons.memory_rounded,
                tone: IconChipTone.violet,
                size: 40,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Gemma 4 (2B) On-Device Model',
                      style: AppTypography.cardTitle.copyWith(color: c.text),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      installed
                          ? 'Installed · LiteRT Runtime Ready'
                          : 'Optional 2.58 GB · Wi-Fi Recommended',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 11.5,
                        color: c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (installed) ...[
                const SizedBox(width: 8),
                const SwaivaBadge(text: 'Active', type: BadgeType.ok),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Enables rich on-device conversational reasoning and vision '
            'extraction offline. Swaiva continues to work completely offline '
            'with the zero-byte deterministic engine even if not downloaded.',
            style: TextStyle(fontSize: 12.5, height: 1.5, color: c.textSoft),
          ),
          const SizedBox(height: 12),

          // Action State: Downloading vs Installed vs Not Downloaded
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
                    style: TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 11,
                      color: c.textMuted,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: modelNotifier.cancelDownload,
                  style: TextButton.styleFrom(
                    foregroundColor: c.dangerFg,
                    minimumSize: const Size(64, 44),
                  ),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ] else if (installed) ...[
            Row(
              children: [
                Icon(Icons.storage_outlined, size: 14, color: c.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Storage: 2.58 GB occupied',
                    style: TextStyle(
                      fontFamily: AppTypography.fontMono,
                      fontSize: 11,
                      color: c.textMuted,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await modelNotifier.deleteModel();
                    if (mounted) {
                      _toast('Gemma 4 model deleted. 2.58 GB storage reclaimed.');
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Delete Model'),
                  style: TextButton.styleFrom(
                    foregroundColor: c.dangerFg,
                    minimumSize: const Size(64, 44),
                    textStyle: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
            SwButton(
              'Download Gemma 4 (2.58 GB)',
              icon: Icons.download_rounded,
              small: true,
              // Real download; checked against the pinned SHA-256.
              onPressed: () => modelNotifier.startDownload(allowCellular: false),
            ),
            const SizedBox(height: 8),
            SwButton.ghost(
              'Import .litertlm file',
              small: true,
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
            'This permanently deletes all documents, every extracted value, '
            'and the audit history from this phone. There is no cloud backup '
            '— export first if you want a copy.',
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
              _toast('Vault wiped · All encrypted files deleted.');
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
      text: db.getSetting('user_profile_name') ?? 'Alex',
    );
    final ageController = TextEditingController(
      text: db.getSetting('user_profile_age') ?? '34',
    );
    String selectedSex = db.getSetting('user_profile_sex') ?? 'Male';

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
            title: 'Your Local Profile',
            subtitle:
                'Stored 100% on-device. Used to customize greetings and '
                'contextualize clinical report references.',
            children: [
              TextField(
                controller: nameController,
                style: inputStyle,
                decoration: field('Display Name'),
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
                            DropdownMenuItem(value: 'Male', child: Text('Male')),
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
                'Save Profile',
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
                  _toast('Profile saved locally to vault.');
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


/// `.privacy-visual` with `.privacy-core`: the lock in a ring.
class _PrivacyVisual extends StatelessWidget {
  final int recordCount;
  const _PrivacyVisual({required this.recordCount});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Container(
      height: 170,
      margin: const EdgeInsets.only(top: 18),
      decoration: BoxDecoration(
        color: c.isLight ? c.surface : null,
        borderRadius: BorderRadius.circular(c.isLight ? 30 : 28),
        border: c.isLight ? null : Border.all(color: c.heroBorder),
        gradient: RadialGradient(
          radius: c.isLight ? 0.5 : 0.55,
          colors: [c.heroGlow, c.heroGlow.withValues(alpha: 0)],
        ),
      ),
      child: Center(
        child: Container(
          width: 128,
          height: 128,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: c.line),
          ),
          // Scales down rather than clipping at large text sizes.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded, size: 26, color: c.heroEm),
                const SizedBox(height: 7),
                Text(
                  'Records stay\non this phone',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: c.title,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$recordCount RECORDS · AES-256',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 11,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.phone-card`: where this phone's answers are written.
class _PhoneCard extends ConsumerWidget {
  const _PhoneCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sw;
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

    final title = local
        ? 'Answers by Gemma, on this phone'
        : 'Answers by Gemini, through Firebase';
    final small = switch ((pref, flagship)) {
      (WriterPreference.auto, null) => 'Checking what this phone can run…',
      (WriterPreference.auto, true) => 'This phone can run Gemma',
      (WriterPreference.auto, false) =>
        'Gemma needs Android 11+, arm64 and 7 GB RAM',
      _ => modelInstalled ? 'Gemma model installed' : 'Gemma model not installed',
    };
    final body = local
        ? 'Ask answers are written on this phone. Records, files and the '
              'search index stay here too.'
        : 'Records, files and the search index stay on this phone. When a '
              'switch below is on, the app sends only de-identified facts to '
              'Google’s Gemini, and logs each call.';

    return Container(
      key: const ValueKey('phone-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(c.isLight ? 26 : 22),
        border: c.isLight ? null : Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconChip(
                local ? Icons.memory_rounded : Icons.cloud_outlined,
                tone: local ? IconChipTone.green : IconChipTone.violet,
                size: 40,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.cardTitle.copyWith(color: c.text),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      small,
                      style: AppTypography.cardSub.copyWith(
                        color: c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            body,
            style: TextStyle(fontSize: 12.5, height: 1.5, color: c.textSoft),
          ),
        ],
      ),
    );
  }
}

/// Appearance: System, Light or Dark (`.seg`-style pills, 44px tall).
class AppearanceSetting extends ConsumerWidget {
  const AppearanceSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sw;
    final current = ref.watch(appearanceProvider);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(c.isLight ? 26 : 18),
        border: c.isLight ? null : Border.all(color: c.line),
      ),
      child: Row(
        children: [
          for (final a in Appearance.values) ...[
            if (a != Appearance.values.first) const SizedBox(width: 4),
            Expanded(
              child: _AppearancePill(
                key: ValueKey('appearance-${a.value}'),
                appearance: a,
                selected: a == current,
                onTap: () => ref.read(appearanceProvider.notifier).set(a),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AppearancePill extends StatelessWidget {
  final Appearance appearance;
  final bool selected;
  final VoidCallback onTap;
  const _AppearancePill({
    super.key,
    required this.appearance,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final icon = switch (appearance) {
      Appearance.system => Icons.brightness_auto_outlined,
      Appearance.light => Icons.light_mode_outlined,
      Appearance.dark => Icons.dark_mode_outlined,
    };
    final fg = selected ? c.onPrimary : c.textSoft;
    final r = BorderRadius.circular(c.isLight ? 22 : 14);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.primary : Colors.transparent,
        borderRadius: r,
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: SizedBox(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    appearance.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
