import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_storage.dart';

/// Base URL of the ResuMatch backend (FastAPI, deployed on Render).
const String kApiBaseUrl = 'https://resumatch-backend-q5qo.onrender.com';

/// Endpoints that issue or check credentials directly. A 401 from one of
/// these means "wrong credentials" or "the refresh token itself is dead" —
/// not "access token expired" — so the refresh-and-retry logic below must
/// never run for them. Running it anyway would be pointless (login/signup
/// don't send a bearer token to begin with) or, for `/auth/refresh`, risk
/// looping on its own failure.
const _authEndpoints = {
  '/auth/login',
  '/auth/login-json',
  '/auth/signup',
  '/auth/refresh',
};

/// Called once a 401 has survived a refresh attempt (or there was no
/// refresh token to try) — i.e. the session is genuinely gone. Assigned in
/// `main.dart` to `authStateProvider.logout()` via the app's global
/// `ProviderContainer`; see the "Calling Riverpod from outside the widget
/// tree" note in CONTEXT.md for why a plain callback is used here instead
/// of injecting `ref` (this file has no provider of its own to read from).
typedef UnauthorizedHandler = void Function();
UnauthorizedHandler? onUnauthorized;

/// Riverpod provider exposing a single configured [Dio] instance. Inject
/// this into repositories with `ref.read(apiClientProvider)` rather than
/// constructing Dio directly, so every request shares the same base URL,
/// headers, and auth/401 interceptor.
final apiClientProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: kApiBaseUrl,
      headers: {'Content-Type': 'application/json'},
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await SecureStorage.readAccessToken();
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final isAuthEndpoint = _authEndpoints.contains(
          error.requestOptions.path,
        );
        if (error.response?.statusCode != 401 || isAuthEndpoint) {
          handler.next(error);
          return;
        }

        final refreshToken = await SecureStorage.readRefreshToken();
        if (refreshToken != null) {
          try {
            // A bare Dio (no interceptors) so a failed refresh can't
            // recurse back into this same onError handler.
            final refreshDio = Dio(BaseOptions(baseUrl: kApiBaseUrl));
            final refreshResponse = await refreshDio.post(
              '/auth/refresh',
              data: {'refresh_token': refreshToken},
            );
            final newAccessToken =
                (refreshResponse.data as Map<String, dynamic>)['access_token']
                    as String;
            await SecureStorage.saveAccessToken(newAccessToken);

            final retryOptions = error.requestOptions;
            retryOptions.headers['Authorization'] = 'Bearer $newAccessToken';
            final retryResponse = await dio.fetch(retryOptions);
            handler.resolve(retryResponse);
            return;
          } catch (_) {
            // Refresh failed too — fall through to the logged-out path.
          }
        }

        await SecureStorage.clearAll();
        onUnauthorized?.call();
        handler.next(error);
      },
    ),
  );

  return dio;
});
