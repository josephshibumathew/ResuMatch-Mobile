# ResuMatch Mobile — Context

**Read this file at the start of every session.** It is the permanent reference for the project: what it is, what the backend actually exposes, how the app is organized, and the conventions to follow so future sessions stay consistent with past ones.

> **Do not modify anything in `../ResuMatch`. It is read-only reference for the backend contract.**

## Project summary

ResuMatch Mobile is a Flutter (Android/iOS/Web) companion app to the existing ResuMatch web platform — a resume-analysis and job-matching product where students upload resumes, get AI-generated analysis and job matches, practice AI mock interviews, and chat with recruiters, while recruiters post jobs, review applicants, and get AI-assisted candidate analysis. The mobile app talks to the same FastAPI + MongoDB backend the web frontend uses; it does not have its own backend.

## Backend API contract

Confirmed by reading `../ResuMatch/backend` directly (`main.py`, `config.py`, `routes/*.py`, `models/*.py`, `auth/*.py`, `sockets/chat_server.py`) on 2026-08-15. **This corrects several assumptions from the original task brief** — a number of routes it listed don't exist; the actual shapes are below. Re-verify against the backend source if anything here looks stale.

- **Base URL (prod):** `https://resumatch-backend-q5qo.onrender.com`
- **Auth:** JWT access token in `Authorization: Bearer <token>` header. Tokens are signed HS256, carry `sub` (username), `email`, `username`, `role`, `type` ("access" or "refresh"), `exp`, `iat`. Access tokens expire in 60 minutes by default; refresh tokens in 7 days.
- **CORS:** wide open in this backend (`allow_origins` includes `*` outside production); not a concern for the mobile client.

### Auth (`/auth` — `routes/auth_routes.py`)

| Method | Path | Auth | Body | Response |
|---|---|---|---|---|
| POST | `/auth/signup` | none | JSON `{username, email, password, role}` (`role`: `"student"` \| `"recruiter"`) | `{message, username, role}` |
| POST | `/auth/login` | none | **form-urlencoded** (`OAuth2PasswordRequestForm`): `username`, `password` | `{access_token, refresh_token, token_type: "bearer", expires_in}` |
| POST | `/auth/login-json` | none | JSON `{username, password}` | same shape as `/auth/login` |
| POST | `/auth/refresh` | none | JSON `{refresh_token}` | `{access_token, token_type}` |
| GET | `/auth/me` | Bearer | — | `{username, email, role}` |
| POST | `/auth/logout` | none | — | `{message}` (client-side token discard; no server-side revocation) |

**Use `/auth/login-json`, not `/auth/login`**, from the Dio client — it's plain JSON and avoids building a form-encoded body. There is no `/auth/verify-token` endpoint; use `GET /auth/me` to validate a stored token on app start (401 means it's invalid/expired).

**As of 2026-08-16, `/auth/signup` and `/auth/login-json` are returning HTTP 500 on the live deployment** (confirmed with a plain `curl`, independent of this app; `/healthz` returns 200 fine, so this looks like a database-connectivity issue on the deployed service, not a routing/CORS problem). This blocked Stage 1's live manual verification — see `docs/features/01_auth.md` and `PROGRESS.md`. Re-check before trusting live auth testing in a new session.

**CORS**: the deployed backend's production `ALLOWED_ORIGINS` does not appear to include any `localhost` origin (only specific deployed frontend domains). Testing a local Flutter **web** build against the live backend from a normal browser will fail with CORS errors regardless of port. This doesn't affect native (Android/iOS/macOS/Windows/Linux) targets — CORS is a browser-only restriction — but matters for any local web debugging, and means this app's web build will need its own eventual origin added to the backend's `ALLOWED_ORIGINS` once deployed somewhere real.

### Student (`/student` — `routes/student_routes.py`, all require `get_current_student`, i.e. Bearer token + `role == "student"`)

