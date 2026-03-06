import '../core/constants.dart';
import '../models/user.dart';
import 'api_service.dart';

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  final _api = ApiService.instance;

  Future<({User user, String access, String refresh})> register({
    required String username,
    required String email,
    required String password,
    required String passwordConfirm,
    String? firstName,
    String? lastName,
    String? phone,
  }) async {
    final res = await _api.post(
      AppConstants.register,
      {
        'username': username,
        'email': email,
        'password': password,
        'password_confirm': passwordConfirm,
        if (firstName != null) 'first_name': firstName,
        if (lastName != null) 'last_name': lastName,
        if (phone != null) 'phone': phone,
      },
      auth: false,
    );
    final data = ApiService.decode(res);
    final tokens = data['tokens'] as Map<String, dynamic>;
    await _api.saveTokens(
      tokens['access'] as String,
      tokens['refresh'] as String,
    );
    return (
      user: User.fromJson(data['user'] as Map<String, dynamic>),
      access: tokens['access'] as String,
      refresh: tokens['refresh'] as String,
    );
  }

  Future<({User user, String access, String refresh})> login({
    required String username,
    required String password,
  }) async {
    final res = await _api.post(
      AppConstants.login,
      {'username': username, 'password': password},
      auth: false,
    );
    final data = ApiService.decode(res);
    final tokens = data['tokens'] as Map<String, dynamic>;
    await _api.saveTokens(
      tokens['access'] as String,
      tokens['refresh'] as String,
    );
    return (
      user: User.fromJson(data['user'] as Map<String, dynamic>),
      access: tokens['access'] as String,
      refresh: tokens['refresh'] as String,
    );
  }

  Future<void> logout() async {
    try {
      await _api.post(
        AppConstants.logout,
        {'refresh': _api.accessToken ?? ''},
      );
    } catch (_) {}
    await _api.clearTokens();
  }

  Future<User> getProfile() async {
    final res = await _api.get(AppConstants.profile);
    return User.fromJson(ApiService.decode(res));
  }

  Future<User> updateProfile({
    String? firstName,
    String? lastName,
    String? phone,
    String? bio,
  }) async {
    final res = await _api.patch(AppConstants.profile, {
      if (firstName != null) 'first_name': firstName,
      if (lastName != null) 'last_name': lastName,
      if (phone != null) 'phone': phone,
      if (bio != null) 'bio': bio,
    });
    return User.fromJson(ApiService.decode(res));
  }
}
