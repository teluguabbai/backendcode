import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants.dart';

/// Base HTTP client.
/// Automatically attaches the JWT Bearer token and handles 401 token refresh.
class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

  String? _accessToken;
  String? _refreshToken;

  // ── Token management ──────────────────────────────────────────────────────

  Future<void> loadTokens() async {
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString(AppConstants.kAccessToken);
    _refreshToken = prefs.getString(AppConstants.kRefreshToken);
  }

  Future<void> saveTokens(String access, String refresh) async {
    _accessToken = access;
    _refreshToken = refresh;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.kAccessToken, access);
    await prefs.setString(AppConstants.kRefreshToken, refresh);
  }

  Future<void> clearTokens() async {
    _accessToken = null;
    _refreshToken = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.kAccessToken);
    await prefs.remove(AppConstants.kRefreshToken);
  }

  bool get hasToken => _accessToken != null;
  String? get accessToken => _accessToken;

  /// Returns true if the access token exists and won't expire for at least
  /// [bufferSeconds] (default 5 min). Avoids an unnecessary HTTP refresh call.
  bool isAccessTokenFresh({int bufferSeconds = 300}) {
    if (_accessToken == null) return false;
    try {
      final parts = _accessToken!.split('.');
      if (parts.length != 3) return false;
      var payload = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      switch (payload.length % 4) {
        case 2: payload += '=='; break;
        case 3: payload += '='; break;
      }
      final data = jsonDecode(
        utf8.decode(base64.decode(payload)),
      ) as Map<String, dynamic>;
      final exp = data['exp'] as int?;
      if (exp == null) return false;
      return DateTime.fromMillisecondsSinceEpoch(exp * 1000)
          .isAfter(DateTime.now().add(Duration(seconds: bufferSeconds)));
    } catch (_) {
      return false;
    }
  }

  Map<String, String> get _authHeaders => {
        'Content-Type': 'application/json',
        if (_accessToken != null) 'Authorization': 'Bearer $_accessToken',
      };

  // ── HTTP helpers ──────────────────────────────────────────────────────────

  Future<http.Response> get(String url) async {
    var res = await http.get(Uri.parse(url), headers: _authHeaders);
    if (res.statusCode == 401) {
      final refreshed = await _tryRefresh();
      if (refreshed) res = await http.get(Uri.parse(url), headers: _authHeaders);
    }
    return res;
  }

  Future<http.Response> post(String url, Map<String, dynamic> body,
      {bool auth = true}) async {
    final headers = auth ? _authHeaders : {'Content-Type': 'application/json'};
    var res = await http.post(Uri.parse(url),
        headers: headers, body: jsonEncode(body));
    if (auth && res.statusCode == 401) {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        res = await http.post(Uri.parse(url),
            headers: _authHeaders, body: jsonEncode(body));
      }
    }
    return res;
  }

  Future<http.Response> patch(String url, Map<String, dynamic> body) async {
    var res = await http.patch(Uri.parse(url),
        headers: _authHeaders, body: jsonEncode(body));
    if (res.statusCode == 401) {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        res = await http.patch(Uri.parse(url),
            headers: _authHeaders, body: jsonEncode(body));
      }
    }
    return res;
  }

  Future<http.Response> delete(String url) async {
    var res = await http.delete(Uri.parse(url), headers: _authHeaders);
    if (res.statusCode == 401) {
      final refreshed = await _tryRefresh();
      if (refreshed) {
        res = await http.delete(Uri.parse(url), headers: _authHeaders);
      }
    }
    return res;
  }

  // ── Token refresh (public) ────────────────────────────────────────────────

  /// Proactively refresh the access token before long-lived connections
  /// (WebSockets) that can't auto-retry a 401. Returns true if the token
  /// is now valid (either it was already valid or refresh succeeded).
  Future<bool> ensureFreshToken() => _tryRefresh();

  // ── Internal ──────────────────────────────────────────────────────────────

  Future<bool> _tryRefresh() async {
    if (_refreshToken == null) return false;
    try {
      final res = await http.post(
        Uri.parse(AppConstants.tokenRefresh),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh': _refreshToken}),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        await saveTokens(
          data['access'] as String,
          data['refresh'] as String? ?? _refreshToken!,
        );
        return true;
      }
    } catch (_) {}
    await clearTokens();
    return false;
  }

  // ── Utility ───────────────────────────────────────────────────────────────

  /// Decode response body; throws [ApiException] on non-2xx.
  static Map<String, dynamic> decode(http.Response res) {
    final body = jsonDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return body as Map<String, dynamic>;
    }
    final msg = _extractError(body);
    throw ApiException(msg, res.statusCode);
  }

  static List<dynamic> decodeList(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final body = jsonDecode(res.body);
      if (body is List) return body;
      // DRF paginated: {"results": [...]}
      if (body is Map && body.containsKey('results')) {
        return body['results'] as List;
      }
    }
    final msg = _extractError(jsonDecode(res.body));
    throw ApiException(msg, res.statusCode);
  }

  static String _extractError(dynamic body) {
    if (body is Map) {
      for (final key in ['error', 'detail', 'non_field_errors']) {
        if (body.containsKey(key)) {
          final v = body[key];
          if (v is List) return v.join(' ');
          return v.toString();
        }
      }
      return body.values.map((v) => v is List ? v.join(' ') : v).join(' ');
    }
    return body.toString();
  }
}

class ApiException implements Exception {
  final String message;
  final int statusCode;
  const ApiException(this.message, this.statusCode);

  @override
  String toString() => 'ApiException($statusCode): $message';
}
