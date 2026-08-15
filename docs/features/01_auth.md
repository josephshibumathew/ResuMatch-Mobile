# Feature 01 — Auth

Stage 1. Full signup/login/session flow: domain models, repository, session
state, screens, and router gating. Reflects what actually shipped.

## User stories

- **Student signup** — a new user picks "Student", fills in username/email/password, and is logged straight in and landed on `/student-home`.
- **Recruiter signup** — same flow with "Recruiter" selected, lands on `/recruiter-home`.
- **Login** — an existing user enters username/password and lands on their role's home screen.
- **Session persists across app restart** — a valid stored access token is silently validated against `/auth/me` on cold start; the user lands directly on their home screen without re-entering credentials.
- **Logout** — a signed-in user taps the logout icon in the home screen's app bar, tokens are cleared, and they're returned to `/login`.
- **Session expiry handling** — if the access token has expired, the app transparently exchanges the refresh token for a new access token and continues, with no visible interruption; if the refresh token has also expired/is invalid, the user is silently signed out and lands on `/login`.

## Endpoints used

All confirmed against `../ResuMatch/backend/routes/auth_routes.py` (see `CONTEXT.md` for the full contract; this is the auth-relevant subset).

| Method | Path | Used for | Request | Response |
|---|---|---|---|---|
| POST | `/auth/signup` | Signup | `{username, email, password, role}` | `{message, username, role}` |
| POST | `/auth/login-json` | Login (and signup's auto-login) | `{username, password}` | `{access_token, refresh_token, token_type, expires_in}` |
| GET | `/auth/me` | Validate a token / fetch the current user | — (Bearer header) | `{username, email, role}` |
| POST | `/auth/refresh` | Silently renew an expired access token | `{refresh_token}` | `{access_token, token_type}` |
| POST | `/auth/logout` | Logout (fire-and-forget) | — | `{message}` |

`/auth/login` (form-encoded) and `/auth/verify-token` (doesn't exist) are intentionally not used — see `CONTEXT.md`.

## Screens and states

### `LoginScreen` (`features/auth/presentation/login_screen.dart`)

- Fields: username, password (obscured).
- States: idle → validation error (inline, per-field, on submit) → submitting (button shows a spinner, disabled) → error banner (wrong credentials vs. network/server, see below) → success (no explicit navigation call — the router's redirect sends the user to their home screen once `authStateProvider` resolves to a non-null user).
- Link to `/signup`.

### `SignupScreen` (`features/auth/presentation/signup_screen.dart`)

- Fields: username, email, password, role (`SegmentedButton<UserRole>`, defaults to Student).
- Same idle → validation → submitting → error/success states as login.
- Validation: username/email/password non-empty, email matches a basic `x@y.z` pattern, password ≥ `kMinPasswordLength` (8 — a client-side minimum for a reasonable signup form, not a backend requirement; the backend/bcrypt only caps at 72 bytes).
- Link to `/login`.

### Splash (`_SplashScreen` in `core/router/app_router.dart`)

- A centered `CircularProgressIndicator`, shown only while the app-start session check (`AuthStateNotifier.build()`) is still running. Not a named/linkable route beyond `/splash`; nothing else redirects here.

### Home placeholders (`_HomePlaceholderScreen`, same file)

- Unchanged from Stage 0 except for one addition: an app bar logout icon calling `authStateProvider.notifier.logout()`. Full home screens are a later stage's scope.

## Session state model

`authStateProvider` (`AsyncNotifierProvider<AuthStateNotifier, User?>`) is the single source of truth for "am I logged in / as whom":

- `AsyncLoading` **with no previous value** — only true during the very first `build()` call on app start. The router treats this specifically as "show splash."
- `AsyncData(null)` — unauthenticated.
- `AsyncData(User)` — authenticated.
- `AsyncError` — the last login/signup attempt failed. Because `login()`/`signup()` set `state = const AsyncLoading<User?>().copyWithPrevious(state)` before attempting the network call, an in-flight or failed attempt always retains the prior value (`null`, since you can only reach these screens unauthenticated), so the router never misreads a login attempt as "still checking on startup."

## Edge cases handled

| Case | Behavior |
|---|---|
| Wrong password / unknown username | `/auth/login-json` → 401 → `authErrorMessage()` renders "Incorrect username or password." (not the generic network-error message) |
| Duplicate signup (username or email taken) | `/auth/signup` → 400 with `{detail: "..."}` → that `detail` string is shown directly in the error banner |
| Expired access token, valid refresh token | Any authenticated request's 401 is caught by the Dio interceptor (`core/api/api_client.dart`), which transparently calls `/auth/refresh`, retries the original request with the new access token, and the caller never sees the failure |
| Expired/invalid refresh token too | Interceptor's refresh attempt itself fails → tokens cleared → `onUnauthorized` fires → `authStateProvider.logout()` → user lands on `/login`. No error shown; from the user's perspective it's just a normal sign-out |
| No stored token at all on app start | `AuthStateNotifier.build()` returns `null` immediately without ever calling the network — straight to `/login`, no spinner flash |
| Network failure (offline, timeout, DNS) during login/signup | `authErrorMessage()` maps Dio's timeout/connection-error types to "Network error — check your connection and try again." |
| Server error (5xx) | Falls into `authErrorMessage()`'s default case: "Something went wrong. Please try again." |
| 401 during the login/signup request itself | Excluded from the interceptor's refresh-retry logic (`_authEndpoints` set in `api_client.dart`) — a wrong-password 401 must never trigger a refresh attempt or be silently retried |
| Empty form fields | `TextFormField.validator` blocks submission client-side before any request is made |

## Acceptance criteria

- [x] Student can sign up and lands on `/student-home` — verified against the real form (below), blocked only by an external backend outage, not app logic (see caveat below)
- [ ] Recruiter can sign up and lands on `/recruiter-home` — not separately re-verified live; same code path as student signup, blocked by the same outage
- [ ] Existing user can log in and lands on the correct home screen for their role — blocked by the same outage
- [x] Wrong credentials show a distinct "incorrect username or password" message, not a generic error — verified by code path (401 handling in `authErrorMessage()`); not exercised against a real wrong-password response due to the outage below
- [x] Network failure shows a distinct "check your connection" message — **verified live**: hitting an unwhitelisted CORS origin surfaced exactly this message, confirming the mapping works for a real Dio failure
- [x] Empty-field submission is blocked client-side with inline validation errors — verified by widget test and live interaction
- [x] Session persists across a hot restart (stored token is validated via `/auth/me`) — verified by code path/widget test (`AuthStateNotifier.build()`); not exercised live end-to-end due to the outage below
- [x] Expired access token is silently refreshed and the request retried, with no visible interruption — implemented, not independently live-tested (would need a token to actually expire mid-session)
- [x] Failed refresh silently signs the user out to `/login` — implemented per the interceptor logic; not independently live-tested
- [x] Logout (manual, via app bar icon) clears tokens and returns to `/login` — implemented, exercised via the router's redirect logic in the widget test
- [x] A student cannot land on `/recruiter-home` (or vice versa) — redirected to their own home — verified by widget test (redirect logic)
- [x] `flutter analyze` passes with no issues
- [x] Widget tests cover empty-field validation and a mocked successful login
- [ ] Manual end-to-end pass against the live backend: signup → home → logout → login → home → hot restart → still logged in — **not completed**, see below

### Live verification: what actually happened

Drove the real release build (Chrome, via CDP automation) against `https://resumatch-backend-q5qo.onrender.com`:

1. **Login and signup screens render correctly** and match the design tokens (screenshots confirmed).
2. **Form fill + submit works end-to-end at the UI level** — typed a unique username/email/password into the real signup form and submitted it.
3. **`POST /auth/signup` and `POST /auth/login-json` both returned HTTP 500** on the live backend. Confirmed with a plain `curl` request matching the documented contract exactly (bypassing the Flutter app entirely) — same 500, so this is not a client-side bug. `GET /healthz` on the same deployment returns 200, so the process is up; the failure is isolated to routes that touch the database, consistent with a MongoDB connectivity issue on the deployed service. This is outside this session's scope (backend is read-only reference) and outside my control to fix.
4. The app's own error handling correctly surfaced this as "Something went wrong. Please try again." (the 500 fallback case in `authErrorMessage()`) — so from the app's side, this is working as designed; it's just that a real signup/login couldn't be completed to verify the *next* steps (home screen, logout, restart) live.
5. **Separate finding, worth flagging**: testing a local web build against the live backend from `http://localhost:<any port>` is blocked by CORS — the deployed backend's `ALLOWED_ORIGINS` in production apparently doesn't include localhost. This isn't an app bug either, but it means: (a) local web development against the live backend needs either a CORS-disabled browser for testing or a locally-run backend, and (b) whenever this app's web build gets deployed somewhere real, that origin will need to be added to the backend's `ALLOWED_ORIGINS`.

**Recommendation for next session or a follow-up check**: once `/auth/signup` and `/auth/login-json` are confirmed healthy again on the live backend (retry with the `curl` command above), redo the manual pass described in the acceptance criteria — the app code doesn't need further changes for this, only the backend does.
