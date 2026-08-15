import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/domain/user.dart';
import '../../features/auth/presentation/auth_state_provider.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/signup_screen.dart';

/// Shown only while the very first app-start session check is running (see
/// `_redirect` below) — never during a login/signup attempt, which has its
/// own in-form loading state.
class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

/// Placeholder for a signed-in home route. Shows the route name (so
/// navigation stays verifiable) plus a logout action — the only real
/// behavior these routes get until their own feature session replaces
/// them with actual screens.
class _HomePlaceholderScreen extends ConsumerWidget {
  const _HomePlaceholderScreen(this.routeName);

  final String routeName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(routeName),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
            onPressed: () => ref.read(authStateProvider.notifier).logout(),
          ),
        ],
      ),
      body: Center(child: Text(routeName)),
    );
  }
}

/// go_router has no idea Riverpod exists, so `redirect` alone won't re-run
/// when [authStateProvider] changes on its own (e.g. login finishing). This
/// bridges the two: it's a [ChangeNotifier] that fires whenever the auth
/// state changes, and gets passed as go_router's `refreshListenable`, which
/// makes go_router re-evaluate `redirect` at that point. See "Riverpod +
/// go_router redirects" in CONTEXT.md.
class _AuthRefreshListenable extends ChangeNotifier {
  _AuthRefreshListenable(Ref ref) {
    ref.listen(authStateProvider, (previous, next) => notifyListeners());
  }
}

String? _redirect(Ref ref, GoRouterState state) {
  final authState = ref.read(authStateProvider);
  final location = state.matchedLocation;

  // Only the very first app-start check (no previous value at all) shows
  // the splash screen. A loading state during a login/signup attempt still
  // carries a previous value via `copyWithPrevious` (see
  // AuthStateNotifier.login/signup), so it falls through to the branches
  // below instead — the login/signup screens show their own loading state.
  if (authState.isLoading && !authState.hasValue) {
    return location == '/splash' ? null : '/splash';
  }

  final user = authState.valueOrNull;
  final isAuthRoute = location == '/login' || location == '/signup';

  if (user == null) {
    return isAuthRoute ? null : '/login';
  }

  final homeRoute = user.role == UserRole.student
      ? '/student-home'
      : '/recruiter-home';
  final onOtherRolesHome = switch (user.role) {
    UserRole.student => location == '/recruiter-home',
    UserRole.recruiter => location == '/student-home',
  };

  if (isAuthRoute || location == '/splash' || onOtherRolesHome) {
    return homeRoute;
  }

  return null;
}

/// App-wide go_router configuration. Each feature will replace its
/// placeholder builder with a real screen as it's implemented; the route
/// paths and names here are the stable contract other features can link to
/// via `context.goNamed(...)`. Auth-gating lives entirely in [_redirect] —
/// individual screens don't need to check login state themselves.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _AuthRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshListenable,
    redirect: (context, state) => _redirect(ref, state),
    routes: [
      GoRoute(
        path: '/splash',
        name: 'splash',
        builder: (context, state) => const _SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        name: 'signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/student-home',
        name: 'student-home',
        builder: (context, state) =>
            const _HomePlaceholderScreen('/student-home'),
      ),
      GoRoute(
        path: '/recruiter-home',
        name: 'recruiter-home',
        builder: (context, state) =>
            const _HomePlaceholderScreen('/recruiter-home'),
      ),
    ],
  );
});