| Method | Path | Notes |
|---|---|---|
| GET | `/student/stats` | Dashboard stats: `{resume_score, job_matches, applications, recent_activity[]}` |
| POST | `/student/upload-resume` | multipart, field `file` (PDF). Full Stage-1 analysis + job matches in one call. Response includes `basic_analysis`, `improved_resume_text`, `job_matches[]`, `extracted_text`, `extracted_fields[]` |
| POST | `/student/analyze-resume` | multipart: `file`, `company_name`, `job_title`, `job_description`. Stage-2 job-specific analysis: `job_analysis` (compatibility score, skills match, gap analysis), `tailored_resume_text`, `mock_interview_questions[]` |
| GET | `/student/resume-analysis` | latest stored analysis for the student |
| GET | `/student/job-recommendations` | up to 10 active jobs (not yet skill-ranked) |
| GET | `/student/jobs` | list active jobs, query: `skip`, `limit`, `location`, `company`, `skills` |
| GET | `/student/jobs/{job_id}` | job detail |
| POST | `/student/jobs/{job_id}/apply` | apply + auto-create chat room |
| POST | `/student/apply/{job_id}` | alias of the above |
| GET | `/student/applications` | `[{id, job: Job, status, applied_at}]` |
| GET | `/student/chat-rooms` | `{chat_rooms: [...]}` — see Chat section |
| POST | `/student/mock-interview/start` | form: `role`, `job_description?`. Response: `{session_id, first_question, status}` |
| POST | `/student/mock-interview/{session_id}/respond` | form: `answer`. Response: `{status, is_complete, next_question|feedback, is_followup, answer_analysis?}` |
| GET | `/student/mock-interview/{session_id}` | full session doc |
| GET | `/student/mock-interview/{session_id}/feedback` | feedback for a completed session |
| GET | `/student/download-improved-resume` | PDF download |
| GET | `/student/download-tailored-resume` | PDF download |

