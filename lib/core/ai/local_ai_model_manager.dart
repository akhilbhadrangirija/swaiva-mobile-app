import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'writer/gemma_model_file.dart';

enum ModelDownloadStatus {
  notDownloaded,
  downloading,
  installed,
  error,
}

class LocalAiModelState {
  final ModelDownloadStatus status;
  final double progress; // 0.0 to 1.0
  final int bytesDownloaded;
  final int totalBytes;
  final String? errorMessage;
  final bool isWifi;
  final String? modelPath;
  final bool isSimulated;
  final String? downloadSourceUrl;

  static const int gemma4SizeBytes = 2770200000; // ~2.58 GB

  const LocalAiModelState({
    this.status = ModelDownloadStatus.notDownloaded,
    this.progress = 0.0,
    this.bytesDownloaded = 0,
    this.totalBytes = gemma4SizeBytes,
    this.errorMessage,
    this.isWifi = true,
    this.modelPath,
    this.isSimulated = false,
    this.downloadSourceUrl,
  });

  LocalAiModelState copyWith({
    ModelDownloadStatus? status,
    double? progress,
    int? bytesDownloaded,
    int? totalBytes,
    String? errorMessage,
    bool? isWifi,
    String? modelPath,
    bool? isSimulated,
    String? downloadSourceUrl,
  }) {
    return LocalAiModelState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      bytesDownloaded: bytesDownloaded ?? this.bytesDownloaded,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: errorMessage,
      isWifi: isWifi ?? this.isWifi,
      modelPath: modelPath ?? this.modelPath,
      isSimulated: isSimulated ?? this.isSimulated,
      downloadSourceUrl: downloadSourceUrl ?? this.downloadSourceUrl,
    );
  }

  String get formattedProgress {
    final downloadedMb = (bytesDownloaded / (1024 * 1024)).toStringAsFixed(1);
    final totalMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
    return '$downloadedMb MB / $totalMb MB (${(progress * 100).toStringAsFixed(0)}%)';
  }
}

/// Manages opt-in lifecycle, storage, and controlled downloading for Gemma 4 E2B LiteRT (2.58 GB).
/// Adheres strictly to Swaiva's zero-unauthorized-egress and 0 MB instant onboarding policy.
class LocalAiModelManager extends StateNotifier<LocalAiModelState> {
  static const String modelFilename = 'gemma-4-E2B-it.litertlm';
  static const String defaultModelUrl =
      'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/main/$modelFilename';

  Timer? _simulatedDownloadTimer;
  CancelToken? _cancelToken;

  LocalAiModelManager() : super(const LocalAiModelState()) {
    checkInstalledState();
  }

  Future<File> _getModelFile() async {
    Directory dir;
    try {
      dir = await getApplicationSupportDirectory();
    } catch (_) {
      dir = Directory.systemTemp;
    }
    final modelDir = Directory(p.join(dir.path, 'models'));
    if (!modelDir.existsSync()) {
      modelDir.createSync(recursive: true);
    }
    return File(p.join(modelDir.path, modelFilename));
  }

  /// Checks if the model is already downloaded and verified on disk.
  Future<void> checkInstalledState() async {
    try {
      final file = await _getModelFile();
      if (!mounted) return;
      if (file.existsSync() && file.lengthSync() > 0) {
        final isSim = file.lengthSync() < 1024 * 1024; // If under 1MB, it's mock payload
        state = state.copyWith(
          status: ModelDownloadStatus.installed,
          progress: 1.0,
          bytesDownloaded: file.lengthSync(),
          modelPath: file.path,
          isSimulated: isSim,
        );
      } else {
        state = state.copyWith(
          status: ModelDownloadStatus.notDownloaded,
          progress: 0.0,
          bytesDownloaded: 0,
          modelPath: null,
          isSimulated: false,
        );
      }
    } catch (_) {
      if (mounted) {
        state = state.copyWith(status: ModelDownloadStatus.notDownloaded);
      }
    }
  }

