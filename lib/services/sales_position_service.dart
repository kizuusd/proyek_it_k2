import 'dart:convert';

import 'package:http/http.dart' as http;

import 'attendance_service.dart';
import 'auth_service.dart';
import 'feature_debug_log.dart';
import 'session_service.dart';

const positionDebug = FeatureDebugLog('Posisi Sales');

class SalesTrackPoint {
  const SalesTrackPoint({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.recordedAt,
    this.source,
  });

  factory SalesTrackPoint.fromJson(Map<String, dynamic> json) {
    final accuracy = (json['accuracy'] as num?)?.toDouble();
    return SalesTrackPoint(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      accuracy: accuracy != null && accuracy.isFinite && accuracy > 0
          ? accuracy
          : null,
      recordedAt: DateTime.tryParse(json['recorded_at'] as String? ?? ''),
      source: json['source'] as String?,
    );
  }

  final double latitude;
  final double longitude;
  final double? accuracy;
  final DateTime? recordedAt;
  final String? source;
}

class SalesPosition {
  const SalesPosition({
    required this.id,
    required this.name,
    required this.salesCode,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.recordedAt,
    this.source,
    this.attendance,
<<<<<<< HEAD
    this.breakStarted,
    this.offRoute = false,
=======
    this.track = const [],
>>>>>>> ff0f4245c0711a0a1e1fd3b8544011bebffe2502
  });

  factory SalesPosition.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as int;
    final accuracy = (json['accuracy'] as num?)?.toDouble();
    final rawTrack = json['track'] as List<dynamic>? ?? const [];
    return SalesPosition(
      id: id,
      breakStarted: json['break_seconds'] == null ? null
          : DateTime.now().subtract(Duration(seconds: json['break_seconds'] as int)),
      offRoute: json['off_route'] == true,
      name: json['name'] as String,
      salesCode:
          (json['kode_sales'] as String?) ??
          'SLS-${id.toString().padLeft(3, '0')}',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      accuracy: accuracy != null && accuracy.isFinite && accuracy > 0
          ? accuracy
          : null,
      recordedAt: DateTime.tryParse(json['recorded_at'] as String? ?? ''),
      source: json['source'] as String?,
      attendance: json['attendance'] == null
          ? null
          : AttendanceRecord.fromJson(
              json['attendance'] as Map<String, dynamic>,
            ),
      track: rawTrack
          .map((e) => SalesTrackPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final DateTime? breakStarted;
  final bool offRoute;
  final int id;
  final String name;
  final String salesCode;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final DateTime? recordedAt;
  final String? source;
  final AttendanceRecord? attendance;
  final List<SalesTrackPoint> track;

  bool get hasPosition => latitude != null && longitude != null;
}

class SalesPositionException implements Exception {
  const SalesPositionException(this.message);

  final String message;
}

class BreakStatus {
  BreakStatus(this.seconds, this.running) : received = DateTime.now();
  final int seconds;
  final bool running;
  final DateTime received;

  int remainingAt(DateTime now) =>
      (seconds - (running ? now.difference(received).inSeconds : 0)).clamp(0, 3600);
}

class SalesPositionService {
  const SalesPositionService();

  Future<List<SalesPosition>> loadPositions() async {
    final headers = await _headers();
    final baseUrl = await AuthService.resolveBaseUrl();
    final uri = Uri.parse('$baseUrl/monitoring/positions');
    final response = await positionDebug.request(
      'GET /monitoring/positions',
      uri,
      () => http.get(uri, headers: headers).timeout(const Duration(seconds: 8)),
    );
    final body = _decode(response, 200);
    return (body['data'] as List).map((row) {
      return SalesPosition.fromJson(row as Map<String, dynamic>);
    }).toList();
  }

<<<<<<< HEAD
  Future<BreakStatus> dailyBreak({bool? active}) async {
    final headers = await _headers();
    final baseUrl = await AuthService.resolveBaseUrl();
    final uri = Uri.parse('$baseUrl/monitoring/break');
    final response = await (active == null
        ? http.get(uri, headers: headers)
        : http.put(uri, headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'active': active}))).timeout(const Duration(seconds: 8));
    if (response.statusCode == 409) {
      throw SalesPositionException(jsonDecode(response.body)['message'] as String);
    }
    final data = _decode(response, 200);
    return BreakStatus(data['remaining_seconds'] as int, data['active'] == true || data['overdue'] == true);
=======
  Future<List<SalesTrackPoint>> loadTrack(int salesId, {String? date}) async {
    final headers = await _headers();
    final baseUrl = await AuthService.resolveBaseUrl();
    final uri = Uri.parse('$baseUrl/monitoring/positions/$salesId/track')
        .replace(
          queryParameters: {
            if (date != null && date.isNotEmpty) 'date': date,
          },
        );
    final response = await positionDebug.request(
      'GET /monitoring/positions/$salesId/track',
      uri,
      () => http.get(uri, headers: headers).timeout(const Duration(seconds: 8)),
    );
    final body = _decode(response, 200);
    return (body['data'] as List? ?? const [])
        .map((row) => SalesTrackPoint.fromJson(row as Map<String, dynamic>))
        .toList();
>>>>>>> ff0f4245c0711a0a1e1fd3b8544011bebffe2502
  }

  Future<void> savePosition({
    required double latitude,
    required double longitude,
    required double accuracy,
  }) async {
    final headers = await _headers();
    final baseUrl = await AuthService.resolveBaseUrl();
    final uri = Uri.parse('$baseUrl/monitoring/positions');
    final response = await positionDebug.request(
      'POST /monitoring/positions',
      uri,
      () => http
          .post(
            uri,
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'latitude': latitude,
              'longitude': longitude,
              'accuracy': accuracy.isFinite && accuracy >= 0 ? accuracy : null,
            }),
          )
          .timeout(const Duration(seconds: 8)),
    );
    _decode(response, 201);
  }

  Future<Map<String, String>> _headers() async {
    final token = await SessionService().getToken();
    if (token == null) {
      positionDebug.event('Request dilewati karena sesi belum tersedia');
      throw const SalesPositionException(
        'Silakan masuk kembali untuk menggunakan monitoring posisi.',
      );
    }
    return {'Accept': 'application/json', 'Authorization': 'Bearer $token'};
  }

  Map<String, dynamic> _decode(http.Response response, int expectedStatus) {
    if (response.statusCode == 401) {
      throw const SalesPositionException(
        'Silakan masuk kembali melalui backend untuk menggunakan monitoring posisi.',
      );
    }
    if (response.statusCode == 403) {
      throw const SalesPositionException(
        'Akun ini tidak memiliki akses ke monitoring posisi.',
      );
    }
    if (response.statusCode != expectedStatus) {
      throw StateError(
        'Respons monitoring posisi tidak berhasil: ${response.statusCode}',
      );
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }
}
