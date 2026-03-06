/// Central place for all server URLs.
///
/// Android emulator   → 10.0.2.2:8000
/// iOS simulator      → localhost:8000
/// Physical device    → your PC's LAN IP, e.g. 192.168.1.x:8000
/// Desktop (Windows)  → localhost:8000
class AppConstants {
  AppConstants._();

  // ── Change this to your server address ─────────────────────────────────────
  static const String _host = '192.168.0.57:9002';
  static const String _httpScheme = 'http';
  static const String _wsScheme = 'ws';
  // ───────────────────────────────────────────────────────────────────────────

  static const String baseUrl = '$_httpScheme://$_host';
  static const String wsBase  = '$_wsScheme://$_host';

  // REST endpoints
  static const String register     = '$baseUrl/api/register/';
  static const String login        = '$baseUrl/api/login/';
  static const String logout       = '$baseUrl/api/logout/';
  static const String profile      = '$baseUrl/api/profile/';
  static const String tokenRefresh = '$baseUrl/api/token/refresh/';
  static const String rooms        = '$baseUrl/api/rooms/';
  static const String calls        = '$baseUrl/api/calls/';
  static const String streams      = '$baseUrl/api/streams/';
  static const String webrtcConfig = '$baseUrl/api/webrtc-config/';
  static const String presence     = '$baseUrl/api/presence/';

  // WebSocket URL builders
  static String signalingWs(String roomId, String token) =>
      '$wsBase/ws/rtc/$roomId/?token=$token';

  static String streamChatWs(String streamId, String token) =>
      '$wsBase/ws/stream/$streamId/?token=$token';

  // SharedPreferences keys
  static const String kAccessToken  = 'access_token';
  static const String kRefreshToken = 'refresh_token';
}
