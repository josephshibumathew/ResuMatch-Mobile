import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/api/api_client.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/auth_state_provider.dart';

/// A single app-wide container, shared between the widget tree (via
/// [UncontrolledProviderScope] below) and code that lives outside it — the
/// Dio interceptor in `core/api/api_client.dart` has no `ref` of its own to
/// read providers from, so it calls into this container instead. See
/// "Calling Riverpod from outside the widget tree" in CONTEXT.md.
final providerContainer = ProviderContainer();

void main() {
  onUnauthorized = () {
    providerContainer.read(authStateProvider.notifier).logout();
  };

  runApp(
    UncontrolledProviderScope(
      container: providerContainer,
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'ResuMatch',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      routerConfig: router,
    );
  }
}
