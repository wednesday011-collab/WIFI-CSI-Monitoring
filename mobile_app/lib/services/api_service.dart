import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/csi_result.dart';
import '../models/occupancy_stats.dart';
import '../models/csi_event.dart';
import '../models/security_status.dart';
import '../models/security_event.dart';

import '../models/system_settings.dart';
import '../config/server_config.dart';

class ApiService {
  static const String baseUrl = ServerConfig.apiBaseUrl;

  // 현재 재실 상태 조회
  Future<CsiResult> getStatus({
    String roomId = 'room001',
  }) async {
    final uri = Uri.parse('$baseUrl/status').replace(
      queryParameters: {
        'room_id': roomId,
      },
    );

    final response = await http.get(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return CsiResult.fromJson(data);
    } else {
      throw Exception(
        '상태 조회 실패: ${response.statusCode}',
      );
    }
  }

  // 분석 이력 조회
  Future<List<CsiResult>> getHistory({
    String roomId = 'room001',
    int limit = 100,
  }) async {
    final uri = Uri.parse('$baseUrl/history').replace(
      queryParameters: {
        'room_id': roomId,
        'limit': limit.toString(),
      },
    );

    final response = await http.get(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final List results = data['results'];

      return results
          .map((item) => CsiResult.fromJson(item))
          .toList();
    } else {
      throw Exception(
        '이력 조회 실패: ${response.statusCode}',
      );
    }
  }

  // 재실 통계 조회
  Future<Map<String, dynamic>> getStatistics({
    String roomId = 'room001',
  }) async {
    final uri = Uri.parse('$baseUrl/statistics').replace(
      queryParameters: {
        'room_id': roomId,
      },
    );

    final response = await http.get(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(
        '통계 조회 실패: ${response.statusCode}',
      );
    }
  }


  Future<OccupancyStats> getOccupancy({
    String roomId = 'room001',
    String period = 'today',
  }) async {

    final uri = Uri.parse('$baseUrl/occupancy').replace(
      queryParameters: {
        'room_id': roomId,
        'period': period,
      },
    );

    final response = await http.get(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);

      return OccupancyStats.fromJson(data);
    }

    throw Exception(
      '재실 통계 조회 실패: ${response.statusCode}',
    );
  }
  
  Future<List<CsiEvent>> getEvents({
    String roomId = 'room001',
    int limit = 50,
  }) async {
    final uri = Uri.parse('$baseUrl/events').replace(
      queryParameters: {
        'room_id': roomId,
        'limit': limit.toString(),
      },
    );

    final response = await http.get(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);

      final results = data['results'] as List;

      return results
          .map((item) => CsiEvent.fromJson(item))
          .toList();
    }

    throw Exception(
      '상태 변화 이력 조회 실패: ${response.statusCode}',
    );
  }

  Future<SecurityStatus> getSecurityStatus({
    String roomId = 'room001',
  }) async {
    final uri = Uri.parse(
      '$baseUrl/security/status',
    ).replace(
      queryParameters: {'room_id': roomId},
    );

    final response = await http.get(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      return SecurityStatus.fromJson(
        jsonDecode(response.body),
      );
    }

    throw Exception(
      '경비 상태 조회 실패: ${response.statusCode}',
    );
  }

  Future<SecurityStatus> startSecurity({
    String roomId = 'room001',
  }) async {
    final uri = Uri.parse(
      '$baseUrl/security/start',
    ).replace(
      queryParameters: {'room_id': roomId},
    );

    final response = await http.post(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      return SecurityStatus.fromJson(
        jsonDecode(response.body),
      );
    }

    throw Exception(
      '경비 시작 실패: ${response.statusCode}',
    );
  }

  Future<SecurityStatus> stopSecurity({
    String roomId = 'room001',
  }) async {
    final uri = Uri.parse(
      '$baseUrl/security/stop',
    ).replace(
      queryParameters: {'room_id': roomId},
    );

    final response = await http.post(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      return SecurityStatus.fromJson(
        jsonDecode(response.body),
      );
    }

    throw Exception(
      '경비 해제 실패: ${response.statusCode}',
    );
  }
  Future<List<SecurityEvent>> getSecurityEvents({
    String roomId = 'room001',
    int limit = 20,
  }) async {
    final uri = Uri.parse('$baseUrl/security/events').replace(
      queryParameters: {
        'room_id': roomId,
        'limit': limit.toString(),
      },
    );

    final response = await http.get(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final results = data['results'] as List;

      return results
          .map(
            (item) => SecurityEvent.fromJson(
              item as Map<String, dynamic>,
            ),
          )
          .toList();
    }

    throw Exception('경비 이벤트 조회 실패');
  }

    // 시스템 설정 조회
  Future<SystemSettings> getSettings({
    String roomId = 'room001',
  }) async {
    final uri = Uri.parse('$baseUrl/settings').replace(
      queryParameters: {
        'room_id': roomId,
      },
    );

    final response = await http.get(uri).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(
        utf8.decode(response.bodyBytes),
      );

      return SystemSettings.fromJson(data);
    }

    throw Exception(
      '시스템 설정 조회 실패: ${response.statusCode}',
    );
  }
  
  // 시스템 설정 변경
  Future<SystemSettings> updateSettings(
    SystemSettings settings,
  ) async {
    final uri = Uri.parse('$baseUrl/settings').replace(
      queryParameters: {
        'room_id': settings.roomId,
      },
    );

    final response = await http.put(
      uri,
      headers: {
        'Content-Type': 'application/json; charset=UTF-8',
      },
      body: jsonEncode(settings.toJson()),
    ).timeout(
      ServerConfig.requestTimeout,
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(
        utf8.decode(response.bodyBytes),
      );

      return SystemSettings.fromJson(data);
    }

    if (response.statusCode == 409) {
      throw Exception(
        '경비 모드를 해제한 후 설정을 변경해 주세요.',
      );
    }

    if (response.statusCode == 400 ||
        response.statusCode == 422) {
      throw Exception(
        '설정값이 올바르지 않습니다.',
      );
    }

    throw Exception(
      '시스템 설정 저장 실패: ${response.statusCode}',
    );
  }
}