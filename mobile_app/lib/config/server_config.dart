class ServerConfig {
  static const String host = 'YOUR_SERVER_HOST';

  static const String apiBaseUrl = 'https://$host/api';
  static const String wsBaseUrl = 'wss://$host/api';

  static const Duration requestTimeout = Duration(seconds: 5);
}