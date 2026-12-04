# RevisionDeck — Product Requirements & Working Status

> **This is the living source of truth for the project.** Update the "Current status" and
> "Changelog" sections at the end of every work session so the next session can resume
> from the last step.

_Last updated: 2026-12-04_

---

## 1. Current status (start here)

**Last completed step:** Backend APIs fixed and verified live; AI doubt solver working on Groq.

**Next step:** Replace the invalid Gemini API key (see 6.1), then re-run the deploy and
test the flashcard generator.

| Area | State |
|---|---|
| Backend API (decks, cards, groups, match, users) | ✅ Working on production |
| AI Doubt Solver (Groq `openai/gpt-oss-20b`) | ✅ Working |
| AI Flashcard Generator (Gemini) | ❌ Gemini API key invalid — needs new key |
| Test login (no Firebase OTP) | ✅ Working via test-token bypass |
| Real Phone OTP login | ❌ Broken (`verify.php` bug + Firebase billing not enabled) |
| Group chat (Firestore) | ⚠️ Untested; likely broken in test mode (no Firebase user) |
| UI redesign (Telegram-style) | ✅ Done, builds successfully |
| CI/CD deploy | ✅ Working on every push to `main` |

---

## 2. Product overview

**Problem.** Indian competitive-exam aspirants (JEE, GATE, UPSC, NEET, SSC, CA) study in
isolation, struggle to find serious study partners, and lack India-focused revision tools.

**Solution.** A mobile app that combines:
1. **Flashcard decks**: create, practise (flip cards, known/unknown), share publicly.
2. **AI tools**: generate flashcards from notes (Gemini) and ask doubts (Groq).
3. **Peer matching**: suggest study partners by exam, city, level and study habits.
4. **Study groups**: group chat, daily check-ins and group streaks.

**Target users.** Indian exam aspirants, Android-first.

### 2.1 Core features

| # | Feature | Description | Status |
|---|---|---|---|
| F1 | Phone OTP onboarding | Firebase Phone Auth → profile → "vibe check" (study style/time/level) | Partial (test login only) |
| F2 | Decks | Create, list (mine/public), delete deck | ✅ |
| F3 | Cards | Add/list cards, practice mode with progress and score | ✅ |
| F4 | AI flashcards | Paste notes → Gemini returns 15 Q/A cards | ❌ key |
| F5 | AI doubt solver | Ask a question → Groq answer tailored to exam | ✅ |
| F6 | Peer matching | Score-based suggestions + match requests | ✅ (API) |
| F7 | Study groups | Create/join/list groups, daily check-in | ✅ (API) |
| F8 | Group chat | Firestore real-time messages | ⚠️ |
| F9 | Streaks | User/group streaks | Partial |

### 2.2 Phase 2 (not started)
- Razorpay payments / premium tier
- Spaced repetition scheduling for cards
- Push notifications (FCM) for check-in reminders and chat
- Saving AI-generated cards directly into a deck

---

## 3. Architecture

```
Flutter app (Android)  ──HTTPS + Bearer token──▶  PHP REST API (Hostinger)  ──▶  MySQL
        │                                              │
        ├── Firebase Auth (Phone OTP)                   ├── Gemini API (flashcards)
        └── Firestore (group chat)                      └── Groq API (doubt solver)
```

### 3.1 Stack
- **App:** Flutter / Dart, Material 3, `provider`, `dio`, `google_fonts` (Inter), Firebase SDKs
- **Backend:** Plain PHP 8.3 (no Composer), single router `backend/index.php`
- **DB:** MySQL `u527601478_revision` on `srv2109.hstgr.io`
- **Auth:** Firebase ID token verified in pure PHP (`config/firebase.php`, `openssl_verify`)
- **Hosting:** Hostinger shared hosting (LiteSpeed), `https://revision.fakepicker.com/backend`
- **Firebase project:** `revision-8f4f9`
- **Android app ID:** `com.revisiondeck.app`

### 3.2 Repository layout
```
backend/
  index.php              # router: URI + method → api/<area>/<file>.php
  .htaccess              # rewrites all requests to index.php
  config/                # env.php (.env parser), database.php (PDO), firebase.php (JWT verify)
  middleware/auth.php    # authenticate(): Firebase token OR test token
  utils/response.php     # sendSuccess() / sendError()
  api/{auth,users,decks,cards,match,groups,ai}/*.php
flutter_app/lib/
  app_theme.dart         # design system (colours, theme, AvatarCircle)
  screens/               # splash, onboarding, vibe_check, home, decks, practice,
                         # groups, group_chat, matching, ai_generator, doubt_solver
  services/              # api_service, auth_service, chat_service
  models/, widgets/
schema.sql               # full MySQL schema (auto-imported on deploy if DB empty)
.github/workflows/deploy.yml
```

### 3.3 API endpoints
Base: `https://revision.fakepicker.com/backend/api`. All require `Authorization: Bearer <token>`
except `/auth/verify` and `/health`.

| Method | Path | Purpose |
|---|---|---|
| POST | `/auth/verify` | Verify Firebase token, create user if new |
| POST | `/users/update` | Update profile / vibe check |
| POST | `/decks/create` | Create deck |
| GET | `/decks/list?type=mine\|public&exam=` | List decks |
| POST | `/decks/delete` | Delete deck |
| POST | `/cards/create` | Add card |
| GET | `/cards/list?deck_id=` | List cards |
| GET | `/match/suggest` | Peer suggestions |
| POST | `/match/request` | Send match request |
| POST | `/groups/create` · `/groups/join` · `/groups/checkin` | Group actions |
| GET | `/groups/list` | My groups |
| POST | `/ai/generate-flashcards` | body `{text, exam}` → Gemini |
| POST | `/ai/solve-doubt` | body `{question, exam}` → Groq |
| GET | `/backend/health` | Health check (no `/api` prefix) |

