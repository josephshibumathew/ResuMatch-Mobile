import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../domain/auth_tokens.dart';
import '../domain/user.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(apiClientProvider));
});

/// Talks to the `/auth` endpoints. Returns domain models, never raw
/// `Response`/`Map`. Lets [DioException] propagate to callers per the
/// error-handling convention in CONTEXT.md.
class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  Future<void> signup({
    required String username,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    await _dio.post(
      '/auth/signup',
      data: {
        'username': username,
        'email': email,
        'password': password,
        'role': role.name,
      },
    );
  }

  /// Uses `/auth/login-json` (JSON body), not `/auth/login` (which expects
  /// `application/x-www-form-urlencoded` per `OAuth2PasswordRequestForm`)
  /// — see CONTEXT.md.
  Future<AuthTokens> login({
    required String username,
    required String password,
  }) async {
    final response = await _dio.post(
      '/auth/login-json',
      data: {'username': username, 'password': password},
    );
    return AuthTokens.fromJson(response.data as Map<String, dynamic>);
  }

  Future<User> getCurrentUser() async {
    final response = await _dio.get('/auth/me');
    return User.fromJson(response.data as Map<String, dynamic>);
  }

  /// Exchanges a refresh token for a new access token. Note the response
  /// carries no new refresh token — the backend reuses the existing one.
  Future<String> refresh(String refreshToken) async {
    final response = await _dio.post(
      '/auth/refresh',
      data: {'refresh_token': refreshToken},
    );
    return (response.data as Map<String, dynamic>)['access_token'] as String;
  }

  /// Client-side token discard only — no server-side session to worry
  /// about if this fails, so callers treat it as fire-and-forget.
  Future<void> logout() async {
    await _dio.post('/auth/logout');
  }
}
