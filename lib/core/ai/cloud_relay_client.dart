import 'dart:convert';

import 'package:dio/dio.dart';

import '../../app/config/app_constants.dart';
import '../security/pii_scrubber.dart';

class CloudRelayResponse {
  final String requestId;
  final String summary;
  final List<String> suggestedQuestions;
  final String safetyDisclaimer;

  CloudRelayResponse({
    required this.requestId,
    required this.summary,
    required this.suggestedQuestions,
    required this.safetyDisclaimer,
  });

  factory CloudRelayResponse.fromMap(Map<String, dynamic> map) {
    return CloudRelayResponse(
      requestId: map['request_id'] as String? ?? '',
      summary: map['summary'] as String? ?? '',
      suggestedQuestions: (map['suggested_questions'] as List? ?? [])
          .map((e) => e.toString())
          .toList(),
      safetyDisclaimer:
          map['safety_disclaimer'] as String? ??
          AppConstants.generalSafetyDisclaimer,
    );
  }
}

/// Client for the stateless Google Cloud Run AI relay.
/// Strictly enforces payload size limit (<32KB) and zero-persistence of PHI.
class CloudRelayClient {
  final Dio _dio;
  final String baseUrl;

  CloudRelayClient({Dio? dio, this.baseUrl = AppConstants.cloudRelayBaseUrl})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              headers: {'Content-Type': 'application/json'},
            ),
          );

  /// Dispatches a user-approved sanitized payload to Cloud Run.
  /// Strictly rejects payloads exceeding 32 KB.
  Future<CloudRelayResponse> dispatchReasonRequest({
    required SanitizedPayload payload,
    String? appCheckToken,
  }) async {
    final payloadBytes = utf8.encode(payload.formattedJson);
    if (payloadBytes.length > AppConstants.maxOutboundPayloadBytes) {
      throw ArgumentError(
        'Outbound payload size (${payloadBytes.length} bytes) exceeds strict 32 KB firewall boundary',
      );
    }

    final headers = <String, dynamic>{
      'Content-Type': 'application/json',
      'X-Payload-Sha256': payload.payloadSha256,
    };
    if (appCheckToken != null) {
      headers['Authorization'] = 'Bearer $appCheckToken';
    }

    try {
      final response = await _dio.post<dynamic>(
        '$baseUrl${AppConstants.cloudRelayReasonPath}',
        data: payload.rawMap,
        options: Options(headers: headers),
      );

      final data = response.data is Map<String, dynamic>
          ? response.data as Map<String, dynamic>
          : jsonDecode(response.data.toString()) as Map<String, dynamic>;

      return CloudRelayResponse.fromMap(data);
    } on DioException catch (e) {
      // Return safe fallback message without logging payload content
      throw Exception('Cloud relay request failed: ${e.message}');
    }
  }
}
