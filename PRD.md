# RevisionDeck — Product Requirements & Working Status

> **This is the living source of truth for the project.** Update the "Current status" and
> "Changelog" sections at the end of every work session so the next session can resume
> from the last step.

_Last updated: 2026-12-05_

---

## 1. Current status (start here)

**Last completed step:** Compact Telegram-style UI redesign + Settings tab + add-card flow, committed locally
(`15f6a52` and follow-up). Verified in a web preview against the live API; Android debug APK builds.

**Next step:**
1. **Fix git push credentials (6.0).** The redesign commits are local only; push is rejected (403).
   Until pushed, the backend `GET /api/users/me` isn't deployed, so the **Settings tab shows "Route not found"**.
2. Push → CI deploys backend → re-test Settings on a phone (`flutter run`).
3. Replace the invalid Gemini API key (6.1).

| Area | State |
|---|---|
| Backend API (decks, cards, groups, match, users) | ✅ Working on production |
| `GET /api/users/me` (Settings profile) | ⏳ Written, **not deployed** (push blocked) |
| AI Doubt Solver (Groq `openai/gpt-oss-20b`) | ✅ Working (verified in new chat UI) |
| AI Flashcard Generator (Gemini) | ❌ Gemini API key invalid (UI shows the error inline) |
| Test login (no Firebase OTP) | ✅ Working, now persists across app restarts |
| Real Phone OTP login | ❌ Broken (`verify.php` bug + Firebase billing not enabled) |
| Group chat (Firestore) | ⚠️ Restyled; not yet tested on a device (Firestore rules unknown) |
| UI redesign v2 (compact Telegram style) | ✅ Done; analyze clean, tests pass, APK builds |
| CI/CD deploy | ✅ Works on push, but push currently blocked (6.0) |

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
| POST | `/users/update` | Update profile / vibe check (partial fields OK) |
| GET | `/users/me` | Current user's profile (Settings, chat sender name) |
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

## 5. Design system (compact Telegram style)
- **Tokens:** `flutter_app/lib/app_theme.dart`. Header `#517DA2`, accent `#3390EC`, grouped background `#F0F0F0`,
  text `#222222`, secondary `#8A8A8E`, divider `#E7E7E7`, outgoing bubble `#EFFDDE`. Font **Roboto** (`tgStyle()` helper).
  Telegram avatar gradients via `avatarColors(name)`, and per-exam colours via `examColors(exam)`.
- **Shared widgets:** `lib/widgets/tg_widgets.dart` (`TgListRow` 72dp chat-list row, `TgAvatar`, `TgBadge`,
  `TgSection`/`TgSettingsRow`/`TgFootnote`, `TgSearchAppBar`, `TgEmptyState`, `TgSkeletonList`, `showTgPicker`,
  `showTgActions`, `confirmTg`, `promptTgText`, `showTgSnack`, `TgInlineError`) and `lib/widgets/chat_widgets.dart`
  (`TgChatBackground`, `TgBubble` with inline time and tick, `TgDatePill`, `TgChatInput`, `TgTypingBubble`, `richMessage`).
  **Build new screens from these.** Don't hand-roll styles.
- **Navigation:** 5-tab bottom bar: Decks · Groups · Partners · AI Tutor · Settings. Blue app bars with search,
  folder-style tabs, round FABs (✎ new group, + new deck, ✓ save), pull-to-refresh, shimmer loading, empty/error states with retry.
