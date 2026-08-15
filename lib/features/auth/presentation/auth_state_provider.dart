import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/secure_storage.dart';
import '../data/auth_repository.dart';
import '../domain/user.dart';

/// App-wide session state, exposed as `AsyncValue<User?>`:
/// - loading with no previous value: still checking a stored token on app
///   start — the only case the router shows a splash screen for.
/// - `AsyncData(null)`: unauthenticated.
/// - `AsyncData(User)`: authenticated as that user.
/// - `AsyncError`: the last login/signup attempt failed; `valueOrNull`
///   still reflects whichever auth state was true before the attempt (see
///   `copyWithPrevious` usage below), so the router doesn't treat a failed
///   login as a reason to navigate anywhere.
final authStateProvider = AsyncNotifierProvider<AuthStateNotifier, User?>(
  AuthStateNotifier.new,
);

class AuthStateNotifier extends AsyncNotifier<User?> {
  AuthRepository get _repository => ref.read(authRepositoryProvider);

  @override
  Future<User?> build() async {
    final token = await SecureStorage.readAccessToken();
    if (token == null) return null;

    // Any 401 here is already retried-after-refresh (or the tokens are
    // already cleared) by the Dio interceptor in core/api/api_client.dart
    // before this call ever sees the error — so reaching the catch below
    // means the session genuinely can't be restored.
    try {
      return await _repository.getCurrentUser();
    } catch (_) {
      await SecureStorage.clearAll();
      return null;
    }
  }

  Future<void> login(String username, String password) async {
    state = const AsyncLoading<User?>().copyWithPrevious(state);
    state = await AsyncValue.guard(() async {
      final tokens = await _repository.login(
        username: username,
        password: password,
      );
      await SecureStorage.saveAccessToken(tokens.accessToken);
      await SecureStorage.saveRefreshToken(tokens.refreshToken);
      return _repository.getCurrentUser();
    });
  }

  /// Signs up, then logs the new user straight in rather than sending them
  /// back to a login screen — the role they picked at signup determines
  /// which home screen the router lands them on.
  Future<void> signup({
    required String username,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    state = const AsyncLoading<User?>().copyWithPrevious(state);
    state = await AsyncValue.guard(() async {
      await _repository.signup(
        username: username,
        email: email,
        password: password,
        role: role,
      );
      final tokens = await _repository.login(
        username: username,
        password: password,
      );
      await SecureStorage.saveAccessToken(tokens.accessToken);
      await SecureStorage.saveRefreshToken(tokens.refreshToken);
      return _repository.getCurrentUser();
    });
  }

  Future<void> logout() async {
    unawaited(_repository.logout().catchError((_) {}));
    await SecureStorage.clearAll();
    state = const AsyncData(null);
  }
}