**Corrections vs. the original brief:** there is no `/student/job-matches` (use `/student/job-recommendations` or `/student/jobs`), no `/student/profile` GET/PUT, no `/student/mock-interview/answer` (it's `/student/mock-interview/{session_id}/respond`), no `/student/mock-interview/session/{session_id}` (it's `/student/mock-interview/{session_id}`), no `/student/advanced-analysis` (it's `/student/analyze-resume`), no `/student/conversations` or `/student/chat/{recruiter_id}` (chat rooms come from `/student/chat-rooms`; messaging is Socket.IO).

### Recruiter (`/recruiter` — `routes/recruiter_routes.py`, all require `get_current_recruiter`)

| Method | Path | Notes |
|---|---|---|
| GET | `/recruiter/dashboard` | `{message, role, email, stats: {active_jobs, total_applications, pending_interviews, unread_messages}, recent_activity[]}` |
| GET | `/recruiter/stats` | just the `stats` object above |
| POST | `/recruiter/post-job` | JSON `JobCreate` body (see Job model below) → `{message, job_id}` |
| GET | `/recruiter/my-jobs` | `{recruiter, total_jobs, jobs[]}` (own jobs only) |
| GET | `/recruiter/chat-rooms` | `{chat_rooms: [...]}` |
| GET | `/recruiter/chat-history/{room_id}` | REST message history for a room |
| GET | `/recruiter/analyze-application/{application_id}` | run/fetch AI analysis of a specific application's resume against its job; cached 24h |

Job **update/delete/list-applicants** are not under `/recruiter` — they live on the generic `/jobs` router (below), gated by `current_user.role == "recruiter"` and ownership checks inline:

| Method | Path | Notes |
|---|---|---|
| PUT | `/jobs/{job_id}` | full `Job` body; only the owning recruiter |
| DELETE | `/jobs/{job_id}` | soft delete (`status: "inactive"`) |
| GET | `/jobs/{job_id}/applications` | applicants for that job; only the owning recruiter |

**Corrections vs. the original brief:** there is no `/recruiter/job/{job_id}` (PUT/DELETE) or `/recruiter/job/{job_id}/applicants` — those are on `/jobs/{job_id}` and `/jobs/{job_id}/applications`. There is no `/recruiter/analyze-applicant/{application_id}` — it's `/recruiter/analyze-application/{application_id}` (singular "application").

### Jobs (`/jobs` — `routes/job_routes.py`)

| Method | Path | Auth | Notes |
|---|---|---|---|
| POST | `/jobs/create` | Bearer, recruiter | alternate job-creation path |
| GET | `/jobs` | **Bearer required (any role)** | list, query: `skip`, `limit`, `location`, `company`, `skills`, `status` (default `active`) |
| GET | `/jobs/{job_id}` | none — public | single job detail |
| PUT | `/jobs/{job_id}` | Bearer, owning recruiter | update |
| DELETE | `/jobs/{job_id}` | Bearer, owning recruiter | soft delete |
| GET | `/jobs/{job_id}/applications` | Bearer, owning recruiter | applicants list |
| GET | `/jobs/search/skills` | Bearer | query: `skills` (repeated), `match_all`, `skip`, `limit` |
| POST | `/jobs/{job_id}/apply` | Bearer, student | JSON `ApplicationCreate` body; creates chat room `job_{job_id}_{student}_{recruiter}` and a system message |

**Correction vs. the original brief:** `GET /jobs` is **not** public — it requires a valid Bearer token (any authenticated user). Only `GET /jobs/{job_id}` is unauthenticated. There is no `/jobs/filter`; filtering is done via query params on `GET /jobs`, and skill search is a separate `GET /jobs/search/skills` endpoint (not `/jobs/search`).

### Chat (`/chat` — `routes/chat_routes.py`)

Chat is **primarily Socket.IO-driven**, not REST. The REST surface is minimal:

| Method | Path | Auth | Notes |
|---|---|---|---|
| GET | `/chat/test` | none | health check |
| GET | `/chat/history/{room_id}` | none (!) | last N messages for a room, chronological |
| POST | `/chat/{chat_room_id}/upload-resume` | Bearer, student | multipart `resume` (PDF); triggers AI analysis, posts results into the chat room as system messages visible only to the recruiter |

Room lists come from `GET /student/chat-rooms` and `GET /recruiter/chat-rooms` (each returns `{chat_rooms: [{id, job_id, recruiter_id|student_id, job_title, company_name, created_at, last_message, unread_count, participants}]}`), **not** from `/chat/conversations`.

**Corrections vs. the original brief:** `/chat/conversations`, `/chat/messages/{user_id}`, `/chat/message`, `/chat/unread-count`, and `/chat/mark-read/{message_id}` **do not exist**. Sending a message, marking as read, and typing indicators are Socket.IO events, not REST calls.

### Socket.IO (real-time chat)

- Server: `python-socketio==5.16.0` / `python-engineio==4.13.0` (Socket.IO protocol v5 / Engine.IO v4). Dart client `socket_io_client: ^3.1.6` speaks this protocol.
- Mounted at the ASGI root with `socketio_path="socket.io"`, and duplicated under `/ws` (`/ws/socket.io`). Either works; prefer the root path (`kApiBaseUrl` with default `socket.io` path) since it's the primary one registered in `main.py`.
- **Auth on connect:** pass the JWT as a query param `?token=<access_token>` or an `Authorization: Bearer <token>` header on the connect handshake — the server checks both. Connection is refused (`ConnectionRefusedError`) if the token is missing or invalid.
- **Client → server events:** `join_room` (`{room_id?, job_id?, recruiter_id?|student_id?}` — omit `room_id` to create/find a room from `job_id` + the other party's id), `send_message` (`{room_id, content, receiver_id?}`), `start_typing` (`{room_id}`), `stop_typing` (`{room_id}`), `mark_as_read` (`{room_id}`), `leave_room` (`{room_id}`).
- **Server → client events:** `chat_history` (`{room_id, messages[]}`, sent right after `join_room`), `new_message` (`{id, content, room_id, sender_id, receiver_id, message_type, timestamp}`), `user_typing` / `user_stopped_typing` (`{userId, roomId}`), `room_left` (`{roomId}`), `error` (`{msg}`).

**Correction vs. the original brief:** the events are `join_room` / `send_message` / `start_typing` / `stop_typing` / `mark_as_read` / `leave_room`, not `join_chat` / `typing`. Server broadcasts `new_message`, `user_typing`, `user_stopped_typing` — not `user_joined` / `user_left`.

### Core data shapes

```jsonc
// User (auth/dependencies context — password never sent to clients in practice,
// but note the backend model technically includes it)
{ "username": "string", "email": "string", "role": "student" | "recruiter" }

// Job
{
  "id": "string",
  "title": "string",
  "description": "string",
  "company_name": "string",
  "skills_required": ["string"],
  "location": "string",
  "salary_range": "string | null",
  "job_type": "string | null",
  "experience_level": "string | null",
  "recruiter_id": "string",
  "recruiter_email": "string",
  "created_at": "ISO 8601 string",
  "status": "active" | "filled" | "closed" | "inactive"
}

// Application
{
  "id": "string",
  "job_id": "string",
  "student_id": "string",
  "recruiter_id": "string",
  "status": "pending" | "reviewed" | "accepted" | "rejected",
  "applied_at": "ISO 8601 string",
  "chat_enabled": true,
  "chat_room_id": "string | null",
  "resume_path": "string | null",
  "ai_analysis": "object | null"
}

// Message
{
  "id": "string",
  "room_id": "string",
  "sender_id": "string",
  "receiver_id": "string | null",
  "content": "string",
  "message_type": "text" | "file" | "system" | "resume_content" | "ai_analysis",
  "timestamp": "ISO 8601 string",
  "read": false
}
```

## Folder architecture

```
lib/
├── core/               # App-wide infrastructure, no feature knowledge
│   ├── api/            # Dio client + interceptors (JWT attach, 401 hook)
│   ├── router/         # go_router configuration (single source of routes)
│   ├── theme/          # ThemeData, AppColors, AppSpacing design tokens
│   └── storage/        # SecureStorage wrapper around flutter_secure_storage
├── features/            # One folder per feature, vertical-sliced
│   └── <feature>/
│       ├── data/        # Repositories: talk to Dio/Socket.IO, map JSON → models
│       ├── domain/       # Plain Dart models/entities, feature-specific logic
│       └── presentation/ # Riverpod providers + widgets/screens for this feature
└── shared/
    └── widgets/          # Reusable widgets with no single feature's business logic
```

Feature build order tracked in `PROGRESS.md`. `auth` is implemented (Stage 1); `resume`, `jobs`, `applications`, `chat`, `mock_interview`, `recruiter` are still just folders + `.gitkeep`, filled in during their own future session — do not jump ahead and add logic to a feature that isn't the current session's focus.

## State management convention

**Riverpod, plain providers — no code generation (`riverpod_generator` is intentionally not installed).** Given this is a beginner project, stick to a small, consistent set of provider types:

- **`Provider`** — for things that don't change after creation: the `Dio` instance (`apiClientProvider`), the `GoRouter` instance (`appRouterProvider`), repository instances.
- **`AsyncNotifierProvider` / `AsyncNotifier`** — the default for any feature state that involves an async operation with loading/data/error states (fetching jobs, submitting an application, running resume analysis). Prefer this over hand-rolled `StateNotifier<AsyncValue<T>>` — it's less boilerplate and the built-in convention going forward.
- **`NotifierProvider` / `Notifier`** — for synchronous, mutable UI state that isn't itself async (e.g. a form's current step, a toggled filter).
- Avoid `StateProvider` for anything beyond truly trivial one-off flags; prefer `Notifier` once there's more than one field or any derived logic.

Repository pattern: each feature's `data/` layer exposes a repository class (e.g. `JobsRepository`) that takes a `Dio` in its constructor and returns typed model objects, never raw `Map`/`Response`. Providers in `presentation/` depend on the repository provider, never on `apiClientProvider` directly — that keeps Dio usage in one layer.

**Session/auth-shaped state → `AsyncNotifier<T?>`, not a bespoke sealed class.** `features/auth/presentation/auth_state_provider.dart`'s `authStateProvider` is the reference example: state is `AsyncValue<User?>`, where `null` data means "no session" and a `User` means "signed in as them" — `AsyncValue`'s built-in loading/data/error already covers unknown/unauthenticated/authenticated/last-attempt-failed, so there's no need to invent a custom `sealed class AuthState`. The one non-obvious trick: when starting a mutating call (`login()`, `signup()`), set `state = const AsyncLoading<T>().copyWithPrevious(state)` rather than plain `AsyncLoading()` — this keeps `state.hasValue`/`state.valueOrNull` intact during the call, so UI (or a router redirect) watching this provider can tell "loading during a user-initiated action" apart from "loading because we've never resolved a value at all" (e.g. the very first app-start check). Reuse this pattern for any other feature whose state is fundamentally "do we have this thing yet, and what is it" (e.g. a future `currentApplicationProvider`).

**Riverpod ↔ go_router redirects.** go_router has no native awareness of Riverpod, so a `Provider<GoRouter>` whose `redirect` callback depends on another provider (e.g. `authStateProvider`) needs an explicit bridge to re-run `redirect` when that provider changes. The pattern, in `core/router/app_router.dart`: a small `ChangeNotifier` subclass whose constructor does `ref.listen(someProvider, (_, _) => notifyListeners())`, passed as go_router's `refreshListenable`. `redirect` itself just does `ref.read(someProvider)` (not `watch` — the `ChangeNotifier` is what triggers re-evaluation) and returns a path or `null`. Use this same shape for any future router gating that depends on provider state.

**Calling a Riverpod provider from outside the widget tree.** Some code has no `ref` — e.g. `core/api/api_client.dart`'s Dio interceptor is a plain top-level closure, not a widget or provider. The fix used here (and the convention going forward): `main.dart` creates one `final providerContainer = ProviderContainer();` and passes it to `UncontrolledProviderScope(container: providerContainer, child: ...)` instead of `ProviderScope(child: ...)`. Anything outside the widget tree that needs to read or call a provider imports `main.dart` and uses `providerContainer.read(...)`/`providerContainer.read(x.notifier).someMethod()` directly. Keep this to genuine "outside the tree" cases (interceptors, background callbacks) — inside widgets, always use the `ref` you already have via `ConsumerWidget`/`ConsumerStatefulWidget`, never `providerContainer`.

## Coding conventions

- **Naming:** `lowerCamelCase` for variables/functions, `UpperCamelCase` for classes/types, `snake_case.dart` for file names. File name matches its primary class in snake_case (e.g. `job_repository.dart` → `JobRepository`).
- **File organization:** one primary public class per file. Feature-private helpers can share a file; anything used across features belongs in `shared/` or `core/`, not duplicated.
- **API calls:** always go through a feature's repository class in `data/`, which takes `Dio` via constructor injection from a `Provider` (e.g. `final jobsRepositoryProvider = Provider((ref) => JobsRepository(ref.watch(apiClientProvider)));`). Repositories return domain models from `domain/`, never expose `Response`/`Map<String, dynamic>` to `presentation/`.
- **Error handling:** repositories let `DioException` propagate; `AsyncNotifier`s let it flow into `AsyncValue.error` naturally (don't catch-and-swallow). UI reads `AsyncValue` with `.when(data:, error:, loading:)` and shows a retry affordance on error. Only catch exceptions where you can do something meaningful with them (e.g. mapping a 401 to a "session expired" message beyond the automatic redirect).
- **Routing:** all routes are declared in `core/router/app_router.dart`; features don't create their own `GoRoute`s elsewhere. Navigate with `context.goNamed('route-name')`, not hardcoded path strings, so route paths can change without touching call sites.

## Design tokens

Defined in `lib/core/theme/app_theme.dart`, sourced from the web app's Tailwind config (`primary` = Tailwind `blue`, `secondary` = Tailwind `slate`):

- **Colors:** `AppColors.primary50`–`900` (blue, brand/action color), `AppColors.secondary50`–`900` (slate, neutrals/text/surfaces), plus `success`/`warning`/`error`.
- **Spacing:** `AppSpacing.xs` (4) / `sm` (8) / `md` (16) / `lg` (24) / `xl` (32) / `xxl` (48).
- **Type:** Google Fonts "Inter" (`GoogleFonts.interTextTheme`), applied via `AppTheme.light` / `AppTheme.dark` (Material 3, `ColorScheme.fromSeed` seeded on `primary600`).

## Backend reference — read-only

`../ResuMatch` is the source of truth for backend behavior. **Never edit files there.** If the contract above ever looks wrong, re-read the relevant file under `../ResuMatch/backend` rather than trusting this document blindly — it's a snapshot from 2026-08-15 and the backend can change independently of this app.
