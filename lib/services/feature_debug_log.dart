import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class FeatureDebugLog {
  const FeatureDebugLog(this.label);

  final String label;

  void event(String message) {
    if (kDebugMode) debugPrint('[$label] $message');
  }

  void failure(String operation, Object error) {
    event('$operation gagal (${error.runtimeType})');
  }

  Future<http.Response> request(
    String operation,
    Uri uri,
    Future<http.Response> Function() send,
  ) async {
    if (!kDebugMode) return send();

    final timer = Stopwatch()..start();
    // Do not log queries, path parameters, headers, or payloads.
    final origin =
        uri.host.isNotEmpty && (uri.scheme == 'http' || uri.scheme == 'https')
        ? uri.origin
        : 'URL tidak valid';
    event('$operation ke $origin dimulai');
    try {
      final response = await send();
      event(
        '$operation HTTP ${response.statusCode} (${timer.elapsedMilliseconds} ms)',
      );
      return response;
    } catch (error) {
      failure('$operation setelah ${timer.elapsedMilliseconds} ms', error);
      rethrow;
    }
  }
}
