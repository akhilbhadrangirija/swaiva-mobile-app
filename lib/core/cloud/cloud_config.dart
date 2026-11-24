import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Remote Config keys. Remote Config only carries these two switches; it
/// never sees health data.
class CloudConfigKeys {
  CloudConfigKeys._();
  static const String geminiModel = 'gemini_model';
  static const String cloudEnabled = 'cloud_enabled';
}

/// Settings for the cloud writer path, read at call time so a Remote Config
/// change applies without a release.
@immutable
class CloudConfig {
  static const String defaultGeminiModel = 'gemini-3.8-flash';

  final String geminiModel;

  /// Kill switch: when false no cloud call is made for any purpose.
  final bool cloudEnabled;

  const CloudConfig({
    this.geminiModel = defaultGeminiModel,
    this.cloudEnabled = true,
  });

  static const CloudConfig defaults = CloudConfig();

  /// Builds a config from raw values, falling back to safe defaults for
  /// blank or malformed model names.
  factory CloudConfig.fromRaw({String? geminiModel, bool? cloudEnabled}) {
    final model = geminiModel?.trim() ?? '';
    final valid = RegExp(r'^[a-z0-9][a-z0-9.\-]{2,63}$').hasMatch(model);
    return CloudConfig(
      geminiModel: valid ? model : defaultGeminiModel,
      cloudEnabled: cloudEnabled ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CloudConfig &&
      other.geminiModel == geminiModel &&
      other.cloudEnabled == cloudEnabled;

  @override
  int get hashCode => Object.hash(geminiModel, cloudEnabled);

  @override
  String toString() =>
      'CloudConfig(model: $geminiModel, cloudEnabled: $cloudEnabled)';
}

/// Source of [CloudConfig]. `current` is read on every cloud call.
abstract class CloudConfigSource {
  CloudConfig get current;
}

/// Compiled defaults. Used in tests and when Firebase is not configured.
class StaticCloudConfigSource implements CloudConfigSource {
  @override
  final CloudConfig current;
  const StaticCloudConfigSource([this.current = CloudConfig.defaults]);
}

/// Firebase Remote Config backed source.
class RemoteCloudConfigSource implements CloudConfigSource {
  final FirebaseRemoteConfig _rc;

  RemoteCloudConfigSource._(this._rc);

  /// Sets defaults and activates the last fetched values without waiting for
  /// the network; a fresh fetch then runs in the background.
  static Future<CloudConfigSource> create({
    FirebaseRemoteConfig? remoteConfig,
  }) async {
    try {
      final rc = remoteConfig ?? FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 5),
          minimumFetchInterval: kDebugMode
              ? const Duration(minutes: 1)
              : const Duration(hours: 1),
        ),
      );
      await rc.setDefaults(const {
        CloudConfigKeys.geminiModel: CloudConfig.defaultGeminiModel,
        CloudConfigKeys.cloudEnabled: true,
      });
      await rc.activate();
      unawaited(
        rc.fetchAndActivate().then(
          (_) => _debugLog(rc, 'fetched'),
          onError: (Object e) => _debugLog(rc, 'fetch failed: $e'),
        ),
      );
      return RemoteCloudConfigSource._(rc);
    } catch (_) {
      return const StaticCloudConfigSource();
    }
  }

  /// Debug builds only: the fetch outcome and the two switch values (never
  /// health data; Remote Config carries none).
  static void _debugLog(FirebaseRemoteConfig rc, String outcome) {
    if (kDebugMode) {
      debugPrint(
        '[RemoteConfig] $outcome; status ${rc.lastFetchStatus.name}; '
        '${CloudConfigKeys.geminiModel}=${rc.getString(CloudConfigKeys.geminiModel)} '
        '(${rc.getValue(CloudConfigKeys.geminiModel).source.name}), '
        '${CloudConfigKeys.cloudEnabled}=${rc.getBool(CloudConfigKeys.cloudEnabled)}',
      );
    }
  }

  @override
  CloudConfig get current {
    try {
      return CloudConfig.fromRaw(
        geminiModel: _rc.getString(CloudConfigKeys.geminiModel),
        cloudEnabled: _rc.getBool(CloudConfigKeys.cloudEnabled),
      );
    } catch (_) {
      return CloudConfig.defaults;
    }
  }
}