- **Patterns:** forms use underline fields and pickers in bottom sheets. Destructive actions use a ⋮ menu or long-press, then a confirm dialog.
  AI Tutor "Ask" is a bot chat. API errors are shown using `apiErrorMessage(e)` (server's `error` text).
- **Visual QA without a phone:** temporarily `flutter create --platforms web .`, add a `tool/ui_preview_main.dart`
  that sets `ApiService.testMode = true` and runs `HomeScreen` without Firebase, `flutter build web -t tool/ui_preview_main.dart`,
  serve `build/web`, and view at 375×812. Delete `web/` and `tool/` afterwards. Restore `.metadata` and
  `analysis_options.yaml`, which `flutter create` modifies. Group chat (Firestore) can't run in this preview.

---

## 6. Backlog / known issues (priority order)

### 6.0 P0: Git push rejected (credentials)
`git push` fails with `403: Permission to arvindverma63/Revision-Deck.git denied to arvindverma-source`. The machine's saved
GitHub credential is for a different account. Fix it by signing in as `arvindverma63` in Git Credential Manager
(or remove the stored `git:https://github.com` entry in Windows Credential Manager), or by giving `arvindverma-source` write access.
Then push `main`. All 2026-12-05 work is in local commits waiting for this.

### 6.1 P0: Gemini API key invalid
Generate a key at https://aistudio.google.com/apikey, update the `GEMINI_API_KEY` secret, re-run the deploy and test `/ai/generate-flashcards`.

### 6.2 P0: Real OTP login broken
- `backend/api/auth/verify.php` calls undefined `getFirebaseAuth()` (leftover from the Firebase SDK).
  Replace it with `verifyFirebaseToken($idToken)` from `config/firebase.php` and read `sub` / `phone_number` from the returned array.
- Firebase Phone Auth needs the Blaze (billing) plan, or test phone numbers added in the Firebase console.

### 6.3 ~~P1: Test mode isn't persisted~~ (done 2026-12-05)
Now stored in `shared_preferences` (`ApiService.setTestMode`). The splash screen checks it.

### 6.4 P1: Group chat on device / Firestore rules
Chat now sends with `ApiService.currentUid` (test UID in test mode) and the profile name from `/users/me`.
It's still untested on a phone, and Firestore security rules may reject writes from a test-mode user (no Firebase auth session).
Verify on a device. If it's blocked, adjust the rules for dev, or sign test mode in with Firebase anonymous auth.

### 6.4b P2: Groups can only be created, not discovered
`/groups/join` exists but there's no endpoint or UI for browsing other groups. Add `GET /groups/discover?exam=` and a "Find groups" entry.

### 6.5 P1: Deploy exposes non-backend files
The whole repo is extracted into the webroot, so `schema.sql`, `setup.sh`, `flutter_app/` and `.github/` are publicly
reachable. Change the deploy to extract only `backend/`, or block those paths.

### 6.6 P2: Cleanup
- Remove `backend/seed_test_user.php` and `backend/composer.json` (unused).
- Remove the test-token bypass before launch (see 4.3).

---

## 7. Changelog

### 2026-12-05
- **UI redesign v2, compact Telegram style** (see section 5): new palette and Roboto, shared widget library, 5-tab bottom bar,
  search in every list, pull-to-refresh, shimmer skeletons, empty and error states with retry. Real API error messages are shown everywhere.
- Groups shown as a Telegram chat list. Group chat has a wallpaper, green and white bubbles with inline time and tick, sender names,
  avatars, date pills, and a check-in sheet with hours chips.
- Decks: exam-coloured square avatars, My decks / Community tabs, ⋮ menu → delete with confirm. New-deck form with ✓ FAB.
- Practice: progress in the app bar, calmer flip card, "Don't know / Know it" buttons, score ring on the result screen.
  **New:** add cards manually (Add card sheet, "Save & add another").
- AI Tutor: "Ask" is now a bot chat with suggested questions, a typing indicator, selectable answers and bold rendering.
  Flashcards tab is a clean form, shows errors inline, and has "Save as deck" with progress.
- Partners: contact-style rows, match % colour, Connect → "Sent" state, profile bottom sheet.
- **New Settings tab:** profile header; edit name, city, exam and target year; study preferences; streak; About; Log out.
- Onboarding: Telegram-style phone and code screens with a round → FAB, "Your info" step, study style as checkmark lists.
- Test login persists across restarts. Dio timeouts added. Profile cached via `ApiService.me()`.
- Backend: `GET /api/users/me`. The tutor prompt asks for plain chat-friendly text (no tables or LaTeX).
- AI replies are normalised in the app (`normalizeAiText` in `chat_widgets.dart`). Markdown tables become
  "**Row** / Header: value" lines, and `<br>`, HTML tags, headings, LaTeX and backticks are cleaned up. The server prompt also asks for
  plain text, but that only takes effect after the push (6.0).
- Tests: replaced the broken template test with unit tests for the avatar, date and markdown helpers.
- Verified: `flutter analyze` clean, `flutter test` passing, `flutter build apk --debug` OK, plus a web-preview walkthrough
  (decks, add card, practice, groups create, AI ask and flashcard error, onboarding).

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
