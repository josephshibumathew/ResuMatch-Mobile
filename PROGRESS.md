# ResuMatch Mobile — Progress

## Stage 0: Scaffold — ✅ complete (2026-08-15)

Set up the project skeleton and documentation; no feature logic yet.

- Read `../ResuMatch/backend` (main.py, config.py, all routes, all models, auth, chat_server.py) and confirmed the real API contract in `CONTEXT.md`, correcting several routes/events the original brief assumed incorrectly.
- Added `flutter_riverpod`, `go_router`, `dio`, `flutter_secure_storage`, `socket_io_client`, `google_fonts` via `flutter pub add` (versions resolved by pub, recorded in `pubspec.yaml`).
- Created the feature-first `lib/` folder structure: `core/{api,router,theme,storage}`, `features/{auth,resume,jobs,applications,chat,mock_interview,recruiter}/{data,domain,presentation}` (empty, `.gitkeep` only), `shared/widgets`.
- Implemented core infrastructure:
  - `core/storage/secure_storage.dart` — JWT read/write/delete wrapper.
  - `core/api/api_client.dart` — Riverpod `Provider<Dio>` with base URL, JSON headers, JWT-attach interceptor, and a 401 hook (`onUnauthorized` callback — clears the token now, auth feature wires the redirect-to-login side later).
  - `core/theme/app_theme.dart` — light/dark `ThemeData`, `AppColors` (Tailwind blue/slate scale from the web app), `AppSpacing` scale, Google Fonts "Inter".
  - `core/router/app_router.dart` — go_router skeleton: `/login`, `/signup`, `/student-home`, `/recruiter-home`, each a placeholder `Scaffold`.
  - `main.dart` — `ProviderScope` + `MaterialApp.router` wired to the theme and router.
- Replaced the default counter widget test with a smoke test asserting the app boots to `/login`.
- `flutter analyze`: no issues. `flutter test`: 1/1 passing. `flutter run -d chrome`: verified app launches and renders the `/login` placeholder.

## Stage 1: Auth — ✅ complete (2026-08-16)

Full signup/login/session flow: domain models, repository, session state, screens, router gating, and the 401→refresh→retry interceptor. Spec and acceptance criteria: `docs/features/01_auth.md`.

- `features/auth/domain`: `User` (username, email, `UserRole`), `AuthTokens`.
- `features/auth/data`: `AuthRepository` (`signup`, `login` via `/auth/login-json`, `getCurrentUser`, `refresh`, `logout`), letting `DioException` propagate per convention.
- `features/auth/presentation`: `authStateProvider` (`AsyncNotifierProvider<AuthStateNotifier, User?>` — loading/data(null)/data(User)/error represents unknown/unauthenticated/authenticated/last-attempt-failed), `LoginScreen`, `SignupScreen`, `auth_error_message.dart` (maps `DioException` → user-facing copy, distinguishing 401/400/network/server errors).
- `core/api/api_client.dart`: interceptor now does 401 → attempt `/auth/refresh` → retry the original request on success; on failure, clears tokens and calls `onUnauthorized`. Auth endpoints themselves (`login`, `login-json`, `signup`, `refresh`) are excluded from this so a wrong-password 401 is never mistaken for an expired-token 401.
- `core/router/app_router.dart`: added `/splash` (shown only for the true first-load check), redirect logic gating `/student-home`/`/recruiter-home` by auth state + role, and a logout action on both home placeholders.
- `main.dart`: global `ProviderContainer` + `UncontrolledProviderScope` so the Dio interceptor (outside the widget tree) can call `authStateProvider.notifier.logout()`.
- Tests: `test/features/auth/login_screen_test.dart` (empty-field validation with `verifyNever`; a mocktail-mocked successful login proving the full `authStateProvider` → `refreshListenable` → router-redirect chain actually moves the user off `/login`). `test/widget_test.dart` updated for the new auth-gated boot flow. Uses `flutter_secure_storage`'s first-party `TestFlutterSecureStoragePlatform` fake rather than mocking platform channels by hand.
- `flutter analyze`: no issues. `flutter test`: 3/3 passing.
- Live verification (real Chrome, release build, against the deployed backend): login/signup screens render and the form fill/submit path works end-to-end at the UI level, but `POST /auth/signup` and `POST /auth/login-json` are both currently returning HTTP 500 on the live backend (confirmed via `curl`, independent of the Flutter app — `/healthz` is fine, so this looks like a DB-connectivity issue on the deployed service, out of scope for this session). Full manual pass (signup → home → logout → login → home → restart) could not be completed as a result — see `docs/features/01_auth.md` for exactly what was and wasn't verified, and the CORS finding (the live backend's `ALLOWED_ORIGINS` doesn't include localhost, which matters for any future local web testing).

## Next up: Stage 2 — Resume Analysis

