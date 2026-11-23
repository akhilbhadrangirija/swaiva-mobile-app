import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/cloud/cloud_config.dart';

void main() {
  group('CloudConfig', () {
    test('defaults: gemini-2.5-flash, cloud enabled', () {
      expect(CloudConfig.defaults.geminiModel, 'gemini-2.5-flash');
      expect(CloudConfig.defaults.cloudEnabled, isTrue);
    });

    test('accepts a valid Remote Config model name', () {
      final c = CloudConfig.fromRaw(geminiModel: ' gemini-2.5-flash-lite ');
      expect(c.geminiModel, 'gemini-2.5-flash-lite');
    });

    test('blank or malformed model name falls back to default', () {
      for (final bad in [null, '', '   ', 'Gemini Flash!', 'x', 'a/b']) {
        expect(
          CloudConfig.fromRaw(geminiModel: bad).geminiModel,
          CloudConfig.defaultGeminiModel,
          reason: 'input: $bad',
        );
      }
    });

    test('kill switch is honoured', () {
      expect(CloudConfig.fromRaw(cloudEnabled: false).cloudEnabled, isFalse);
      expect(CloudConfig.fromRaw().cloudEnabled, isTrue);
    });

    test('static source returns its config', () {
      const src = StaticCloudConfigSource(CloudConfig(cloudEnabled: false));
      expect(src.current.cloudEnabled, isFalse);
      expect(const StaticCloudConfigSource().current, CloudConfig.defaults);
    });
  });
}