  /// Initiates downloading of Gemma 4 LiteRT (~2.58 GB) with progress callbacks.
  /// Set [simulate] (or [simulateForTest]) to true for rapid UI testing without downloading large model weights.
  Future<void> startDownload({
    bool allowCellular = false,
    bool simulate = false,
    bool simulateForTest = false,
    String? customUrl,
  }) async {
    final shouldSimulate = simulate || simulateForTest;

    if (!state.isWifi && !allowCellular) {
      state = state.copyWith(
        status: ModelDownloadStatus.error,
        errorMessage: 'Wi-Fi connection recommended for 2.58 GB download. Enable cellular to proceed.',
      );
      return;
    }

    state = state.copyWith(
      status: ModelDownloadStatus.downloading,
      progress: 0.0,
      bytesDownloaded: 0,
      errorMessage: null,
      isSimulated: shouldSimulate,
    );

    if (shouldSimulate) {
      _startSimulatedDownload();
      return;
    }

    // Production network downloader implementation using Dio with redirect and streaming support
    try {
      final file = await _getModelFile();
      final downloadUrl = customUrl ?? defaultModelUrl;

      _cancelToken = CancelToken();
      final dio = Dio(
        BaseOptions(
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
          },
          connectTimeout: const Duration(seconds: 45),
          receiveTimeout: const Duration(minutes: 60),
          followRedirects: true,
          maxRedirects: 5,
        ),
      );

      await dio.download(
        downloadUrl,
        file.path,
        cancelToken: _cancelToken,
        onReceiveProgress: (received, total) {
          if (!mounted) return;
          final actualTotal = total > 0 ? total : LocalAiModelState.gemma4SizeBytes;
          state = state.copyWith(
            bytesDownloaded: received,
            totalBytes: actualTotal,
            progress: actualTotal > 0 ? received / actualTotal : 0.0,
          );
        },
      );

      if (!mounted) return;
      // Check the pinned SHA-256 before the model can be used; a mismatched
      // file is deleted (docs/DECISIONS.md D-013).
      if (!await GemmaModelFile().verify()) {
        state = state.copyWith(
          status: ModelDownloadStatus.error,
          errorMessage:
              'Downloaded model failed its checksum and was removed. Please try again.',
        );
        return;
      }
      if (!mounted) return;
      state = state.copyWith(
        status: ModelDownloadStatus.installed,
        progress: 1.0,
        bytesDownloaded: file.lengthSync(),
        modelPath: file.path,
        isSimulated: false,
        downloadSourceUrl: downloadUrl,
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return;
      final status = e.response?.statusCode;
      final statusMsg = status != null ? ' (HTTP $status)' : '';
      state = state.copyWith(
        status: ModelDownloadStatus.error,
        errorMessage:
            'Download failed$statusMsg: ${e.message ?? "Network error"}. You can tap "Simulate Demo" to test immediately or use "Import .litertlm File" to load offline weights.',
      );
    } catch (e) {
      state = state.copyWith(
        status: ModelDownloadStatus.error,
        errorMessage: 'Download failed: $e. You can use "Simulate Demo" or import a .litertlm file.',
      );
    }
  }

  /// Imports an existing local .litertlm model file (e.g. from user's Downloads or external drive)
  /// without requiring an in-app network download.
  Future<bool> importLocalModelFile(File sourceFile) async {
    try {
      if (!sourceFile.existsSync() || sourceFile.lengthSync() == 0) {
        state = state.copyWith(
          status: ModelDownloadStatus.error,
          errorMessage: 'Selected file is empty or does not exist.',
        );
        return false;
      }

      final targetFile = await _getModelFile();
      state = state.copyWith(
        status: ModelDownloadStatus.downloading,
        progress: 0.1,
        errorMessage: null,
      );

      await sourceFile.copy(targetFile.path);

      // Same pinned SHA-256 check as a download (D-013).
      if (!await GemmaModelFile().verify()) {
        state = state.copyWith(
          status: ModelDownloadStatus.error,
          errorMessage:
              'This file is not the expected Gemma 4 E2B model and was removed.',
        );
        return false;
      }

      final isSim = targetFile.lengthSync() < 1024 * 1024;
      state = state.copyWith(
        status: ModelDownloadStatus.installed,
        progress: 1.0,
        bytesDownloaded: targetFile.lengthSync(),
        modelPath: targetFile.path,
        isSimulated: isSim,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        status: ModelDownloadStatus.error,
        errorMessage: 'Failed to import local model: $e',
      );
      return false;
    }
  }

  void _startSimulatedDownload() {
    _simulatedDownloadTimer?.cancel();
    int currentBytes = 0;
    const chunkBytes = 277020000; // 10% per step

    _simulatedDownloadTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      currentBytes += chunkBytes;
      if (currentBytes >= LocalAiModelState.gemma4SizeBytes) {
        timer.cancel();
        try {
          final file = await _getModelFile();
          if (!file.existsSync()) {
            file.writeAsStringSync('LITERT_GEMMA_4_E2B_MOCK_PAYLOAD');
          }
          if (mounted) {
            state = state.copyWith(
              status: ModelDownloadStatus.installed,
              progress: 1.0,
              bytesDownloaded: LocalAiModelState.gemma4SizeBytes,
              modelPath: file.path,
            );
          }
        } catch (_) {}
      } else {
        if (mounted) {
          state = state.copyWith(
            bytesDownloaded: currentBytes,
            progress: currentBytes / LocalAiModelState.gemma4SizeBytes,
          );
        }
      }
    });
  }

  void cancelDownload() {
    _simulatedDownloadTimer?.cancel();
    _cancelToken?.cancel('Cancelled by user');
    if (mounted) {
      state = state.copyWith(
        status: ModelDownloadStatus.notDownloaded,
        progress: 0.0,
        bytesDownloaded: 0,
      );
    }
  }

  /// Deletes the local Gemma 4 model file and reclaims 2.58 GB storage.
  Future<void> deleteModel() async {
    _simulatedDownloadTimer?.cancel();
    _cancelToken?.cancel('Model deleted');
    try {
      final file = await _getModelFile();
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}

    if (mounted) {
      state = state.copyWith(
        status: ModelDownloadStatus.notDownloaded,
        progress: 0.0,
        bytesDownloaded: 0,
        modelPath: null,
      );
    }
  }

  @override
  void dispose() {
    _simulatedDownloadTimer?.cancel();
    _cancelToken?.cancel('Disposed');
    super.dispose();
  }
}

final localAiModelManagerProvider = StateNotifierProvider<LocalAiModelManager, LocalAiModelState>((ref) {
  return LocalAiModelManager();
});
