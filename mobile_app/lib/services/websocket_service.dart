import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter/foundation.dart';

import '../config/server_config.dart';
import '../models/csi_result.dart';

class WebSocketService {
  static const String baseUrl = ServerConfig.wsBaseUrl;

  WebSocketChannel? _channel;

  // WebSocket 서버 연결
  Future<void> connect({
    String roomId = 'room001',
  }) async {
    await disconnect();

    final uri = Uri.parse('$baseUrl/ws/$roomId');

    debugPrint('[WebSocket] 연결 시도: $uri');

    final channel = WebSocketChannel.connect(uri);
    _channel = channel;

    try {
      await channel.ready.timeout(
        ServerConfig.requestTimeout,
      );

      if (!identical(_channel, channel)) {
        throw StateError('연결 시도가 취소되었습니다.');
      }

      debugPrint('[WebSocket] 연결 성공!');
    } catch (e) {
      debugPrint('[WebSocket] 연결 실패: $e');

      if (identical(_channel, channel)) {
        await disconnect();
      }

      rethrow;
    }
  }

  // 실시간 분석 결과 수신
  Stream<CsiResult> get stream {
    final channel = _channel;

    if (channel == null) {
      throw StateError('WebSocket이 연결되지 않았습니다.');
    }

    return channel.stream.map((message) {
      final data = jsonDecode(message as String);

      return CsiResult.fromJson(data);
    });
  }

  // WebSocket 연결 종료
  Future<void> disconnect() async {
    final channel = _channel;
    _channel = null;

    if (channel == null) return;

    try {
      await channel.sink.close().timeout(
        const Duration(seconds: 2),
      );

      debugPrint('[WebSocket] 연결 종료');
    } catch (e) {
      debugPrint('[WebSocket] 종료 처리 실패: $e');
    }
  }
}