Response shape: `{"success": true, "message": "...", "data": ...}` or `{"success": false, "error": "..."}`.

### 3.4 Database tables
`users`, `decks`, `cards`, `matches`, `study_groups`, `group_members`, `checkins`. See `schema.sql`.

---

## 4. Deployment & operations

### 4.1 CI/CD (`.github/workflows/deploy.yml`)
Runs on every push to `main`. It connects over SSH (`145.79.212.78:65002`, user `u527601478`) and:
1. Downloads the **public** GitHub repo tarball and extracts it into
   `~/domains/fakepicker.com/public_html/revision/`.
2. Writes `backend/.env` from GitHub secrets.
3. Imports `schema.sql` **only if the database has zero tables**.
4. Seeds the test user `test_user_rd_2026`.

**GitHub secrets required:** `SSH_PASSWORD`, `DB_PASS`, `GEMINI_API_KEY`, `GROQ_API_KEY`, `JWT_SECRET`.

Schema changes after the first import are **not** applied automatically. Add a migration step or run them manually.

### 4.2 Optional `.env` overrides
`GEMINI_MODEL` (default `gemini-2.5-flash`), `GROQ_MODEL` (default `openai/gpt-oss-20b`).

### 4.3 Test mode (dev only)
- The app's onboarding screen has a **"Test Login (Dev mode)"** button. It sets `ApiService.testMode = true`.
- In test mode the app sends `Bearer RD_TEST_BYPASS_2026`. The backend maps this to `test_user_rd_2026` without Firebase.
- ⚠️ **Security:** this bypass is live in production. Remove it (or gate it by env flag) before public launch.

### 4.4 Running the app
```powershell
cd flutter_app
flutter run -d ZN42226L5C      # physical device
flutter build apk --debug
```

### 4.5 Quick API test
```powershell
curl.exe -s -H "Authorization: Bearer RD_TEST_BYPASS_2026" "https://revision.fakepicker.com/backend/api/decks/list?type=mine"
```
Tip: on Windows PowerShell 5.1 use `curl.exe`. `Invoke-WebRequest` hides error-response bodies.

### 4.6 Hosting gotchas learned
- LiteSpeed drops the body of 5xx responses. AI endpoints return **422** with the upstream error message so it stays visible.
- In PHP, use `__DIR__`-based `require_once` paths. Relative `../../` paths break under the router.
- Save PHP files **without a UTF-8 BOM**. In PowerShell use `New-Object Text.UTF8Encoding($false)`.

---

## 5. Design system
Telegram-inspired. Tokens live in `flutter_app/lib/app_theme.dart`: primary `#2F80ED`, background `#F0F2F5`,
text `#101828`, sub `#6B7280`, success `#10B981`, danger `#EF4444`; font Inter; gradient avatars from a hash of the name;
chat bubbles with tails; bottom `NavigationBar` with 4 tabs (Decks, Groups/Match, Chat, AI).

---

## 6. Backlog / known issues (priority order)

### 6.1 P0: Gemini API key invalid
Generate a key at https://aistudio.google.com/apikey, update the `GEMINI_API_KEY` secret, re-run the deploy and test `/ai/generate-flashcards`.

### 6.2 P0: Real OTP login broken
- `backend/api/auth/verify.php` calls undefined `getFirebaseAuth()` (leftover from the Firebase SDK).
  Replace it with `verifyFirebaseToken($idToken)` from `config/firebase.php` and read `sub` / `phone_number` from the returned array.
- Firebase Phone Auth needs the Blaze (billing) plan, or test phone numbers added in the Firebase console.

### 6.3 P1: Test mode isn't persisted
`ApiService.testMode` is a static flag. The splash screen checks `FirebaseAuth.currentUser`, so an app restart sends the
user back to onboarding. Persist the flag in `shared_preferences` and check it on the splash screen.

### 6.4 P1: Group chat in test mode
`group_chat_screen.dart` and `chat_service.dart` use `FirebaseAuth.currentUser?.uid`, which is null in test mode.
Firestore rules will likely reject unauthenticated writes. Use the test UID as a fallback and verify the rules.

### 6.5 P1: Deploy exposes non-backend files
The whole repo is extracted into the webroot, so `schema.sql`, `setup.sh`, `flutter_app/` and `.github/` are publicly
reachable. Change the deploy to extract only `backend/`, or block those paths.

### 6.6 P2: Cleanup
- Remove `backend/seed_test_user.php` and `backend/composer.json` (unused).
- Remove the test-token bypass before launch (see 4.3).
- Save AI-generated flashcards into a deck (UI currently only displays them).

---

## 7. Changelog

### 2026-12-04
- Initial scaffold: PHP API, Flutter screens, schema.
- Removed Composer dependencies: pure-PHP `.env` parser and Firebase JWT verification.
- Android build fixed (compileSdk 36, app ID `com.revisiondeck.app`).
- Added test-mode login bypass (`RD_TEST_BYPASS_2026`).
- Full UI redesign (Telegram-style design system, all screens).
- **Fixed all API 500s:** the DB had no tables (schema never imported). Fixed relative `require_once` paths,
  stripped the BOM, and changed the deploy to ship the full backend and auto-import the schema.
- AI: Groq model switched to `openai/gpt-oss-20b` (works). Gemini model updated to `gemini-2.5-flash`, but the key is invalid.
  Upstream AI errors are now returned to the client.