- Build `features/resume` following the same `data`/`domain`/`presentation` + repository pattern established in Stage 1.
- Endpoints: `POST /student/upload-resume` (multipart PDF, Stage-1 analysis + job matches), `POST /student/analyze-resume` (Stage-2 job-specific analysis), `GET /student/resume-analysis`, `GET /student/download-improved-resume` / `download-tailored-resume` — see `CONTEXT.md`.
- `/student-home` stops being a placeholder here — first real student screen, so this is also where a resume-upload entry point needs a home.
- **Before starting**: retry the `curl` command in `docs/features/01_auth.md`'s live-verification section to confirm the backend's `/auth` routes are healthy again, and if so, do the manual auth pass that Stage 1 couldn't complete.

## Decisions made

- **`/auth/login-json` over `/auth/login`**: the brief pointed at `/auth/login`, but that endpoint expects `OAuth2PasswordRequestForm` (form-urlencoded). `/auth/login-json` accepts a plain JSON body and returns the identical token response — simpler for Dio, no behavior difference. Documented in `CONTEXT.md`.
- **No `riverpod_generator`**: plain `Provider`/`AsyncNotifierProvider`/`NotifierProvider` are enough for a beginner-scale app and avoid a build_runner step; revisit only if boilerplate becomes a real pain later.
- **`socket_io_client: ^3.1.6`** chosen (not 2.x) to match the Socket.IO v5 / Engine.IO v4 protocol spoken by `python-socketio==5.16.0` on the backend.
- **401 handling was a hook in Stage 0, now a full flow (Stage 1)**: `core/api/api_client.dart`'s interceptor now attempts a refresh-and-retry before giving up, and `onUnauthorized` is wired to `authStateProvider.logout()`.
- **Feature folders use `data`/`domain`/`presentation`** (not `datasources`/`models`/`repositories`/`bloc` or similar) — matches the brief exactly, kept for consistency across all seven features.
- **Design tokens sourced from the web app's Tailwind config** (`primary` = blue 50–900, `secondary` = slate 50–900) rather than inventing a new palette, so the mobile app visually matches the existing web product.
- **`authStateProvider` is `AsyncNotifier<User?>`, not a custom sealed class**: `AsyncValue`'s built-in loading/data/error already models unknown/unauthenticated(`data(null)`)/authenticated(`data(User)`)/attempt-failed — a bespoke state type would just duplicate that. The one subtlety (documented in code and `docs/features/01_auth.md`) is using `copyWithPrevious` in `login()`/`signup()` so an in-flight attempt doesn't get mistaken for the initial app-start loading state by the router.
- **Riverpod ↔ go_router redirects**: `core/router/app_router.dart` bridges the two with a small `ChangeNotifier` (`_AuthRefreshListenable`) that calls `ref.listen(authStateProvider, ...)` and forwards to go_router's `refreshListenable`. This is the standard pattern for reactive redirects when the router itself is built via `ref.watch` in a `Provider` — needed because go_router has no native Riverpod awareness.
- **Calling Riverpod from outside the widget tree**: the Dio interceptor lives in a plain top-level function with no `ref`. `main.dart` creates one app-wide `providerContainer` and passes it to `UncontrolledProviderScope` (instead of `ProviderScope`), so both the widget tree and non-widget code (the interceptor's `onUnauthorized` callback) share the same container and can call `providerContainer.read(...)`. Documented in `CONTEXT.md` since it'll likely recur (e.g. a future push-notification handler).
- **mocktail for repository mocking in tests** (user confirmed when asked): added as a dev dependency rather than hand-writing fake repository subclasses — standard, no code generation, and will be reused for `JobsRepository`/`ChatRepository`/etc. in later stages.
- **`flutter_secure_storage`'s own `TestFlutterSecureStoragePlatform`** (from `package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart`) is used in widget tests instead of hand-mocking its platform channel — it's a first-party in-memory fake shipped with the package specifically for this.

## Known issues / TODO

- **Live backend `/auth` routes are currently returning HTTP 500** (`POST /auth/signup`, `POST /auth/login-json`), confirmed independent of the Flutter app via `curl`; `/healthz` is fine, so this looks like a database-connectivity problem on the deployed Render service. Blocked Stage 1's live manual verification pass — retry before starting Stage 2 (see `docs/features/01_auth.md`).
- **CORS**: the live backend's production `ALLOWED_ORIGINS` doesn't appear to include any `localhost` origin, so testing a local Flutter web build against the live backend hits CORS errors in a normal browser. Not an app bug, but worth knowing for any future local web debugging — either run a local backend, or use a CORS-disabled browser instance for manual checks.
- `GET /jobs` requires auth (not public, despite the "Public jobs" grouping in the original brief) — worth double-checking against `../ResuMatch/backend/routes/job_routes.py` again if a future session hits unexpected 401s there.
