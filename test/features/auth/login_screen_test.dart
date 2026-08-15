import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:resumatch_mobile/core/router/app_router.dart';
import 'package:resumatch_mobile/features/auth/data/auth_repository.dart';
import 'package:resumatch_mobile/features/auth/domain/auth_tokens.dart';
import 'package:resumatch_mobile/features/auth/domain/user.dart';
import 'package:resumatch_mobile/features/auth/presentation/login_screen.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  setUp(() {
    // No stored session -> AuthStateNotifier.build() resolves to `null`
    // without ever touching the (mocked) repository.
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform(
      {},
    );
  });

  testWidgets(
    'shows inline validation errors and never calls login when fields are empty',
    (tester) async {
      final mockRepo = MockAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(mockRepo)],
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Enter your username'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);
      verifyNever(
        () => mockRepo.login(
          username: any(named: 'username'),
          password: any(named: 'password'),
        ),
      );
    },
  );

  testWidgets('successful login redirects away to the student home route', (
    tester,
  ) async {
    final mockRepo = MockAuthRepository();
    when(
      () => mockRepo.login(
        username: any(named: 'username'),
        password: any(named: 'password'),
      ),
    ).thenAnswer(
      (_) async => const AuthTokens(
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
      ),
    );
    when(() => mockRepo.getCurrentUser()).thenAnswer(
      (_) async => const User(
        username: 'alice',
        email: 'alice@example.com',
        role: UserRole.student,
      ),
    );

    // Pumps the real app router (not just LoginScreen in isolation) so this
    // test exercises the actual mechanism that moves the user off the
    // login screen: the authStateProvider -> refreshListenable -> redirect
    // chain in core/router/app_router.dart, not a manual navigation call.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(mockRepo)],
        child: Consumer(
          builder: (context, ref, _) {
            final router = ref.watch(appRouterProvider);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_username_field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('login_username_field')),
      'alice',
    );
    await tester.enterText(
      find.byKey(const Key('login_password_field')),
      'super-secret',
    );
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    // Appears twice: the placeholder's AppBar title and its body text.
    expect(find.text('/student-home'), findsWidgets);
    expect(find.byKey(const Key('login_username_field')), findsNothing);
  });
}
