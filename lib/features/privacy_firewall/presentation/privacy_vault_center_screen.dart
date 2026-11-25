import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../../app/config/app_constants.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/ai/local_ai_model_manager.dart';
import '../../../core/database/models/cloud_consent_entry.dart';
import '../../../core/security/app_lock_provider.dart';
import '../../vault/presentation/vault_providers.dart';
import '../../privacy_center/presentation/answer_writer_section.dart';
import '../../privacy_center/presentation/cloud_privacy_section.dart';
import '../../profiles/presentation/active_profile_provider.dart';

/// Privacy & Vault Center ("You") matching the Swaiva HTML reference design.
class PrivacyVaultCenterScreen extends ConsumerStatefulWidget {
  const PrivacyVaultCenterScreen({super.key});

  @override
  ConsumerState<PrivacyVaultCenterScreen> createState() =>
      _PrivacyVaultCenterScreenState();
}

class _PrivacyVaultCenterScreenState
    extends ConsumerState<PrivacyVaultCenterScreen> {
  @override
  Widget build(BuildContext context) {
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

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text(
          'Privacy & Vault Center',
          style: TextStyle(
            fontFamily: AppTypography.fontSans,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.bright,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.bright),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'YOUR SPACE · PRIVACY & VAULT',
              style: AppTypography.eyebrow,
            ),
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
                  TextSpan(text: 'Private by\n'),
                  TextSpan(
                    text: 'design.',
                    style: TextStyle(
                      color: Color(0xFF89C6FF),
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Privacy Core Visual: glowing radial container
            Container(
              height: 200,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: const Color(0x266FB1FF)),
                gradient: const RadialGradient(
                  colors: [Color(0x266FB1FF), Colors.transparent],
                  radius: 0.55,
                ),
              ),
              child: Center(
                child: Container(
                  width: 140,
                  height: 140,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0x33B6A2FF)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 24,
                        color: AppColors.blue,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '100% On-Device Encrypted Vault',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.bright,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${documents.length} Records · AES-256',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 8,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Settings Group 1: Security Controls
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.soft,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  // 1. On-device processing
                  _buildSettingRow(
                    icon: Icons.lock_outline,
                    title: 'On-device processing',
                    subtitle: 'Your health data stays local by default',
                    trailing: _buildCustomToggle(true, null),
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'On-device processing is always active. Zero data egress without approval.',
                          ),
                          backgroundColor: AppColors.soft,
                        ),
                      );
                    },
                  ),
                  const Divider(color: Color(0x14CADDEF)),

                  // 2. Biometric App Lock
                  _buildSettingRow(
                    icon: Icons.fingerprint,
                    title: 'Biometric App Lock',
                    subtitle: lockState.noScreenLock
                        ? 'This phone has no screen lock, so Swaiva cannot '
                              'lock. Set a PIN or fingerprint in Android '
                              'Settings › Security to use it.'
                        : 'Fingerprint or PIN on launch and after 60s background',
                    trailing: _buildCustomToggle(lockState.isEnabled, (val) async {
                      await lockNotifier.setAppLockEnabled(val);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                val
                                    ? 'Biometric App Lock enabled'
                                    : 'Biometric App Lock disabled',
                              ),
                              backgroundColor: AppColors.soft,
                            ),
                          );
                      }
                    }),
                    onTap: () async {
                      final newValue = !lockState.isEnabled;
                      await lockNotifier.setAppLockEnabled(newValue);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                newValue
                                    ? 'Biometric App Lock enabled'
                                    : 'Biometric App Lock disabled',
                              ),
                              backgroundColor: AppColors.soft,
                            ),
                          );
                      }
                    },
                  ),
                  if (lockState.isEnabled && !lockState.noScreenLock) ...[
                    const Divider(color: Color(0x14CADDEF)),
                    _buildSettingRow(
                      icon: Icons.lock_outline,
                      title: 'Lock vault now',
                      subtitle: 'Shield health records and require biometric unlock',
                      trailing: const Text(
                        '›',
                        style: TextStyle(fontSize: 18, color: AppColors.muted),
                      ),
                      onTap: () {
                        lockNotifier.lock();
                      },
                    ),
                  ],
                  const Divider(color: Color(0x14CADDEF)),

                  // 3. Connected sources
                  _buildSettingRow(
                    icon: Icons.description_outlined,
                    title: 'Connected sources',
                    subtitle:
                        '$providerCount health record source(s) · ${documents.length} files',
                    trailing: const Text(
                      '›',
                      style: TextStyle(fontSize: 18, color: AppColors.muted),
                    ),
                    onTap: () => context.go('/timeline'),
                  ),
                  const Divider(color: Color(0x14CADDEF)),

                  // 4. Your profile
                  _buildSettingRow(
                    icon: Icons.person_outline,
                    title: 'Your profile',
                    subtitle:
                        '${db.getSetting("user_profile_name") ?? "Alex"} · ${db.getSetting("user_profile_age") ?? "34"} Y / ${db.getSetting("user_profile_sex") ?? "Male"}',
                    trailing: const Text(
                      '›',
                      style: TextStyle(fontSize: 18, color: AppColors.muted),
                    ),
                    onTap: () => _showProfileSheet(context),
                  ),
                  const Divider(color: Color(0x14CADDEF)),

                  // 5. App tour & onboarding
                  _buildSettingRow(
                    icon: Icons.explore_outlined,
                    title: 'App tour & onboarding',
                    subtitle: 'Review Swaiva privacy, trends, and features',
                    trailing: const Text(
                      '›',
                      style: TextStyle(fontSize: 18, color: AppColors.muted),
                    ),
                    onTap: () => context.push('/onboarding'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Who writes Ask answers: automatic, Gemma or Gemini.
            const AnswerWriterSection(),
            const SizedBox(height: 12),

            // Cloud AI consent switches + send log (spec: Privacy Center)
            const CloudPrivacySection(),
            const SizedBox(height: 12),

            // Settings Group: On-Device AI Models (Gemma 4 LiteRT & Built-In OS AI)
            const Text(
              'ON-DEVICE AI ENGINE · OPT-IN DOWNLOAD',
              style: AppTypography.eyebrow,
            ),
            const SizedBox(height: 6),
            _buildAiModelCard(context),
            const SizedBox(height: 12),

            // Settings Group 2: Audit, Export & Wipe
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.soft,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  // 1. Privacy & audit history
                  _buildSettingRow(
                    icon: Icons.shield_outlined,
                    title: 'Privacy & audit history',
                    subtitle: consentLogs.isEmpty
                        ? 'No cloud requests yet · 100% local'
                        : '$approvedCount sent · ${consentLogs.length - approvedCount} cancelled',
                    trailing: const Text(
                      '›',
                      style: TextStyle(fontSize: 18, color: AppColors.muted),
                    ),
                    onTap: () => context.push('/audit-history'),
                  ),
                  const Divider(color: Color(0x14CADDEF)),

                  // 2. Export all data
                  _buildSettingRow(
                    icon: Icons.download_outlined,
                    title: 'Export all data',
                    subtitle:
                        'swaiva_export.json + decrypted original documents',
                    trailing: const Text(
                      '›',
                      style: TextStyle(fontSize: 18, color: AppColors.muted),
                    ),
                    onTap: () => _handleExportData(context),
                  ),
                  const Divider(color: Color(0x14CADDEF)),

                  // 3. Wipe vault (danger)
                  _buildSettingRow(
                    icon: Icons.delete_outline,
                    title: 'Wipe vault',
                    subtitle:
                        'Permanently delete all records and encryption keys',
                    isDanger: true,
                    trailing: const Text(
                      '›',
                      style: TextStyle(fontSize: 18, color: Color(0xFFFFB0A0)),
                    ),
                    onTap: () => _confirmWipeVault(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  AppConstants.generalSafetyDisclaimer,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 12,
                    height: 1.45,
                    color: Color(0xFF5D7080),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAiModelCard(BuildContext context) {
    final modelState = ref.watch(localAiModelManagerProvider);
    final modelNotifier = ref.read(localAiModelManagerProvider.notifier);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x1F6FB1FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0x268B5CF6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: Icon(Icons.memory_rounded, size: 18, color: Color(0xFFB6A2FF)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Gemma 4 (2B) On-Device Model',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.bright,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      modelState.status == ModelDownloadStatus.installed
                          ? 'Installed · LiteRT Runtime Ready'
                          : 'Optional 2.58 GB · Wi-Fi Recommended',
                      style: TextStyle(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 12,
                        color: modelState.status == ModelDownloadStatus.installed
                            ? const Color(0xFF10B981)
                            : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (modelState.status == ModelDownloadStatus.installed)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x1A10B981),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0x4D10B981)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_outline, size: 11, color: Color(0xFF10B981)),
                      SizedBox(width: 4),
                      Text(
                        'Active',
                        style: TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Enables rich on-device conversational reasoning and vision extraction offline. Swaiva continues to work completely offline with the zero-byte deterministic engine even if not downloaded.',
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 13,
              height: 1.45,
              color: Color(0xFFBFD3E3),
            ),
          ),
          const SizedBox(height: 12),

          // Action State: Downloading vs Installed vs Not Downloaded
          if (modelState.status == ModelDownloadStatus.downloading) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: modelState.progress,
                minHeight: 6,
                backgroundColor: const Color(0x1F6FB1FF),
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF8B5CF6)),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  modelState.formattedProgress,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 8.5,
                    color: AppColors.muted,
                  ),
                ),
                TextButton(
                  onPressed: modelNotifier.cancelDownload,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(50, 24),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontSize: 10, color: Color(0xFFFFB0A0)),
                  ),
                ),
              ],
            ),
          ] else if (modelState.status == ModelDownloadStatus.installed) ...[
            Row(
              children: [
                const Icon(Icons.storage_outlined, size: 14, color: AppColors.muted),
                const SizedBox(width: 6),
                const Text(
                  'Storage: 2.58 GB occupied',
                  style: TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 8.5,
                    color: AppColors.muted,
                  ),
                ),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: () async {
                    await modelNotifier.deleteModel();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Gemma 4 model deleted. 2.58 GB storage reclaimed.'),
                          backgroundColor: AppColors.soft,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 12, color: Color(0xFFFFB0A0)),
                  label: const Text('Delete Model'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFFB0A0),
                    side: const BorderSide(color: Color(0x33FFB0A0)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    textStyle: const TextStyle(fontFamily: AppTypography.fontSans, fontSize: 9.5),
                  ),
                ),
              ],
            ),
          ] else ...[
            if (modelState.errorMessage != null) ...[
              Text(
                modelState.errorMessage!,
                style: const TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 9,
                  color: Color(0xFFFFB0A0),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                FilledButton.icon(
                  onPressed: () {
                    // Real download; checked against the pinned SHA-256.
                    modelNotifier.startDownload(allowCellular: false);
                  },
                  icon: const Icon(Icons.download_rounded, size: 14),
                  label: const Text('Download Gemma 4 (2.58 GB)'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    textStyle: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () async {
                    final picked = await FilePicker.platform.pickFiles(
                      type: FileType.any,
                    );
                    final path = picked?.files.single.path;
                    if (path != null) {
                      await modelNotifier.importLocalModelFile(File(path));
                    }
                  },
                  child: const Text(
                    'Import .litertlm file',
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 10,
                      color: AppColors.blue,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSettingRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    final titleColor = isDanger ? const Color(0xFFFFB0A0) : AppColors.bright;
    final iconColor = isDanger ? AppColors.high : AppColors.blue;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontSans,
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildCustomToggle(bool value, ValueChanged<bool>? onChanged) {
    return GestureDetector(
      onTap: onChanged != null ? () => onChanged(!value) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 34,
        height: 20,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: value ? const Color(0xFF3479B9) : const Color(0xFF2A3946),
        ),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 16,
          height: 16,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
          ),
        ),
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

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export complete: written to ${exportFile.path}'),
            backgroundColor: AppColors.soft,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export error: $e'),
            backgroundColor: AppColors.high,
          ),
        );
      }
    }
  }

  void _confirmWipeVault(BuildContext context) {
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
                  'Wipe the entire vault?',
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: AppColors.bright,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'This permanently deletes all documents, every extracted value, and the audit history from this phone. There is no cloud backup — export first if you want a copy.',
                  style: TextStyle(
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
                    await ref.read(documentVaultRepositoryProvider).wipeVault();
                    ref.read(documentListProvider.notifier).refresh();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Vault wiped · All encrypted files deleted.',
                          ),
                          backgroundColor: AppColors.soft,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_forever, size: 16),
                  label: const Text('Wipe vault'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0x33D9773F),
                    foregroundColor: const Color(0xFFFFB0A0),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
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

  void _showProfileSheet(BuildContext context) {
    final db = ref.read(databaseProvider);
    final nameController = TextEditingController(
      text: db.getSetting('user_profile_name') ?? 'Alex',
    );
    final ageController = TextEditingController(
      text: db.getSetting('user_profile_age') ?? '34',
    );
    String selectedSex = db.getSetting('user_profile_sex') ?? 'Male';

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                decoration: const BoxDecoration(
                  color: Color(0xFF10171F),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  border: Border(top: BorderSide(color: Color(0x24CADDEF))),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: const Color(0x33CADDEF),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const Text(
                      'Your Local Profile',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.bright,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Stored 100% on-device. Used to customize greetings and contextualize clinical report references.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 12,
                        color: Color(0xFF8CA0B1),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      style: const TextStyle(color: AppColors.bright, fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Display Name',
                        labelStyle: const TextStyle(color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.surfaceGlass,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: ageController,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(color: AppColors.bright, fontSize: 14),
                            decoration: InputDecoration(
                              labelText: 'Age',
                              labelStyle: const TextStyle(color: AppColors.muted),
                              filled: true,
                              fillColor: AppColors.surfaceGlass,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceGlass,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0x24CADDEF)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: selectedSex,
                                dropdownColor: const Color(0xFF142436),
                                style: const TextStyle(color: AppColors.bright, fontSize: 14),
                                items: const [
                                  DropdownMenuItem(value: 'Male', child: Text('Male')),
                                  DropdownMenuItem(value: 'Female', child: Text('Female')),
                                  DropdownMenuItem(value: 'Other', child: Text('Other')),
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
                    FilledButton(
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
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Profile saved locally to vault.'),
                            backgroundColor: AppColors.soft,
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.blue,
                        foregroundColor: AppColors.ink,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Save Profile'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
