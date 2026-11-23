import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/ai/local_ai_model_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalAiModelManager Tests', () {
    test('Initial state is notDownloaded with 0 progress', () {
      final manager = LocalAiModelManager();
      expect(manager.state.status, ModelDownloadStatus.notDownloaded);
      expect(manager.state.progress, 0.0);
      expect(manager.state.bytesDownloaded, 0);
      expect(manager.state.totalBytes, LocalAiModelState.gemma4SizeBytes);
      expect(manager.state.formattedProgress, contains('0.0 MB / 2641.9 MB (0%)'));
      manager.dispose();
    });

    test('startDownload updates status to downloading and completes simulation', () async {
      final manager = LocalAiModelManager();

      await manager.startDownload(allowCellular: true, simulateForTest: true);
      expect(manager.state.status, ModelDownloadStatus.downloading);

      // Wait for simulated chunks to complete (10 chunks * 100ms = 1000ms)
      await Future<void>.delayed(const Duration(milliseconds: 1400));

      expect(manager.state.status, ModelDownloadStatus.installed);
      expect(manager.state.progress, 1.0);
      expect(manager.state.bytesDownloaded, LocalAiModelState.gemma4SizeBytes);

      // Delete model to clean up
      await manager.deleteModel();
      expect(manager.state.status, ModelDownloadStatus.notDownloaded);
      expect(manager.state.progress, 0.0);
      manager.dispose();
    });

    test('cancelDownload resets status to notDownloaded', () async {
      final manager = LocalAiModelManager();
      await manager.startDownload(allowCellular: true, simulateForTest: true);
      expect(manager.state.status, ModelDownloadStatus.downloading);

      manager.cancelDownload();
      expect(manager.state.status, ModelDownloadStatus.notDownloaded);
      expect(manager.state.progress, 0.0);
      manager.dispose();
    });
  });
}
