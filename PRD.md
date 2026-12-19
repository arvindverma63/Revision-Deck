# RevisionDeck — Product Requirements & Working Status

> **This is the living source of truth for the project.** Update the "Current status" and
> "Changelog" sections at the end of every work session so the next session can resume
> from the last step.

_Last updated: 2026-12-16_

---

## 1. Current status (start here)

**Last completed step (2026-12-15):** Prepared the app for Google Play testing: reviewer demo sign-in
(`POST /auth/demo-login`), Play in-app updates, release upload-keystore signing (gitignored `key.properties`), an explicit
Web client ID for Google sign-in in release builds, Digital Asset Links, a back-navigation crash fix, and app version
`1.0.0+2`. The deploy now also copies the site and backend to the `revisiondeck.in` webroot. The website pages were updated to
cover Pro, Exam Prep and Threads.

**Next steps:**
1. **Turn on push notifications (6.7):** add the `FIREBASE_SERVICE_ACCOUNT_B64` GitHub secret and re-deploy. Until then nothing
   is pushed when the app is closed, and chats poll every 5s (which also risks the DB connection cap).
2. **Stop the website outages after deploys (6.8):** disable Hostinger's own Git deployment in hPanel.
3. **Play Store release:** add the upload key's and the Play App Signing key's SHA-1/SHA-256 to Firebase (if not done), then
   test Google sign-in from a Play-installed build. Add a self-serve `DELETE /users/me` for Play's data-deletion requirement.
4. **Website settings:** fill in `DOWNLOAD_URL` and `SUPPORT_EMAIL` in `website/_inc/config.php` (both still empty).
5. **Before public launch:** remove or env-gate the `RD_TEST_BYPASS_2026` test token and the `X-Test-Pro` header (4.3).
6. Replace the invalid Gemini key (6.1); it only matters as the fallback after Groq.
7. Optional: add the Hostinger cron job for scheduled decks (4.7), and deploy only `backend/` + `website/` (6.5).

| Area | State |
|---|---|
| Backend API (decks, cards, groups, match, users, profile, practice, chats, schedules, notifications) | ✅ Live on production |
| AI Tutor (Groq `openai/gpt-oss-20b`), photo doubts (Groq vision), voice doubts (Whisper), on-device OCR scan | ✅ Live |
| AI flashcards / deck builder / scheduled decks | ✅ Live (Groq first). Gemini fallback key is invalid (6.1) |
| Pro plan (₹50/30 days, ₹399/year, Razorpay) + Exam Prep (mock tests, daily quiz, weak topics, study plan, notes → cards) | ✅ Live (2026-12-12) |
| Threads (public feed, comments, replies, likes, hashtags, search/filters, boosts) | ✅ Live |
| Group chat, polls, DMs, stories (MySQL) | ✅ Live. ⚠️ No FCM push yet: polling fallback only (6.7) |
| Google sign-in | ✅ Works on the emulator release build. ⏳ Confirm with a Play-installed build (release/Play signing SHA-1s in Firebase) |
| Play reviewer demo sign-in | ✅ Added 2026-12-15 (`reviewer_play_2026`, Pro, hidden from search) |
| Play in-app updates | ✅ Added 2026-12-15 (works only for installs from Play) |
| Phone OTP login | 🙈 Hidden (`kPhoneLoginEnabled = false`); needs Firebase billing |
| Test-token login (`RD_TEST_BYPASS_2026`) | ⚠️ Still live in production; remove before public launch (4.3) |
| Admin console (`/backend/admin/`) | ✅ Live (incl. Inbox, Threads moderation, AI usage, System health); see 4.8 |
| Marketing website (`revision.fakepicker.com`, `revisiondeck.in`) | ✅ Live, multi-page (4.9). ⚠️ Occasional 403/404 after deploys (6.8). Download link and support email not set |
| UI | ✅ Modern app-wide redesign (2026-12-12), light and dark |
| CI/CD deploy | ✅ Runs on every push to `main` (and manually via `workflow_dispatch`) |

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
| F1 | Onboarding | Google sign-in (Firebase) → profile → "vibe check" (study style/time/level). Phone OTP hidden | Partial (needs Firebase Google setup) |
| F2 | Decks | Create, list (mine/public), delete deck | ✅ |
| F3 | Cards | Add/list cards, practice mode with progress and score | ✅ |
| F4 | AI flashcards | Paste notes → Gemini returns 15 Q/A cards | ❌ key |
| F5 | AI doubt solver | Ask a question → Groq answer tailored to exam | ✅ |
| F6 | Peer matching | Score-based suggestions + match requests | ✅ (API) |
| F7 | Study groups | Create/join/list groups, daily check-in | ✅ (API) |
| F8 | Group chat | Firestore real-time messages | ⚠️ |
| F9 | Streaks | User/group streaks | Partial |
| F10 | Threads | Public feed: posts by topic and exam, photos, likes, comments, report and moderation | ✅ (2026-12-10) |
| F11 | Pro plan | ₹50/30 days or ₹399/year (Razorpay, no auto-renew). Mock tests + report, weak topics, weekly AI study plan, notes/PDF → cards, voice + photo doubts, daily current-affairs quiz, Pro badge, priority matching, 50-member groups, leaderboards + quiz battles, post boosts, deck PDF export | ✅ (2026-12-12) |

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
website/                 # static marketing site, copied to the webroot on deploy (see 4.9)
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
| GET | `/profile/aspirant` | Aspirant profile (`data: null` if not set up) |
| POST | `/profile/aspirant` | Upsert: `branch, attempt, daily_hours, prep_stage, strong_subjects[], weak_subjects[], goal, language` |
| POST | `/decks/create` | Create deck |
| GET | `/decks/list?type=mine\|public&exam=` | List decks |
| POST | `/decks/delete` | Delete deck |
| POST | `/cards/create` | Add card |
| GET | `/cards/list?deck_id=` | List cards |
| GET | `/match/suggest` | Peer suggestions |
| POST | `/match/request` | Send match request |
| POST | `/groups/create` · `/groups/join` · `/groups/checkin` | Group actions |
| GET | `/groups/list` | My groups |
| POST | `/practice/log` | `{deck_id, known, total, duration_sec, review_round}` after each practice round |
| GET | `/practice/history?deck_id=` | Sessions (latest 200, with deck) + summary `{sessions, cards, known, seconds}` |
| GET | `/chats/list` | Saved AI chats (topic, exam, updated_at, message_count, preview) |
| GET | `/chats/messages?chat_id=` | Chat + messages (`content`, optional `display`) |
| POST | `/chats/rename` · `/chats/delete` | `{chat_id, topic}` / `{chat_id}` |
| POST | `/ai/generate-deck` | body `{topic, exam, notes, quantity 5–30, level easy\|medium\|hard\|mixed}` → creates and saves a deck, returns `{deck_id, title, card_count}` |
| GET | `/schedules/list` | User's deck schedules (`next_run_at` in UTC ISO) |
| POST | `/schedules/create` | `{topic, exam, notes, quantity, level, frequency daily\|weekly, local_time HH:MM, weekday 1–7, first_run_at ISO}` (max 10) |
| POST | `/schedules/update` · `/schedules/delete` | `{id, active}` / `{id}` |
| POST | `/schedules/run-due` | Generates up to 2 due decks for the user (called on app open/resume) |
| GET | `/notifications/list` | Latest 50 notifications (with linked deck) + `unread` |
| GET | `/notifications/unread-count` | Badge count |
| POST | `/notifications/read` | `{id}` or `{all: true}` |
| POST | `/ai/generate-flashcards` | body `{text \| topic, exam, count}` → Gemini, falling back to Groq (JSON mode); personalised by profile |
| POST | `/ai/solve-doubt` | body `{question, exam, history[]}` → Groq; system prompt includes aspirant profile and language |
| GET | `/backend/health` | Health check (no `/api` prefix) |
| POST | `/admin/login` | `{password}` → 12h admin token (HMAC). All other `/admin/*` need `Bearer <admin token>` |
| GET | `/admin/stats` | KPIs, 30-day series (sign-ups, active, practice, AI, messages), breakdowns, recent sign-ups |
| GET | `/admin/users?q=&filter=all\|new\|active\|inactive\|pro\|free&sort=new\|active\|decks\|name&page=` | User list (50/page) |
| GET | `/admin/user?id=` | One user: profile, aspirant, counts, decks, practice, AI usage, groups, payments |
| POST | `/admin/user-update` | `{id, action: grant_pro, days}`, `{id, action: revoke_pro}`, `{id, action: block, reason}` or `{id, action: unblock}` |
| POST | `/admin/content-delete` | `{kind: group_message\|direct_message\|story, id}`: removes it for everyone, with its attachment |
| GET | `/admin/list?type=payments\|decks\|groups\|practice\|ai_chats\|ai_users\|schedules\|contact\|group_messages\|direct_messages\|stories&q=&page=&per_page=&user_id=&<filter>=` | Generic paginated lists (`ai_users` takes `days=1\|7\|30\|90`; `contact` takes `status`, `topic`) |
| POST | `/admin/contact-update` | `{id, status: new\|read\|resolved}` |
| POST | `/public/contact` | **No auth.** Website contact form `{name, email, topic, message, website(honeypot)}`; 5/hour per IP |
| GET | `/posts/feed?exam=&category=&mine=1&user_id=&before_id=` | Threads feed, 20 per page → `{posts, has_more, before_id}`; hides posts you reported |
| GET | `/posts/get?id=` | `{post, comments}` (404 if hidden/deleted) |
| POST | `/posts/create` | `{body ≤3000, category general\|exam\|result\|doubt\|resource\|motivation, exam, image_url}` → `{post}`; 10/hour |
| POST | `/posts/like` · `/posts/comment` | `{post_id, liked}` → `{liked, like_count}` / `{post_id, body ≤1000}` → `{comment, comment_count}` (pushes the author) |
| POST | `/posts/delete` · `/posts/report` | `{post_id}` or `{comment_id}` (own, or post author for comments) / `{post_id, comment_id?, reason}`; 5 reports auto-hide |
| POST | `/posts/comment-like` | `{comment_id, liked}` → `{liked, like_count}`. `/posts/comment` also takes `parent_id` (reply) and `image_url` |
| GET | `/posts/tags?exam=` | Trending hashtags (30 days, top 15) → `{tags: [{tag, count}]}`. `/posts/feed?tag=` filters by hashtag |
| POST | `/posts/upload-image` | multipart `image` → `{url, thumb_url}` (ImgBB) |
| POST | `/admin/post-update` | `{id, status: visible\|hidden\|deleted}`; `/admin/list?type=posts` lists them with report counts |
| GET | `/admin/system` | Config status (booleans only), warnings, PHP/MySQL versions, table sizes, migrations, uploads |
| POST | `/chat/react` | `{kind: group\|dm, message_id, emoji}` → `{my_emoji, reactions}`. One reaction per person; same emoji again or `""` removes it. Pushes `chat_reaction` |
| GET | `/groups/message-info?message_id=` | Own group message only → `{read, delivered, pending}` member lists |
| POST | `/chat/upload` | Multipart `file`, `kind` (video\|file), `name`, optional `duration_ms`, `width`, `height`, `thumb` (base64 JPEG ≤ 24 KB) → `{media}`. Max 50 MB; executables/HTML/SVG refused. Kept 48 h, then deleted. Send it with `media_id` in `groups/send` or `dm/send` |

Response shape: `{"success": true, "message": "...", "data": ...}` or `{"success": false, "error": "..."}`.

### 3.4 Database tables
`users`, `decks`, `cards`, `matches`, `study_groups`, `group_members`, `checkins` (see `schema.sql`), plus
`aspirant_profiles` (from `backend/migrations/002_aspirant_profiles.sql`), and `deck_schedules` plus `notifications`
(from `003_deck_schedules_notifications.sql`; their DATETIMEs are UTC).

**Schema changes:** add a new idempotent file to `backend/migrations/` (for example `CREATE TABLE IF NOT EXISTS`). The deploy
runs every `*.sql` there on each push. Don't edit `schema.sql` for existing deployments.

### 3.5 AI personalisation
`backend/utils/ai.php`: `loadAspirant()` merges the `users` row with the aspirant profile. `aspirantContext()` turns it into a
"Student profile" block for prompts, and `languageInstruction()` handles English, Hinglish or Hindi. `groqChat()` and `geminiText()`
are the shared clients, and `parseFlashcards()` handles robust JSON extraction. The app also cleans AI text
(`normalizeAiText`: tables, HTML, markdown, LaTeX → readable text).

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
- Sending `X-Test-Pro: 1` alongside the test token makes **only** `test_user_rd_2026` act as Pro (`getUserPlanInfo` in `utils/ai_quota.php`), so Pro paths can be tested without paying. Real accounts ignore the header.

### 4.7 Scheduled decks: how they run
- **App side:** `NotificationService` (`flutter_local_notifications`) schedules a repeating local reminder per active schedule
  at the user's local time (inexact mode, so no exact-alarm permission is needed). Reminders are re-synced from the server on every app open.
  On open and resume, the app calls `POST /schedules/run-due`, which generates any due decks and adds notifications.
- **Server side (optional, recommended):** add a Hostinger cron job (hPanel → Advanced → Cron Jobs, every 15 min):
  `/usr/bin/php /home/u527601478/domains/fakepicker.com/public_html/revision/backend/cron/run_schedules.php`.
  The script is CLI-only (404 over HTTP, and `backend/cron/.htaccess` denies access).
- Runs are claimed atomically by advancing `next_run_at` first, so the app and cron can't double-generate.
- **Android:** compileSdk **37** (the plugin requires it), core library desugaring, `POST_NOTIFICATIONS` and `RECEIVE_BOOT_COMPLETED`,
  and the scheduled-notification receivers in `AndroidManifest.xml`.

### 4.8 Admin panel
- URL: `https://revision.fakepicker.com/backend/admin/`. Multi-page console with a sidebar, vanilla JS ES modules, no build step, no CDN.
- Pages (sidebar sections): **Dashboard** · **Users** → user page `#/users/<id>` (profile, counts, tabs for decks / practice / AI /
  groups / payments, Grant/Extend/Revoke Pro) · **Payments** · **Decks** · **Study groups** · **Practice** · **Scheduled decks** ·
  **AI usage** (today KPIs, 30-day chart, top users by period, tutor chats) · **System health** (config set/missing, warnings,
  PHP/MySQL, table sizes, migrations, uploads, Razorpay test/live).
- Layout: `admin/index.html` (shell), `assets/admin.css` (tokens, light/dark theme), `js/app.js` (auth, sidebar, hash router, shortcuts
  `/` search and `r` refresh), `js/api.js`, `js/ui.js` (formatters, icons, KPI/table/chart/pager/modal/toast), `js/list-page.js`
  (`mountList`: search, filters, paging, URL state), `js/nav.js` (menu), `js/pages/*.js`.
- **Adding a page:** create `js/pages/<id>.js` exporting `title` and `async render(el, ctx)`, add `{ id, label, icon }` to `js/nav.js`.
  For a list, call `mountList(el, ctx, { type, columns, filters })` and add the type to `ADMIN_LISTS` in `api/admin/list.php`
  (whitelisted select/from/search/filters).
- Auth: `backend/middleware/admin.php`. Password from `ADMIN_PASSWORD` in `.env` (GitHub secret, min 8 chars, use letters and
  digits only because the deploy writes `.env` with `printf`). The panel is disabled (503) until it's set. Tokens are signed with
  the password + `JWT_SECRET`, so changing the password logs everyone out. Failed logins wait 1s.
- Local testing: `C:\xampp\php\php.exe -S 127.0.0.1:8099` with a small router that serves files and sends `/backend/*` to
  `backend/index.php` (uses the gitignored `backend/.env`, i.e. the production DB; set `ADMIN_PASSWORD` in the process env with
  `-d variables_order=EGPCS`).
- **Inbox** page lists website contact messages (default filter "New"; status dropdown; "Reply by email" marks it read). The sidebar
  badge shows the count of new messages.

### 4.9 Marketing website
- Multi-page PHP site in `website/` (no build, no CDN, no DB). Clean URLs: `/` (home), `/features`, `/ai-tools`, `/exams`,
  `/pricing` (plans + comparison table), `/faq` (grouped), `/download`, `/contact` (form → `POST /backend/api/public/contact`,
  stored in `contact_messages`, read in admin Inbox; `?topic=account` preselects a topic), `/privacy`, `/terms`, `/refund`, 404.
- Shared layout: `_inc/layout.php` (`page_start([title, desc, path])`, `page_hero()`, `cta_band()`, `page_end()`, `ic()` icons,
  `ticks()`, nav in `NAV`). **Adding a page:** create `website/<slug>.php` using those, add it to `NAV`/footer and `sitemap.xml`.
  Don't put a PHP close tag inside a `//` comment (it ends the comment).
- Deploy copies `website/.` into the webroot (and deletes the old single-page `*.html`). `website/.htaccess` (the root one)
  rewrites `/<slug>` → `<slug>.php`, 301s old `*.html` URLs, sets the 404 page and caching, and **blocks** `_inc/`, `flutter_app/`,
  `website/`, `.github/` and `*.md|sql|sh|yml|json|lock`. CSS/JS are cache-busted with `?v=<mtime>`.
- **Settings to fill in** in `website/_inc/config.php`: `DOWNLOAD_URL` (Play Store or APK link; empty shows "Coming soon" on
  /download) and `SUPPORT_EMAIL` (empty hides the email lines; the contact form works without it).
- Legal pages were written from what the app actually does (Firebase, Groq/Gemini, Razorpay, ImgBB, Hostinger; Pro = one-time
  30 days, no auto-renew). Have them reviewed before launch; the refund rules (duplicate charge, upgrade not applied, within
  7 days with <10 extra AI requests) are a proposal.
- Local preview: `php -S 127.0.0.1:8098 -t website <router>` where the router mimics the `.htaccess` (clean URLs → `*.php`,
  404 page) and sends `/backend/*` to `backend/index.php`.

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
  `showTgActions` (`TgAction` takes an optional `subtitle`), `confirmTg`, `promptTgText`, `showTgSnack`, `TgInlineError`,
  `TgBrandLogo`, `openWebsitePage`) and `lib/widgets/chat_widgets.dart`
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

### 6.0 ~~P0: Git push rejected (credentials)~~ (resolved 2026-12-05)
If it happens again:
`git push` fails with `403: Permission to arvindverma63/Revision-Deck.git denied to arvindverma-source`. The machine's saved
GitHub credential is for a different account. Fix it by signing in as `arvindverma63` in Git Credential Manager
(or remove the stored `git:https://github.com` entry in Windows Credential Manager), or by giving `arvindverma-source` write access.
Then push `main`. All 2026-12-05 work is in local commits waiting for this.

### 6.1 P0: Gemini API key invalid
Generate a key at https://aistudio.google.com/apikey, update the `GEMINI_API_KEY` secret, re-run the deploy and test `/ai/generate-flashcards`.

### 6.2 P0: Google sign-in needs Firebase console setup
Code is done: `AuthService.signInWithGoogle()` (google_sign_in 7.x), "Continue with Google" on the sign-in page,
`verify.php` fixed (uses `verifyFirebaseToken`, stores email/name; returning users with a name skip onboarding),
migration 006 (`users.email`, `phone` nullable), `/users/me` returns email, Settings shows it and signs out of Google.
To make it work on a phone:
1. Firebase console → Authentication → Sign-in method → enable **Google**.
2. Project settings → Android app `com.revisiondeck.app` → add the debug fingerprints
   SHA-1 `AD:7E:B9:9E:1C:6E:68:B2:75:58:09:A5:BC:CF:9B:AD:D9:2E:17:53` and
   SHA-256 `80:86:E7:C5:20:8A:78:A3:C2:FA:E7:0C:E5:39:BA:26:96:68:21:2F:24:9A:2F:C8:CD:6C:F3:2A:CF:AB:B0:1D`
   (from `gradlew :app:signingReport`; add the release key's too before publishing).
3. Download the new `google-services.json` (its `oauth_client` must no longer be empty) into `flutter_app/android/app/`, rebuild.
Phone OTP is hidden; to bring it back set `kPhoneLoginEnabled = true` (needs the Blaze plan or Firebase test numbers).

### 6.3 ~~P1: Test mode isn't persisted~~ (done 2026-12-05)
Now stored in `shared_preferences` (`ApiService.setTestMode`). The splash screen checks it.

### 6.4 ~~P1: Group chat on device / Firestore rules~~ (migrated to MySQL + FCM 2026-12-07)
Group chat no longer uses Firestore (`firestore.googleapis.com` returned `403 Permission denied on the service`).
Messages are stored in Hostinger MySQL (`group_messages`) via `GET /api/groups/messages` and `POST /api/groups/send`, with Firebase Cloud Messaging (`group_<id>` topics) for realtime delivery and automatic 4s fallback polling when `FIREBASE_SERVICE_ACCOUNT_B64` is not yet configured.

### 6.4b P2: Groups can only be created, not discovered
`/groups/join` exists but there's no endpoint or UI for browsing other groups. Add `GET /groups/discover?exam=` and a "Find groups" entry.

### 6.5 P2: Deploy exposes non-backend files (mitigated 2026-12-09)
The whole repo is still extracted into the webroot, but the root `.htaccess` (from `website/`) now returns 404/403 for
`flutter_app/`, `website/`, `.github/` and `*.md|sql|sh|yml|json|lock`. Cleaner long-term fix: extract only `backend/` + `website/`.

### 6.7 P0: Push notifications are off in production (FCM service account missing)
`FIREBASE_SERVICE_ACCOUNT_B64` isn't set in GitHub secrets, so no push is ever sent: no notifications when the app
is closed, and realtime chat falls back to 4s polling. To fix:
1. Firebase console (project `revision-8f4f9`) → Project settings → Service accounts → **Generate new private key** (downloads a JSON).
2. `[Convert]::ToBase64String([IO.File]::ReadAllBytes("path\to\key.json")) | gh secret set FIREBASE_SERVICE_ACCOUNT_B64`
3. Re-deploy (push to main or `gh workflow run deploy.yml`). Check: `GET /api/groups/messages?group_id=…` returns `"fcm_enabled": true`.
Keep the JSON key out of the repo and delete the downloaded file afterwards.

### 6.8 P1: Website briefly 403/404 after deploys (2026-12-09)
After the 15:41 UTC deploy, `/` returned 403 and every root page/file 404 (Hostinger default pages), while `/backend/api` kept working.
The next deploy restored it; its webroot listing (now printed by deploy.yml) showed all files present.
Likely cause: the webroot contains a `.git` folder that the GitHub tarball doesn't create. That suggests **Hostinger's own Git
deployment (hPanel → Advanced → Git) is also enabled**: it re-syncs the folder on push, which can drop the root copies of `website/`
if it finishes after our workflow. Fix: disable or remove the hPanel Git deployment and keep the GitHub Actions deploy only.
Asset URLs are versioned (`asset()` adds `?v=filemtime`), so CDN-cached 404s of bare asset URLs don't affect visitors.

### 6.6 P2: Cleanup
- Remove `backend/seed_test_user.php` and `backend/composer.json` (unused).
- Remove the test-token bypass before launch (see 4.3).

---

## 7. Changelog

### 2026-12-19 (6)
- **Daily AI budget guard (no-loss starting phase).** `utils/ai_budget.php`: `AI_PRICES` (moved from the admin endpoint), `aiCostSql()`, `aiSpendInr()` (today's estimated cost from `ai_calls`, Gemini counted as free), `aiDailyBudgetInr()` (`app_settings.ai_daily_budget_inr`, migration 037, else env `AI_DAILY_BUDGET_INR`, default ₹30; 0 = off), `aiBudgetStatus()`. `assertAiQuota()` now pauses **Free** users with a 429 ("Free AI is resting for today… midnight UTC / 5:30 AM IST, or go Pro") once today's spend reaches the budget; Pro is never paused. It also sets `$GLOBALS['AI_USER_PRO']`, and `groqDeep()` sends Free users to the small model (gpt-oss-20b); shared syllabus notes still use the large one. Not gated (shared, built once per exam/day): syllabus build, daily quiz. Admin → AI usage: "Daily AI budget" card (spent-today bar, paused alert, edit budget, Pro income vs AI cost over 30 days, average daily cost, suggested budget = half of daily Pro income). `POST /api/admin/ai-usage {action:"budget", daily_inr}`. Note: Pro price in code is `PRO_PRICE_LABEL` = ₹50/month or ₹399/year (Razorpay).

### 2026-12-19 (5)
- **App version 1.1.1+7** for the Play Store update with the syllabus AI box, topic tests, smoother syllabus screens and the exam-aware daily quiz / study plan. The signed bundle is built by the owner (the keystore and `android/key.properties` are not in the repo; without them Gradle falls back to the debug key, which Play rejects).

### 2026-12-19 (4)
- **Daily quiz follows the student's exam.** `utils/exam_profile.php`: `studentExam()` (exam + branch), `examHasCurrentAffairs()`, `examCurrentAffairsStyle()` (upsc | ssc), `examNegative()`, `examSubjects()` (shared AI syllabus from `exam_syllabi`, else blueprint sections), `examSyllabusLine()` for prompts. `GET /api/quiz/daily` now ignores the app's exam: exams with a current-affairs section (UPSC, PSC, SSC, banking, railway, police, defence, CUET/CLAT…) get the news quiz in their style; all others (GATE, JEE, NEET, CA, CAT…) get 10 exam-level MCQs from their own syllabus, rotating 5 topics a day, cached per exam per day (`daily_quizzes.exam_key` = `x<md5>-v1`, source `syllabus`). Response adds `kind`, `exam_name`, `negative`, `topics`. Older app builds still work (the `exam` param is only used for current-affairs exams). App: UPSC/SSC switch removed, title/subtitle/PDF follow the exam; tool card and home prompt say "for your exam".
- **Study plan follows the exam.** Plan and "adjust" prompts include the exam's syllabus sections ("use only these subjects"); setup topic suggestions add the exam's syllabus topics (round-robin across sections, skipping topics marked done), up to 20. Current-affairs daily quiz is offered and applied only for exams that test it.

### 2026-12-19 (3)
- **Admin AI usage: provider limits and tokens.** Every AI provider call (Groq chat, parallel MCQ batches, Whisper, Gemini, Gemini + Google Search) is logged to `ai_calls` (migration 036: model, feature = API route, ok, input/output tokens, ms, error); Groq's `x-ratelimit-*` headers are saved per model to `ai_provider_limits`. `GET /api/admin/ai-usage?days=1|7|30` (`POST` = "Check limits now", one 8-token request per Groq model). Admin AI page now opens with live Groq bars (requests/day, tokens/minute, colour by fullness), calls/tokens/failed KPIs, estimated cost at paid Groq prices (`AI_PRICES`, ₹ at ~88/$), tokens by model, by feature, per day, Gemini calls and recent failures. Logging never throws.

### 2026-12-19 (2)
- **Syllabus: ask, add, change or test anything.** The topic notes screen now has an "Ask, add or change anything…" box plus suggestion chips (Take a test, Add examples, Easier language, Hard questions, Add exam Qs, Shorter, Memory tricks, Explain simply, Hindi, Hinglish). `POST /api/syllabus/ask {topic_key, message, intent: auto|answer|add|rewrite, history}`: `auto` detects test / rewrite / add / answer from the text (English + Hindi words). Answers open in a sheet with **Add to my notes**, Copy and follow-up (keeps the last 6 turns as context); additions append new `##` sections; rewrites replace the notes. Every change shows **Undo** (`/syllabus/save` restores the previous version, or `/reset` for the shared notes). `/syllabus/append` adds text under a heading.
- **Topic tests.** `POST /api/syllabus/test {topic_key, count 5-25, difficulty easy|medium|hard|mixed, focus}` → MCQs via `generateMcqs` (uses the student's notes and the topic's syllabus points; `quiz` quota). App: `screens/prep/topic_test_screen.dart` (setup sheet, one question per page with instant right/wrong + explanation, animated score ring, mistake review, New test, **Add my mistakes to notes**).
- **Smoother screens.** Fade-and-rise page transitions, staggered card entrances, animated expand/collapse and progress, pulsing skeletons instead of spinners, animated tick/done states, working bar while the AI runs.

### 2026-12-19
- **Syllabus with AI notes (any exam).** New students land on **My syllabus** after onboarding; also first tile in the Exam Prep strip. `GET /api/syllabus/get` builds the exam's full syllabus once per exam (shared, `exam_syllabi`, migration 035). Popular exams use checked patterns/sections from `utils/exam_blueprints.php` (UP Police Constable, SSC CGL/CHSL/GD, Bank PO, RRB NTPC, JEE Main, NEET UG, UPSC CSE, GATE CS, CA Foundation) and the AI only fills topics (`verified: true`); others use search-grounded Gemini, falling back to Groq, shown as "AI-generated, check the official notification". Every topic opens AI notes (`/api/syllabus/notes`, shared per exam+topic+language in `syllabus_notes`; Gemini grounded first, else Groq draft + fact-check pass; strict no-invented-facts rules). Students can rewrite notes with AI any time (`/customize`: quick chips or own instruction; saved per student in `user_topic_notes`), reset, copy and tick topics done (`/progress`). Uses the `chat` AI quota only when notes are generated or rewritten. App: `screens/prep/syllabus_screen.dart` (SyllabusScreen, TopicNotesScreen).
- **Deeper AI tutor answers.** `wantsDeepAnswer()` detects important/difficult/PYQ/practice/in-detail requests (English, Hindi, Hinglish). Those get an exam-level prompt (8-12 questions at real exam difficulty with Answer/Why, self-verified) and `deepAnswer()` (Gemini first, else `gpt-oss-120b` at high effort). Normal replies: no more "simple English"/250-word cap, pitched at the exam's level, medium effort.
- Tested locally: Groq `gpt-oss-120b` still made factual and reasoning mistakes (blood-relation answers, polity numbers), and the local `GEMINI_API_KEY` is invalid, so Gemini paths are untested. **A valid `GEMINI_API_KEY` secret in production is needed for the best quality.**

### 2026-12-17
- **Chat photo viewer** (`widgets/chat_photo_viewer.dart`): sender + time, Reply / Share / Save to gallery / Copy caption / Show in chat / Delete, swipe through the chat's photos, swipe down to close, pinch and double-tap zoom (pages lock while zoomed). `ChatPhotoScope` wraps both chat lists.
- **Hindi in PDFs** (`services/pdf_indic.dart`, `PdfShaper`): the `pdf` package doesn't shape Indian scripts, so any text with Devanagari (or other Indian scripts) is drawn word by word by Flutter's text engine and placed as print-resolution images; English stays real PDF text. Two-pass build; Noto fonts load only when needed. Used by question papers, mock/daily quiz PDFs and deck PDFs. **New PDF text must go through `shaper.text`, not `pw.Text`.**
- **Telegram-style multi-select and forwarding** in partner and group chats (`widgets/chat_selection.dart`). Tap a message → menu (now with Forward, Select); long-press → selection mode (check circles, count bar with Copy / Delete, bottom Reply / Forward; back clears). Forward picker lists connected partners and your groups (search, up to 10 chats). Bubbles show "Forwarded from <original author>".
  - `POST /api/chat/forward` {items: [{source: group|dm, id}], targets: [{type: group|dm, id}]}: checks access to every source and target first, copies oldest-first, keeps the original author on re-forwards, skips polls, shares video/file uploads (no file copy), one push per target chat (msg_type `file` so open chats fetch via after_id).
  - `/groups/delete` and `/dm/delete` accept `message_ids` (≤100); "for everyone" only if every message is allowed; push carries `message_ids`. `expireChatMediaIfUnused()` keeps media alive while a forwarded copy uses it.
  - Migration 034 adds `forwarded_from` to `group_messages` and `direct_messages`.
- App version 1.1.0+5 built for closed testing (doesn't include the Hindi PDF fix or forwarding).

### 2026-12-16 (8)
- **Contact form → admin Inbox.** Form adds optional phone, inline validation, character counter and a success panel; sends the source page. `api/public/contact.php` stores phone, page and user agent (migration 033 also adds `admin_note`, `updated_at`; insert falls back if 033 hasn't run). Admin Inbox: KPI cards (new/read/resolved/all), clickable rows → new detail page `#/inbox/<id>` (`pages/message.js`, `GET /api/admin/contact`): full contact details (copy email/phone, tel, WhatsApp), device, sent-from page, status buttons, reply-by-email with quoted message, internal note (`/admin/contact-update` now accepts `note`), linked app account and earlier messages from the same sender. Opening a new message marks it read.
- **Blog.** File-based posts in `website/_inc/posts/<slug>.php` (return an array: title, desc, date, tags, icon, tone, body HTML, optional faq; future dates are hidden). `/blog` (featured post, topic filter, pagination), `/blog/<slug>` (`post.php`: TOC with scroll-spy, share buttons, FAQ, CTA, related, newer/older), `/blog/feed.xml` RSS. Six original guides. Latest 3 posts on the home page; Blog in nav and footer.
- **SEO.** Canonical URLs on `CANONICAL_URL` (revisiondeck.in) for both domains, hreflang en-IN, robots meta, full Open Graph/Twitter tags with a new 1200×630 `assets/og-image.png`, article meta. JSON-LD: Organization + WebSite (home), BreadcrumbList (every page), ContactPage, FAQPage (/faq and posts), Blog, BlogPosting. Dynamic `sitemap.php` served at `/sitemap.xml` (lastmod, blog posts and topics; static sitemap.xml removed); robots.txt points to it. `.htaccess` + local router rewrite the new URLs.
- `DOWNLOAD_URL` still empty: `play.google.com/store/apps/details?id=com.revisiondeck.app` returned 404 on 2026-12-16. Set it once the listing is public.

### 2026-12-16 (7)
- **Admin lists: professional pagination and list chrome** (`admin/js/list-page.js`, `js/ui.js` `pager()`/`skeletonRows()`, `assets/admin.css`). Every `mountList` table now has:
  - a count chip ("1,234 users", via the new `noun` option);
  - labelled filter selects, and removable chips for active filters;
  - a search clear button and skeleton rows while loading;
  - "Export" of the current page as CSV;
  - a pager with "Showing x–y of z", first/prev/numbered pages with ellipsis/next/last, a rows-per-page selector (10/25/50/100, remembered per list in `localStorage` and in the URL as `per=`), and "Go to page" for more than 5 pages.
- **Admin look:** colours now match the app's blue (#2563EB), with a navy sidebar and accent bar for the active item, uppercase table headers and softer cards.
- **Admin API:** `/admin/users` now takes `per_page` (5–100, default 25; it was fixed at 50).
- **Website** (no layout rewrite; the site was already polished):
  - an announcement bar on every page ("NEW: AI question papers… / weekly AI study plan");
  - home: a "Just added to the app" section (question papers, study plan, achievements & XP, live chat upgrades) and a question-paper showcase with a CSS mock-up of the PDF;
  - AI tools: new `#papers` and `#plan` sections, plus 3 new tiles in the limits grid;
  - features: chat (typing, online, edit/delete/search), achievements and mock PDF ticks;
  - pricing: a Pro list item and 2 compare rows (question papers, PDF downloads);
  - the hero has a subtle dot grid.
- **Local previews** (`.claude/launch.json`, not committed): `website` on :8090 with `-t website` plus the clean-URL router, and `admin` on :8099 with a local router that sets a throwaway `ADMIN_PASSWORD`.

### 2026-12-16 (6)
- **Pro: question papers and PDF downloads.**
  - **Exam Prep → Question paper** (`screens/prep/question_paper_screen.dart`) lists saved papers and opens a designer. The designer covers:
    - title, exam, up to 10 topics (each becomes a section), 10/25/50/75/100 questions;
    - difficulty (easy / like the real exam / hard) and language (English / Hindi / Hinglish);
    - marks 1/2/4, negative marking none/¼/⅓/½, and time (auto = 1.2 min per question);
    - toggles for sections, OMR sheet, answer key and solutions.
  - **Backend:** `api/papers/papers.php` handles `GET /api/papers/list`, `GET /api/papers/get?id=`, `POST /api/papers/generate` and `POST /api/papers/delete`. All are Pro-only (402 otherwise), limited to 10 papers a day, and reuse `generateMcqs`. Migration 032 adds the `question_papers` table.
  - **PDF** (`services/paper_pdf.dart`, `buildPaperPdf`): navy cover band, info strip (time, max marks, questions, marking), Name/Roll/Date lines, instructions, topic sections with marks, two-column options when they are short, a faint RevisionDeck watermark, an OMR bubble sheet (25 per column), an answer-key grid and solutions. Noto Sans with a Devanagari fallback. `PaperPreviewScreen` handles print, share and save.
  - **Mock report:** a PDF menu with "My answers PDF" (score box, your answer vs the correct one in green/red, explanations) and "Question paper PDF" (blank paper, OMR and key, to retake on paper).
  - **Daily quiz:** a PDF button (UPSC +2/−⅔, SSC +2/−½).
  - **Pro gate:** free users get the Pro sheet (`openPaperPdf`).
  - **Test:** `test/paper_pdf_test.dart` builds sample papers with local fonts.
- **Known limit:** "hard" questions from the small Groq model can be factually weak, especially for history. Consider a larger model for papers.

### 2026-12-16 (5)
- **Background notifications: root cause found.** The server has never sent a push. The repo has no `FIREBASE_SERVICE_ACCOUNT_B64` secret, so every deploy writes an empty key, and `/api/users/push-check` reports `server_configured: false`. The app side (permission, token upload, `chat_messages` channel, background handler) is fine.
  - **Fix (owner action):** set the secret from a Firebase service-account key, then redeploy.
  - **Added:** `GET/POST /api/users/push-check` (server key OK? device registered? POST sends a test push), and Settings → **Test notifications**. `fcm.php` now records why a send failed and clears device tokens Firebase reports as unregistered.
- **Group chat now matches partner chat:** edit your message (shows "edited"); delete for me, or for everyone (the sender, or the group creator as admin; polls and battles excluded); search messages; copy.
  - **New endpoints:** `/api/groups/edit` and `/api/groups/delete`.
  - **Migration 031:** `group_messages.edited_at`, plus the `group_message_hides` and `chat_typing` tables.
  - **Feed:** the group messages feed now returns `edited_messages`, `active_ids` (deletes sync), `typing` and `online_names`.
- **Live typing ("typing…") in both chats**, like WhatsApp, with animated dots in the chat header.
  - **DMs:** the header shows "typing".
  - **Groups:** "Ravi is typing", "Ravi and Asha are typing" or "3 people are typing". When nobody is typing, the group header shows who is online ("Ravi, Asha +2 online").
  - **How it's sent:** `POST /api/chat/typing` at most every 4 s while typing, and a stop after 5 s idle, on send, or when the app goes to the background. Typing rows expire after 6 s. It is delivered instantly by push when FCM is configured, otherwise on the next poll.
  - **Files:** `widgets/chat_typing.dart`, `test/chat_typing_test.dart`.

### 2026-12-16 (4)
- **Animations, achievements and a learning path** (app only, saved on the device; `services/progress_service.dart`, `widgets/celebrations.dart`, `widgets/daily_quiz_prompt.dart`, `screens/prep/achievements_screen.dart`).
  - **Daily quiz card when the app opens.** An animated card (floating icon, light sweep, streak / XP / level, pulsing Start button) shows once a day on the Decks tab. It is skipped if today's quiz is done or the user chose "Don't show daily". The last exam picked (UPSC/SSC) is remembered.
  - **Completion animations.**
    - Right quiz answer: a small confetti burst.
    - Finished quiz: confetti and an animated score ring with streak, XP and level.
    - Study-plan task: an animated check, a confetti burst and a "+XP" float. A full day or a full week gets bigger confetti.
    - Mock test: confetti after submitting.
  - **New features.** Prep tools the user hasn't opened show a pulsing NEW tag. Opening one the first time slides in an animated "New feature explored" banner with Explorer progress.
  - **Achievements screen** (new first tile in Exam Prep):
    - Level header with animated XP and progress bar.
    - A winding 10-level path (Starter → Legend) that draws itself in, with a pulsing "You are here" node.
    - 12 badges with progress, and a "How to earn XP" guide.
    - A badge unlock or level-up shows a dialog with a popping badge, spinning rays and confetti.
  - **XP and streak.** Quiz: 10, plus 2 per right answer, plus 10 for a perfect score. Task: 5. Full day: +15. Mock: 20. New feature: 5. Rewards are counted once per task, day or quiz. The streak grows on days with any quiz, task or mock.
  - **Tests.** New `test/progress_service_test.dart`.

### 2026-12-16 (3)
- **Study plan you set up with AI** (`screens/prep/study_plan_screen.dart`, `backend/utils/study_plan.php`, `api/insights/plan.php`, migration 030 `study_plan_settings`).
  - **Plan setup screen.**
    - Easy section: weekly topics (with suggestions from weak topics and recent decks), time per day, study days (other days are rest days), daily quiz (Auto / Current affairs / Topic), weekly test.
    - Advanced section: intensity (light / balanced / intense), kinds of tasks, goal.
  - **Plan view.**
    - Dated day cards with a TODAY badge.
    - Tap a task to start, edit, move or remove it. "+ Add task" on each day. Tap a day's title to rename its focus.
    - "Ask AI to adjust" offers quick chips or free text, 5 per day. Only unfinished tasks from today on are changed.
  - **Automatic tasks.**
    - Daily quiz (10 min) on each study day. It opens the current-affairs Daily Quiz or a 10-question mock on that day's topic.
    - Weekly test (30 questions on the week's topics) on the last study day.
  - **API.** `GET ?v=2`, POST `action` = setup / settings / adjust / edit; ticks use task ids. Old app versions still get the previous behaviour, and old plans keep their ticks. Limit: 5 builds a day.
  - **Prompt rules.** The AI sticks to the chosen topics and adds no quiz or test tasks of its own; freed days get no quiz.
  - **Testing.** Local PHP checks pass, and live setup, edit, tick, move and adjust were tested on the server.

### 2026-12-16 (2)
- **Settings easier to find** (users couldn't find it): the profile photo at the top-left of every main tab (`widgets/profile_button.dart`) now has a blue gear badge. The first launch after the update shows a one-time "Settings & profile are here" hint (`settings_hint_shown_v1` in SharedPreferences; skipped quietly if storage fails). Verified on the emulator.
- **Fixes:**
  - `app_theme.dart`: import `CupertinoPageTransitionsBuilder` from `cupertino.dart`. Flutter 3.47 no longer exports it from `material.dart`, so the app didn't compile.
  - `media_send.dart`: `makeVideoThumb` now awaits `compute`, so a failed thumbnail returns `null` instead of throwing.
- `flutter analyze` clean; 65 tests pass.

### 2026-12-16
- **Partners page redesign** (WhatsApp/Telegram-style list). A "Find study partners" row at the top; **Requests** as cards with name, exam · target year · city and Accept / Decline; filter chips **All · Unread · Connected · Sent**; search inside your partners (name, exam, city). Each row shows the avatar with a green dot when online, name, Pro badge and mute icon, exam · city, the last message with sent/delivered/read ticks for your own messages, WhatsApp-style time (14:05, Yesterday, Mon, 12/03/26) and an unread count. `GET /match/partners` now also returns `unread`, `presence` (respecting both people's "last seen" setting), `last_status` and `user.is_pro`.
- **Chat wallpaper.** Settings → Appearance → Chat wallpaper: 8 colour wallpapers (Classic, Sky, Meadow, Peach, Lavender, Mint, Night, Plain), each with light and dark versions and an optional study doodle pattern (books, pencils, bulbs, formulas; drawn once and cached), or the student's own photo (copied into the app, dimmed for readability). Live preview; saved on the phone only (`widgets/chat_wallpaper.dart`, `screens/settings/chat_wallpaper_screen.dart`). Used by group and direct chats.
- **Mock test retest.** The report has **Retake test** (all questions) and **Only missed (n)** (wrong and skipped). `POST /mock/retake {id, only: all|wrong}` makes a new timed attempt with the same questions, question and option order shuffled, same time per question. Retakes use no AI and don't count against the mock-test allowance (migration `029_mock_retake.sql`: `mock_tests.retake_of`); the list marks them "Retake".
- **Fix: "deactivated widget's ancestor" errors in chats.** Swipe-to-reply created its animation lazily, so rows that were never swiped created one inside `dispose()` while scrolling removed them. It is now created on the first swipe only.
- **Offline mode and instant screens.**
  - Every server read (`ApiService.get`) is saved on the phone (`services/api_cache.dart`: per user, in memory plus small JSON files in the app's support folder, written only when the answer changed, trimmed past 600 files, cleared on sign-out). "What's new since" polling requests are not saved.
  - Without internet, reads return the last saved answer instead of failing, and a slim "You're offline · showing saved data" bar shows at the top. The app checks `/backend/health` every 8 s while offline, hides the bar when the server is back and refreshes the deck lists.
  - Decks, study groups, Threads, partners, notifications and both chat screens draw saved data instantly, then replace it with the server's answer (`loadWithCache` + `api.cacheOnly`).
  - Pictures (avatars, post photos, chat images, stories) are kept on the phone with `cached_network_image` (`widgets/cached_image.dart`).
- **Chat scrolling crash fixed.** Message rows used one GlobalKey each for jump-to-reply, which caused "Duplicate GlobalKey" errors while scrolling as new messages arrived. Rows now use `ValueKey(message id)` with `findChildIndexCallback`, and register their position in `ChatAnchors` for jump-to-reply.
- **Deploy order.** The deploy now applies database migrations before copying new code into the sites, and stops without changing anything if the database can't be reached.
- **Admin: monitor user content and block accounts.**
  - **Chats & stories** page (Content): every group message, direct message and story, newest first, searchable (text, sender, group/receiver, file name), group messages filterable by type. Photos show as thumbnails; videos/files link to the download while the server still has them (2 days), else "expired". **Remove** deletes a message or story for everyone, with its attachment (`POST /admin/content-delete`).
  - **User page:** new tabs Group messages, Direct messages, Threads (their posts and comments with reports) and Stories; counts for posts, comments, stories and reports on their posts. **Block** (with a reason shown to them) and **Unblock**; Users list has a Blocked filter and pill.
  - **Blocking** (migration `028_user_blocking.sql`: `users.blocked_at`, `blocked_reason`): every app request from the account returns 403 `code: account_blocked` (checked in `authenticate()`), its push token is cleared, and it is hidden from partner search and suggestions, stories and the Threads feed. Old messages stay unless removed. The app shows a full-screen "Account blocked" page with the reason, Contact us and Sign out.
  - Privacy: admins can now read direct messages. The privacy policy should say that messages may be reviewed for safety and abuse reports.
- **Videos, files and a photo editor in chats** (groups and DMs), Telegram/WhatsApp style.
  - **Attach menu:** Photo, Camera, Video, File (groups keep Poll and Quiz too; the DM photo button is now an attach button).
  - **Photo editor** (`pro_image_editor`) opens after picking a photo: crop, rotate, draw, text, emoji, filters, blur.
  - **Video send screen:** preview, trim, SD/HD, mute, caption, with an estimated size. Compressed on the phone (`video_compress`, 640×480 or 1280×720) before upload; a clip ≤ 16 MB sent in HD untrimmed goes as is.
  - **Files:** any document up to 50 MB with an optional caption; shown with a type icon, name and size; tap opens it in another app (`open_filex`).
  - **Storage like WhatsApp:** the server only relays. Files live in `uploads/media/` for **48 hours** and are then deleted; the `chat_media` row keeps name, size, duration and a ~3–8 KB preview so old messages still render ("expired"). Phones keep their own copy in app storage (`services/media_cache.dart`): the sender's copy is saved at upload, receivers download once on tap (or automatically up to 3 MB) and then play/open offline. Videos can be saved to the gallery (`gal`) or shared (`share_plus`).
  - **Bubbles:** video preview with duration and size, download/progress ring (tap to cancel), full-screen player with seek, ±10 s double-tap, save and share. Upload progress shows on the sender's pending bubble.
  - **Backend:** migration `027_chat_media.sql` (`chat_media`; `media_id` on `group_messages` and `direct_messages`); `utils/chat_media.php`; `POST /chat/upload`. Stored as random `*.bin` names served as downloads only. Expired files are removed by about one upload in ten, and optionally by `cron/cleanup_media.php` (hPanel cron, hourly). Message lists, previews, notifications and reply quotes label media ("🎬 Video", "📎 notes.pdf"). Video/file pushes make the app fetch the message (the preview is too big for FCM).
- **WhatsApp-style reactions, seen ticks and last seen** in group chats and DMs.
  - **Reactions:** long-press (or tap in a DM) a message → emoji bar (👍 ❤️ 😂 😮 😢 🙏 and "+" for more). A pill under the bubble shows them; tap it to see who reacted, or to remove yours.
  - **Ticks:** clock → one grey tick (sent) → two grey (delivered: their app synced) → two blue (read: they opened the chat). In groups, blue means every other member has read it; long-press your own message → **Message info** lists Read by / Delivered to / Not delivered yet.
  - **Last seen:** the DM header shows "online" or "last seen today at 10:42"; the group header shows "N online". Settings → Privacy → **Last seen & online** hides it, and (like WhatsApp) you then can't see others' either.
  - **Backend:** migration `026_chat_reactions_receipts.sql` (`users.last_seen_at`, `users.show_last_seen`, `direct_messages.delivered_at/read_at`, `group_reads`, `message_reactions`; older DMs and existing members are treated as read). Helpers in `utils/chat_meta.php`. `dm/messages` and `groups/messages` now mark messages read and return `reactions`, `receipts`, and `presence` / `online_count` (+ `reactions_from_id`). `chat/updates` marks deliveries and refreshes last seen. Group join/create/add-member start the new member's receipts at the latest message. New FCM data events: `direct_chat_receipt`, `group_receipt`, `chat_reaction`.
  - "Online" means a request in the last 50 s (the app polls every 20 s while open). Without `FIREBASE_SERVICE_ACCOUNT_B64` (6.7), ticks and reactions update on the next poll (5 s in an open chat) instead of instantly.
- **Compact layout by default**, with Settings → Appearance → Layout (Comfortable / Compact / Extra compact).
- **Partner search redesign:** cards with the full name on its own line, tags, and Message / Connect actions.

### 2026-12-15 (2)
- **Website restored after a 403.** Both domains showed 403 on `/` and 404 on root pages after the 10:56 UTC deploy, though its log listed all files. The API kept working. Re-running `deploy.yml` restored them. Same cause as 6.8 (hPanel Git deployment re-syncing the webroot); disable it in hPanel to stop repeats.
- **Website now covers the app's current features:**
  - **Features:** new Exam prep section (mock tests, report, weak topics, study plan, daily current-affairs quiz) and Threads section (including boosts). Groups list leaderboards and quiz battles. "And more" adds PDF export and the Pro badge.
  - **AI tools:** photo and voice doubts, notes/PDF → flashcards, weak-topic report and weekly study plan. The limits grid adds photo doubts, notes → cards and mock tests.
  - **Home:** feature grid adds Threads, Timed mock tests and Daily current-affairs quiz (9 cards).
  - New icons in `_inc/layout.php`: `mic`, `trophy`, `file`, `news`.

### 2026-12-15
- **Play Console Reviewer / Demo Sign-in & Dart 3.11.3 compatibility:**
  - Added `backend/utils/demo_auth.php` (HMAC-SHA256 `rd_demo.` token signer/verifier), `POST /api/auth/demo-login` (`backend/api/auth/demo_login.php` seeding `reviewer_play_2026` with Pro access, hidden from public search via `is_public = 0`, aspirant profile, and sample deck), and updated `backend/middleware/auth.php` & `backend/index.php`.
  - Updated `ApiService` (`setDemoSession`, `demoLogin`, `isSignedIn`), `SplashScreen`, `SettingsScreen` (`_logout`), and `OnboardingScreen` (`Reviewer / Demo sign in` modal sheet) so Google Play reviewers can access all free and Pro features cleanly without Gmail account hurdles.
  - Resolved Dart `3.11.3` pub constraints in `pubspec.yaml` (`record`, `printing`, `pdf`, `google_mlkit_text_recognition`, `image` override), fixed non-const `pw.FontWeight.bold` in `deck_pdf.dart`, and removed unused import in `app_theme.dart`.
  - Added native **Google Play In-App Updates** (`com.google.android.play:app-update:2.1.0` via `MainActivity.kt` `com.revisiondeck.app/update` channel + `AppUpdateService`, wired into `HomeScreen` and `OnboardingScreen`) so Closed Testing & Production users get prompted to update automatically inside the app.

### 2026-12-12 (7)
- **Pro plan with 12 paid features; the basics stay free.**
- **Plans:**
  - Monthly ₹50 for 30 days, or Yearly ₹399 for 365 days ("₹33/month, save 33%").
  - `utils/razorpay.php` adds `PRO_PLANS` and `users.pro_plan`. `create-order` takes `{plan}`. Days stack on any time left.
  - `markOrderPaid` now extends Pro only once per order.
- **Migration `025_pro_features.sql`:**
  - New `ai_usage_daily` columns: `notes_used`, `photo_used`, `mock_used`.
  - New column `posts.boosted_until`.
  - New tables: `post_boosts`, `mock_tests`, `study_plans`, `daily_quizzes`.
- **Limits** (`utils/ai_quota.php`, Free → Pro):
  - Notes → cards: 1 → 10 a day.
  - Photo doubts: 2 → 15 a day, with their own quota instead of chat credits.
  - Mock tests: 1 a week of up to 10 questions → 5 a day of up to 100 questions.
  - Groups: up to 15 members → up to 50 when the creator is Pro.
  - Boosts: 3 per 30 days.
  - `requirePro()` returns 402. The app shows the Pro sheet for any 402.
- **New endpoints:**
  - `ai/notes-to-deck`: photo, or PDF pages for Pro. Vision OCR, then cards.
  - `ai/transcribe`: Groq Whisper, Hindi or English.
  - `mock/create|submit|get|list`: parallel Groq batches in `utils/mcq.php`. Reports come from `utils/mock.php`.
  - `insights/report`, `insights/plan`: weak topics from mocks and practice, plus a weekly adaptive plan (`utils/insights.php`).
  - `quiz/daily`: national news feeds → AI picks exam-relevant items → 10 MCQs, cached per IST day and exam.
  - `decks/export`, `posts/boost`, `groups/leaderboard`, `groups/battle`.
  - `is_pro` is now returned on profiles, posts, comments, partner suggestions and group members.
- **App:**
  - **Exam Prep hub** (graduation-cap button on Decks, a strip on My decks, Settings row):
    - Mock test home, timed test (palette, mark for review, auto-submit, resumes after restart) and report.
    - Daily quiz, weak topics, study plan, notes → cards.
  - **Pro sheet** with a Yearly/Monthly picker, plus upsell cards.
  - **Mic button** in AI Tutor for voice doubts (`RECORD_AUDIO` permission).
  - **Deck "Export as PDF"** (`pdf` + `printing`; Devanagari font fallback).
  - **PRO badges** on posts, comments, profile, partner lists and group members. Group info shows "x of max members".
  - **Post "Boost to top for 24h"** and a "Boosted" label.
  - **Group chat trophy button:** weekly leaderboard and "Start a quiz battle".
  - New packages: `pdf`, `printing`, `pdfx`, `file_picker`, `record`, `path_provider`.
- **Website:** pricing has 3 plans (Free / Pro Monthly / Pro Yearly) and a full Free-vs-Pro table. FAQ, home JSON-LD, terms, refund, privacy and AI-tools pages are updated.
- **Verified:**
  - **Live API with the test account:** gating returns 402/429; a 100-question mock is generated in about 2 s; Free and Pro reports; study plan; transcription; notes → 10-card deck; quiz battle → leaderboard points; yearly order of 39900 paise; daily UPSC quiz quality.
  - **Emulator:** Exam Prep hub, Pro sheet, a full Free mock test → report, with no layout overflow.
  - `flutter analyze` is clean.
- ⚠️ **Behaviour change:** groups whose creator isn't Pro can't take new members once they reach 15. Existing members stay.

### 2026-12-12 (6)
- **Pricing: Monthly Standard is now ₹50 per 30 days** (was ₹199). The limits are unchanged.
  - **Server:** `utils/razorpay.php` sets `PRO_PLAN_AMOUNT_PAISE = 5000`.
  - **Checkout page:** `payments/checkout.php` now prints the price from the order's `amount_paise` instead of hard-coded text. Orders created before the change keep their original amount.
  - **App** (`chat_widgets.dart`): the upgrade labels, the payment hint and the fallback amount (5000) are updated.
  - **Website:** pricing, FAQ, home (including the JSON-LD offer), refund and terms pages are updated.
  - **Verified live:**
    - `create-order` returns `amount 5000 INR`.
    - The checkout page shows "Pay ₹50 with Razorpay".
    - `/pricing` shows ₹50.

### 2026-12-12 (5)
- **Fix: AI flashcards returned fewer cards than requested** (for example, 18 of 20).
  - **Cause:** `generateCards()` (`utils/deckgen.php`) accepted whatever the model returned and only cut extras.
  - **Fix:**
    - The prompt now says "You MUST return exactly N cards".
    - Duplicate questions are dropped by `uniqueCards()`, which ignores case and punctuation.
    - If cards are still missing, up to 2 top-up calls ask for exactly the missing number and list the existing questions so they aren't repeated.
  - **Scope:** applies to the Flashcards tab, Generate deck and Scheduled decks, which all share `generateCards()`.
  - **Verified live:** 20 → 20, 20 → 20 and 15 → 15, all unique, in 2–5 s.

### 2026-12-12 (4)
- **Fix: "BOTTOM OVERFLOWED" on Group info.**
  - **Cause:** the Media / Links / Polls tabs show an empty state in the short space left under the header, and the empty state was a fixed-height column.
  - **Fix:** `TgEmptyState` now wraps its content in `Center > SingleChildScrollView`. When space is short it scrolls instead of overflowing. This keeps intrinsic sizing, so it still works inside `SliverFillRemaining(hasScrollBody: false)`, and it covers every empty and error state in the app.
  - **Text size:** `main.dart` caps the system text scale between 0.85× and 1.3× through `MaterialApp.builder`, so very large phone font settings can't break layouts.
  - **Sweep:** checked at 1.3× font across Decks, Community, Groups, Partners, Threads, AI Tutor (Ask and Flashcards), Notifications, Settings and Group info. No overflow errors in the debug log.

### 2026-12-12 (3)
- **Fix: connect requests now appear in Notifications.**
  - **Cause:** `POST /api/match/request` only wrote to `matches`. The `notifications` table was only used for AI-deck notifications.
  - **Backend:**
    - New `utils/notify.php`:
      - `notifyUser($db, $to, $type, $title, $body, $actorId, $replace)` inserts the in-app notification and sends a best-effort FCM push to the user's token. It never throws.
      - `markConnectRequestRead()` and `notifyUserLabel()`.
    - `match/request` sends `connect_request` ("X wants to connect"). Re-sending replaces the earlier one instead of stacking.
    - When both users request each other, it auto-accepts and sends `connect_accepted` to the other person.
    - `match/respond` marks the request notification read and, on accept, sends `connect_accepted` ("X accepted your request").
  - **Migration `024_notification_actor.sql`:** adds `notifications.actor_id` and backfills a notification for every connect request that was already pending.
  - **`notifications/list`:** now returns `actor {id, name, avatar_url, exam}` and `request_status` (the live status from `matches`).
  - **App (`notifications_screen.dart`):**
    - Request rows show the sender's photo with inline **Accept / Decline**. After answering, the row shows "✓ Accepted · you are study partners" or "Declined".
    - Tapping a connect notification opens the sender's profile.
    - New empty-state text.
    - The model is `AppNotification.actor` / `requestStatus` / `copyWith`.
  - **Verified live:**
    - Test token sent a request to the emulator account ("test arvind"). It appeared with Accept/Decline.
    - Accept connected them, and the sender received "test arvind accepted your request".

### 2026-12-12 (2)
- **App-wide modern UI refresh** (design system in `app_theme.dart` + shared widgets, so every screen picks it up).
  - **Palette:** primary `#2563EB`, slate text `#0F172A` / `#64748B`, page background `#F5F7FB`. Dark mode uses navy `#0B1120` / `#111827`.
  - **Typography:** Inter instead of Roboto, with bold 22px page titles.
  - **App bars and tabs:** light app bars (surface colour, dark bold title, hairline bottom border) replace the blue Telegram bar. Tabs use dark labels with a blue indicator.
  - **Controls:** rounded outlined text fields (12px), buttons with 14px radius and 50px height, a rounded-square FAB, 24px-radius bottom sheets, 20px dialogs, and dark floating snackbars.
  - **Bottom nav:** the floating glass bar, which covered content, becomes a docked bar with a pill highlight behind the selected icon. `HomeScreen` no longer uses `extendBody`.
  - **Settings-style lists:** `TgSection` is now a rounded outlined card under a small-caps header. `TgSettingsRow` icons sit in tinted rounded squares.
  - **Screen updates:**
    - The Settings and Group info headers are profile cards instead of blue banners.
    - The chat wallpaper is neutral, and outgoing bubbles are light blue.
  - **Threads:** posts are rounded cards with spacing, a soft shadow, a divider above the Like/Comment row and a copy button. The app bar has a "+ Post" button, and the composer card reads "What's on your mind?" with a photo shortcut.
  - **App-bar colours:** text, search fields, progress bars and chips that were hard-coded white for the old blue bar now use theme colours: practice, practice history, group and direct chat titles, partner search, notifications, compose post and `TgAppBarChip`.

### 2026-12-12
- **Threads: search bar and filter sheet replace the category and hashtag chip rows.**
  - `GET /api/posts/feed` adds:
    - `q`: up to 5 words, each must match the post body or the author's name.
    - `has_image=1`.
    - `sort=top`: last 30 days, ordered by `like_count + 2 × comment_count`, paged by `offset` and returning `next_offset`. The default sort is still newest, paged by `before_id`.
  - App (`threads_screen.dart`):
    - A search field ("Search posts, people or #tags", 400 ms debounce). A query starting with `#` searches that exact hashtag.
    - A **Filter** button with a badge for the number of active filters opens a bottom sheet: sort (Newest / Top this month), category, "Only posts with photos" and trending hashtags. It applies on "Show results" and has Reset.
    - Active filters show as removable chips plus "Clear all", and only when set.
    - With a search or filter active, the "What's on your mind" composer hides, and an empty result shows "Clear search & filters".
  - `PostFeedPage` gains `nextOffset`, and `PostService.feed()` adds `query`, `withImages`, `top` and `offset`.

### 2026-12-10 (7)
- **Admin console shows the new features.**
  - `/admin/stats` returns `threads` (posts, comments, replies, photo comments, likes, reported/hidden counts, posters in 7 days, top 12 hashtags over 30 days) and `photo_doubts`.
    - Vision photos are user messages whose content starts `[Photo of a question`.
    - OCR scans have `display` starting with 📷 and are not vision.
  - The daily series has a `threads` metric (posts + comments).
  - Threads page: KPI row, a "Trending hashtags" card (click a tag to search it), and **Posts | Comments** tabs.
    - Comments list: `list.php?type=post_comments`, with an optional `post_id` filter where `values: null` means any positive id. It shows reply vs comment, the photo, likes, reports and a snippet of the parent post.
    - Status changes go through `POST /api/admin/comment-update`, which recounts the post's `comment_count` and clears reports on restore.
    - Post bodies highlight #tags, and a post's 💬 count links to its comments.
    - The sidebar badge counts reported posts + comments.
  - AI usage page: a "Photo doubts" card (vision today/all time, OCR scans today/all time, students in 30 days), and 📷/🔍 badges on recent tutor chats.
  - Dashboard: a "Threads today" KPI with a link to items to review, a Threads chart metric, and photo-doubt and Threads rows under App content.

### 2026-12-10 (6)
- **Release APK fix: Google sign-in and all network calls failed.**
  - The main `AndroidManifest.xml` had no `INTERNET` permission. Flutter adds it only to the debug and profile manifests, so release builds couldn't reach Google, Firebase or the API (pages stayed on loading skeletons). It's added now.
  - `proguard-rules.pro` keeps `androidx.credentials.playservices.**` and `googleid.**` so R8 can't strip the Credential Manager provider.
  - Verified: a fresh install of the release APK on the emulator opens Google's "Choose an account" sheet.
  - Release builds are still **signed with the debug key** (`build.gradle.kts`). Before Play Store upload, create an upload keystore and add its SHA-1/SHA-256 **and** the Play App Signing SHA-1 to Firebase, or Google sign-in will fail for store installs.

### 2026-12-10 (5)
- **AI Tutor → Flashcards tab redesigned** (`ai_generator_screen.dart`, `FlashcardGenerator`):
  - Everything sits in one rounded "Create flashcards" card: an icon header, a pill toggle (From notes / From a topic), and a filled, outlined input.
  - Notes mode shows a character counter (40 minimum) with Paste and Clear. Topic mode has a search-style field and "Suggested for <exam>" chips.
  - The card count is a segmented 10/15/20 picker. The button reads "Generate N flashcards", and the profile hint has an icon.
  - Before anything is generated, a 3-step "How it works" strip shows. Results show a "N flashcards ready" header with "Save as deck", and each card is its own rounded tile with the answer in an inset box.
  - The AI deck builder moved to an "Automate" section as "Scheduled decks".

### 2026-12-10 (4)
- **Photo doubts for handwriting and diagrams.**
  - `POST /api/ai/solve-photo` (multipart: `image`, `exam`, `chat_id` | `history` JSON, optional `note`). Max 3 MB; JPG, PNG or WebP. Costs **2 chat credits**.
  - The photo goes to a Groq vision model with the existing key, trying `GROQ_VISION_MODEL` (if set), then `qwen/qwen3.8-27b`, `qwen/qwen3.6-27b` and `llama-4-maverick`.
    Llama 4 Scout is no longer available to this key. Gemini is the fallback, but the server's `GEMINI_API_KEY` is **invalid** (6.1).
  - The reply starts with `Question: <transcription>`. The photo isn't stored; the saved chat keeps the transcription, so follow-ups work.
  - The test account's error replies include the provider errors.
  - Shared tutor helpers moved to `backend/utils/ai_chat.php` (system prompt, history, saving a turn, `chatTopic`), and `solve_doubt.php` now uses them.
  - App: the scan screen has a "Handwritten or a diagram? Send photo (2 credits)" button, also shown when no printed text is found. `ScanQuestionScreen` returns a `ScanResult` (text or photo).
    `DoubtSolverScreenState.askPhoto()` handles it, with Retry. `ApiService.postMultipart` now syncs `ai_quota`.
- **Incident: API down with "Database connection failed".** Hostinger caps the DB user at **500 connections per hour**, and every PHP request opened one. With no FCM secret, an open app polled `/chat/updates` every 6s (about 600 an hour) and an open chat every 4s, so two devices hit the cap.
  - `getDB()` now uses `PDO::ATTR_PERSISTENT` to reuse one connection per PHP worker.
  - Home sync polls every 20s, chat screens every 5s (instead of 4s), and both skip polling while the app is in the background.
  - Deploy runs all migrations and the test-user seed over **one** `mysql --force` connection instead of about 25.
  - Deploy now tests `mysql -h localhost` on the server. It works, so `.env` gets `DB_HOST=localhost` (local socket, no network hop); otherwise it falls back to `srv2109.hstgr.io`. The hourly cap is per DB user, so the hostname doesn't change it.
  - If it happens again, the cap resets within the hour. Adding `FIREBASE_SERVICE_ACCOUNT_B64` (push instead of polling) is the real long-term fix.

### 2026-12-10 (3)
- **Scan a question (photo doubt solving), free.**
  - On-device OCR with Google ML Kit (`google_mlkit_text_recognition`), English plus Hindi (Devanagari).
    Only the text goes to the existing Groq AI Tutor; the photo never leaves the phone, so there's no new API key or cost.
  - Entry points in the AI Tutor: a scanner button in the input, and a "Scan a question" quick action (plus a "Past chats" card).
  - `ScanQuestionScreen` (`screens/ai/scan_question_screen.dart`):
    - Shows the photo with detected text blocks outlined. Tap a block to include or skip it (for example, the next question). An English/हिंदी toggle re-reads the photo.
    - The text is editable, to fix garbled symbols, and capped at 2000 characters.
    - The prompt tells the AI the text came from OCR, to interpret broken notation, and to state the correct option.
  - Android: `text-recognition-devanagari` added to `app/build.gradle.kts`. `android/app/proguard-rules.pro` has `-dontwarn` rules for the Chinese, Japanese and Korean models, which aren't shipped.
  - Limits: maths notation and diagrams are read poorly. A "send photo to a vision model" option (free Gemini key) is the planned follow-up.

### 2026-12-10 (2)
- **Threads comments: replies, likes, photos.**
  - Replies are one level deep, like Instagram. Replying to a reply attaches to the same top-level comment, shown indented under it.
    A "Replying to …" bar sits above the input.
  - ❤ likes on each comment, with optimistic updates. A photo button in the comment input uploads via `/posts/upload-image`.
  - Long-press a comment for Reply, Copy, View profile, Delete or Report.
  - Backend: migration `023_post_comment_extras.sql` adds `post_comments.parent_id`, `image_url` and `like_count`, plus the `post_comment_likes` table.
    `/posts/comment` takes `parent_id` and `image_url`, and pushes both the person replied to and the post author.
    New `POST /posts/comment-like {comment_id, liked}`. `/posts/get` returns `parent_id`, `image_url`, `like_count` and `liked` per comment.
- **#Hashtags.**
  - Tappable in posts and comments (`threadRichText` in `post_card.dart`, alongside links). Tapping one opens `TagFeedScreen`, which has a "post with this tag" button.
  - The Threads tab shows a trending-tags row: `GET /posts/tags?exam=` returns the top 15 tags from the last 30 days.
  - `GET /posts/feed?tag=` filters by whole hashtag. Tags allow letters, digits, `_` and combining marks, so Hindi tags work.
  - The composer hint suggests adding #tags.
- **Seed content:** 10 sample posts with generated images (ids 2–11), posted from the test account.
- Tests: +3 (37 total).

### 2026-12-10
- **Threads: a public feed** where anyone can post about exams, results, doubts, resources, motivation or anything else.
  - Navigation: Threads replaces the Settings tab, keeping 5 tabs (Decks, Groups, Partners, Threads, AI Tutor).
    Settings now opens from your profile photo at the left of each main tab's top bar (`TgProfileButton`, `widgets/profile_button.dart`).
    `TgSearchAppBar` gained `leading`.
  - Feed (`screens/threads/threads_screen.dart`):
    - Tabs: *your exam* / Everyone / My posts; category chips; a "What's on your mind" prompt.
    - Pull to refresh, infinite scroll (`before_id`), and skeleton, empty and error states.
    - Reloads when `PostService.changed` fires.
  - Post card (`post_card.dart`):
    - Author, exam and time; category chip; text that expands with "Show more"; clickable links; photo with pinch-zoom viewer.
    - Optimistic like with a pop animation; comment count.
    - ⋮ menu: copy, view profile, delete (own posts) or report with a reason.
  - Composer (`compose_post_screen.dart`): topic chips with per-topic hints; exam audience chip; up to 3000 characters with a counter;
    photo from gallery or camera (uploaded to ImgBB first); confirms before discarding.
  - Post screen (`post_detail_screen.dart`):
    - Full post plus comments, with an "Author" badge.
    - Optimistic commenting; long-press a comment to copy, view profile, delete or report.
    - Handles a deleted post with a 404 state. Can open by id from a push.
  - Backend:
    - Migration `022_posts.sql` adds `posts`, `post_likes`, `post_comments`, `post_reports`.
    - `utils/posts.php`, plus `api/posts/{feed,get,create,like,comment,delete,report,upload_image}.php` (see §3.3).
    - Rate limits: 10 posts/hour and 30 comments per 10 minutes.
    - Reported posts are hidden from the reporter, and a post is auto-hidden at 5 reports.
    - Comment authors' posts get an FCM push `type: post_comment` (tapping it opens the post).
  - Admin: new **Threads** page (Content section) listing posts with report counts. Status can be set to visible, hidden or deleted.
    Restoring a post clears its reports (`/admin/post-update`, `/admin/list?type=posts`).
  - Tests: +2 model tests (34 total, all passing; `flutter analyze` clean).
  - Deployed (run 48557221389, migration 022 applied). Verified on production with the test account:
    - The full cycle works: feed, create, get, like/unlike, comment, filtered and "mine" feeds, delete comment, delete post. After deletion, get returns 404.
    - Empty posts are rejected (400). Upload with no file returns 400. The admin route returns 401 without a session.
    - The post id 1 test post was deleted afterwards.
- **Sign-in message:** when the device has no Google account, Credential Manager returns "No credentials available".
  The app now says to add an account in Settings → Passwords & accounts; dismissing the picker shows "Sign-in cancelled".
- **Dev emulator:** a local AVD `RD_Light` (Android 14, Google APIs x86_64, 2 GB RAM) with a desktop shortcut.
  Run the app on it with `flutter run -d emulator-5554`. Google sign-in on it needs a Google account added on the emulator.

### 2026-12-09 (6)
- **Reply to a message (WhatsApp-style)** in group chats and DMs. Swipe a message right (with a haptic tick) or long-press → Reply.
  A "Replying to …" bar appears above the input. Bubbles show the quote (sender + one line, photo thumbnail, 📊 for polls);
  tapping it scrolls to the original and flashes it.
  Backend: migration `021_message_replies.sql` adds `reply_to_id` to `group_messages` and `direct_messages`.
  `groups/send` and `dm/send` accept `reply_to_id`, which must be in the same group or conversation.
  Every message payload (list, send, DM edit) includes `reply_to {id,user_id,user_name,message,msg_type,image_url}`.
  FCM data carries it as a JSON string. Helpers: `replyPreviewFromRow`, `loadGroupReplyPreviews` (utils/groups.php), `loadDmReplyPreviews` (utils/dm.php).
  App: `MessageReply`, `GroupMessage.replyTo` (kept by `mergeMessages` when an update lacks it), `TgReplyQuote`, `TgSwipeToReply`,
  `TgReplyBar`, `scrollToChatMessage` (chat_widgets). Group chat gained a long-press menu (Reply, Copy text).
- **Notifications when the app is closed: root cause found.** Production has no `FIREBASE_SERVICE_ACCOUNT_B64` secret,
  so `fcmConfigured()` is false and the server sends no pushes at all (`groups/messages` returns `fcm_enabled:false`).
  While the app is open, chats poll every 4s, which hid this. Fix (owner action): Firebase console → Project settings →
  Service accounts → Generate new private key, then set the secret to its base64 and push or re-run the deploy (see §6.7).
- **Sign-in hardening:** `_googleLogin` logs each step (`[signin] …`), times out `/auth/verify` after 30s, shows the real error,
  and signs out of Firebase if the backend step fails, so there's no half-signed-in state. `ApiService.post` no longer crashes on a non-JSON body.
  Still open: the user reported being stuck on the sign-in screen; waiting for a retry with these logs.

### 2026-12-09 (5)
- **App UI/UX polish pass** (user request: "professional enterprise level"), audited screen by screen in the web preview (light and dark):
  - **Brand:** new `TgBrandLogo` (real `assets/icon/app_icon.png`) on splash, sign-in and About, replacing generic icons. New tagline "Revise smarter. Remember more."
  - **Sign-in:** value-proposition screen (logo, headline, exam list, 3 feature points), Google button pinned at the bottom,
    and "By continuing you agree to our Terms and Privacy Policy" links (opens the website).
  - **Decks:** overview card (day streak · decks · cards) with one-tap "Continue practising" for the last practised deck.
    Rows show "15 cards" instead of the confusing "15/100". The duplicate "open shared box" app-bar icon was removed (it stays in the + sheet).
    The + sheet now has short titles with one-line descriptions (`TgAction.subtitle`), with AI first.
  - **Groups:** chat-list style rows with the latest message ("Riya: …", "You: 📷 Photo", "📊 …") and its time.
    Groups are sorted by latest activity. Backend: `GET /api/groups/list` adds `last_message`, `last_type`, `last_user_name`, `last_at` (UTC ISO) and `last_from_me`.
  - **Settings:** every Account row has an icon, so the rows align. New "Help & legal" section (FAQ, Contact support, Privacy, Terms, About)
    via `openWebsitePage(context, path)` (`kWebsiteUrl` in tg_widgets). "Delete account" opens the contact form with `?topic=account`.
    This is a request flow; there's no self-serve deletion endpoint yet.
  - All 20 `showModalBottomSheet` calls use `useRootNavigator: true`, so sheets always cover the floating nav bar.
- `flutter analyze` clean, 31/31 tests pass.
- Follow-up idea: a real `DELETE /users/me` endpoint, needed for the Play Store data-deletion requirement.

### 2026-12-09 (4)
- **Website is now multi-page** (user request): PHP pages with a shared layout and clean URLs: Home, Features, AI tools, Exams,
  Pricing (comparison table), FAQ (5 groups), Download, Contact, Privacy, Terms, Refund, 404. Plus `robots.txt` and `sitemap.xml`.
  Old `*.html` URLs 301 to the new ones. Site settings moved to `website/_inc/config.php`.
- Verified locally: all 11 pages 200 with the correct active nav, old URLs redirect, `/_inc/*` and unknown paths 404, no PHP
  warnings, 375px mobile has no horizontal overflow.

### 2026-12-09 (3)
- **Marketing website** at the domain root (see 4.9): landing page, contact form, privacy, terms, refund policy, 404.
  Deploy copies `website/` into the webroot; root `.htaccess` hides repo files (6.5).
- **Contact form backend:** migration `020_contact_messages.sql`, `POST /public/contact` (validation, honeypot, 5/hour per IP hash),
  admin **Inbox** page + `POST /admin/contact-update`, `contact_new` in `/admin/stats`.
- Verified locally: pages 200, unknown path → 404 page, contact validation errors shown in the form, 375px mobile header/menu.

### 2026-12-09 (2)
- **Admin rebuilt as a multi-page console** with a sidebar (see 4.8): 9 pages, user detail route, light/dark theme, mobile drawer,
  URL-synced filters, confirm dialogs. New `GET /admin/list` (generic whitelisted lists) and `GET /admin/system`; `/admin/activity` removed.
  Deploy workflow now also has `workflow_dispatch` (manual runs). Verified locally against the live DB: every page loads,
  user tabs, period filter, deep link after reload, light/dark, 375px mobile.

### 2026-12-09
- **Admin panel** at `/backend/admin/` (see 4.8): stats overview, users list and detail, Pro grant/revoke, activity feeds.
  New `middleware/admin.php`, `api/admin/{login,stats,users,user,user_update,activity}.php`, `ADMIN_PASSWORD` in `deploy.yml`.
  Verified locally against the live DB (login, bad-token rejection, all endpoints, UI tabs and drawer, grant + revoke Pro on the test user).
- Fixed the pulled build: `app_theme.dart` was missing the `CupertinoPageTransitionsBuilder` import (analyze clean, 31 tests pass).

### 2026-12-07
- **Telegram-style Partners DM controls (Edit, Delete, Mute, Profile & Shared Listing):**
  - Added migration `019_dm_chat_features.sql` (`direct_messages.{edited_at,deleted_by_sender,deleted_by_receiver}`, `dm_chat_settings` for per-partner mute state), `POST /api/dm/edit`, `POST /api/dm/delete` (`Delete for everyone` / `Delete for me` / `clear_all`), and `POST /api/dm/mute`.
  - Updated `GET /api/dm/messages`, `POST /api/dm/send`, `GET /api/dm/threads`, `GET /api/match/partners`, and `GET /api/chat/updates` so muted partner chats suppress FCM pushes & local unread notifications and reflect deleted/edited messages cleanly.
  - Added `PartnerChatInfoScreen` (`lib/screens/matching/partner_chat_info_screen.dart`) with **See profile**, **Mute notifications** toggle, **Clear chat history**, and **Media / Links / Messages** listing tabs; updated `DirectChatScreen` (`TgBubble.edited` badge, tap/long-press message menu for Copy/Edit/Delete, inline Telegram **Edit message** composer banner, inline search, and header options menu) and `MatchScreen` (muted bell-off indicator).
- **Subject Boxes (sharable folders for decks) & 100-card deck support:**
  - Added migration `018_deck_boxes.sql` (`deck_boxes` table with `subject`, `exam`, `description`, `is_public`, unique `share_code`, plus `decks.box_id`), `backend/utils/boxes.php` (`MAX_CARDS_PER_DECK = 100`, `assertDeckHasCardRoom`, `parseBoxShareCode`, `fetchBoxRow`, `attachDeckPracticeStats`), and `/api/boxes/{create,list,detail,update,delete,assign_deck,clone}` routes.
  - Updated `POST /api/cards/create` & `createDeckWithCards` to enforce the **100 cards max per deck** limit while allowing incremental card creation anytime, updated `GET /api/cards/list` so decks inside public or share-code-opened boxes load cleanly, and added optional `box_id` to `decks/{create,update,list}`.
  - Added `DeckBoxModel` + `kMaxCardsPerDeck` (`lib/models/deck_model.dart`), `BoxDetailScreen` (`lib/screens/decks/box_detail_screen.dart`), `box_sheets.dart` (create/edit Box with multi-deck grouping, move deck to Box, open shared Box by link/code), and updated `DecksScreen`, `CreateDeckScreen`, `DeckEditScreen`, and `PracticeScreen` (`AddCardSheet` shows `X / 100 cards` progress and supports adding new cards anytime).
- **Tiered daily AI limits & Monthly Standard Razorpay Pro plan:**
  - Added migration `015_ai_usage_limits.sql` (`users.is_pro`, `ai_usage_daily`), `016_payments.sql` (`payments`), `017_monthly_plan_limits.sql` (`users.pro_expires_at`), and `backend/utils/ai_quota.php` enforcing per-feature daily limits (**Free**: `5` quizzes, `5` flashcard/deck generations, `10` AI chats, `3` scheduled decks; **Monthly Standard ₹199/mo**: `30` quizzes, `30` flashcard/deck generations, `50` AI chats, `10` scheduled decks), HTTP `429` on exhaustion, and `GET /api/ai/usage`.
  - Integrated native in-app Razorpay Checkout (`razorpay_flutter` on Android with HMAC-SHA256 verification via `POST /api/payments/verify` granting 30 days of Monthly Standard via `pro_expires_at`, plus `RAZORPAY_KEY_ID` / `RAZORPAY_KEY_SECRET` stored in GitHub Secrets & injected via `deploy.yml`; `backend/api/payments/checkout.php` retained as fallback).
  - Updated `AiQuota`, `AiQuotaPill(kind:)`, `showAiQuotaSheet` (3 per-category progress bars + plan comparison + upgrade CTA), `AiGeneratorScreen`, `DeckBuilderScreen`, `CreatePollSheet`, and `SettingsScreen` so users can clearly view all daily limits.
- **Custom exam/field input & AI suggestions on "Other":**
  - Added `POST /api/ai/suggest-fields` (`backend/api/ai/suggest_fields.php`) returning AI-generated field suggestions from an optional user hint (with static fallback).
  - Upgraded `pickExam` (`lib/widgets/chat_widgets.dart`) so choosing **Other** opens a custom field sheet where users can type their own exam/field, tap starter chips, or generate AI suggestions; updated `SettingsScreen`, `AspirantProfileScreen`, `AiGeneratorScreen`, `DeckBuilderScreen`, and `DeckEditScreen` to preserve custom fields; and redesigned `DeckBuilderScreen` with inset rounded cards, filled inputs, horizontal topic pills, and sliding pill segments.
- **Real-time & background chat notifications:**
  - Added migration `014_fcm_tokens.sql` (`users.fcm_token`), `POST /api/users/fcm-token`, `GET /api/chat/updates` (lightweight incoming DM, group message & match request feed), `fcmSendToken` in `backend/utils/fcm.php`, and direct FCM notifications in `dm/send.php` & `groups/send.php`.
  - Upgraded `NotificationService` (`lib/services/notification_service.dart`), `AndroidManifest.xml` (`chat_messages` channel), `main.dart` (`onBackgroundMessage`), and `HomeScreen` to request Android notification permission on startup, register FCM tokens, poll chat updates, show heads-up `chat_messages` notifications when outside the active chat, display unread badges on Groups & Partners tabs, and deep-link directly to the DM or group chat on tap.
- **Compact Liquid Glass / frosted water UI components:**
  - Added reusable `TgGlass` frosted water container (`BackdropFilter` blur, subtle translucent gradient, crisp specular rim) in `tg_widgets.dart`.
  - Upgraded `TgBottomNav` into a true floating `extendBody` Liquid Glass capsule (`60px`, borderless sliding water-drop tab indicator, transparent backdrop so page lists blur cleanly underneath, with bottom FAB/list clearance across tabs), and upgraded `TgDatePill`, `TgServicePill`, `AttachmentPreviewBar`, `TgChatInput`, `StoriesStrip` CTA, `StoryViewerScreen` captions, and `PartnerSearchScreen` filter pills (with floating compose bar overlays in `GroupChatScreen` and `DirectChatScreen`).
- **Telegram-style Partners & Chats, Public Search Page, and Profile Privacy:**
  - Added migration `013_profile_privacy.sql` (`users.is_public`), exposed `is_public` in `/api/users/me`, `/api/users/update`, and `/api/users/profile`, extracted `backend/utils/matching.php`, and added `GET /api/match/partners` (deduplicated chats, connected partners, and incoming requests) + `GET /api/match/search` (searches only public profiles, sorted same-field first).
  - Updated `SettingsScreen` with **Privacy → Public profile** toggle, cleaned up `MatchScreen` to show only active partner chats/connections and incoming requests (zero duplicate rows), and added `PartnerSearchScreen` (`lib/screens/matching/partner_search_screen.dart`) with public aspirant search + **All public / Same field first** filters.
- **Partner connection requests & 1-on-1 direct messaging:**
  - Added migration `012_direct_messages.sql`, `backend/utils/dm.php`, `POST /api/match/respond` (`accept`/`decline`), mutual auto-accept in `POST /api/match/request`, `match_direction` in `GET /api/match/suggest`, and DM endpoints (`GET /api/dm/threads`, `GET /api/dm/messages`, `POST /api/dm/send`, `POST /api/dm/upload-image`).
  - Added `DirectChatScreen` (`lib/screens/matching/direct_chat_screen.dart`), shared `AttachmentPreviewBar` / `ChatBubbleImage` in `chat_widgets.dart`, `Message` button in `UserProfileSheet` & `MatchScreen` (so any aspirant can message or connect regardless of exam field), and **Direct messages** + **Connection requests** (Accept/Decline) sections on `MatchScreen`.
- **Study partners field-first ranking:**
  - Updated `GET /api/match/suggest` so all active non-rejected aspirants in the DB are listed (up to 30, returning `same_field` and `match_status`), sorting same-exam / same-branch partners first on top and showing other-field partners underneath instead of returning an empty list.
  - Updated `MatchScreen` (`lib/screens/matching/match_screen.dart`) with **Same field · Top matches** and **Other study partners** sections, exam search, and persistent `Sent` / `Connected` button states.
- **Use-case image sizing, thumbnails & reliable storage fallback:**
  - Added `ImageUploadUse` presets (`lib/utils/image_presets.dart`): avatars/group icons (`400x400`, q78), chat media (`1080x1080`, q76), and stories (`900x1600`, q78); updated `TgAvatar`, chat bubbles, and `GroupInfoScreen` Media grid with `thumb_url` + `cacheWidth`/`gaplessPlayback`.
  - Updated `backend/utils/imgbb.php` and upload endpoints (`groups/avatar`, `users/avatar`, `groups/upload-image`, `stories/create`, `groups/info`) with server-side GD resize, EXIF orientation correction, thumbnail generation (`_thumb`), and automatic fallback to `backend/uploads/` over Hostinger HTTPS whenever ImgBB fails (e.g., ImgBB key `code 103` forbidden).
- **Group creator photo, add members, and shareable invite links:**
  - Added migration `011_group_avatar_and_invite.sql` (`study_groups.avatar_url`, unique `invite_code`), `POST /api/groups/avatar` (creator-only ImgBB upload), `GET /api/groups/search-users`, `POST /api/groups/add-member`, `POST /api/groups/invite-reset`, and invite-code support in `POST /api/groups/join` (group cap 50, user cap 20).
  - Updated `GroupInfoScreen` with creator group photo editing, **Add member** search sheet, Copy/Share invite link (native Android share sheet via `MainActivity.kt` `MethodChannel`), and **Join with invite link** on `GroupsScreen`.
- **Profile photos, 24h stories, Group Info & clickable links:**
  - Added migration `010_avatars_and_stories.sql` (`users.avatar_url`, `user_stories`, `story_views`) and shared `backend/utils/imgbb.php`.
  - Added endpoints `POST /api/users/avatar`, `GET /api/users/profile`, `GET /api/stories/list`, `POST /api/stories/create`, `POST /api/stories/view`, `POST /api/stories/delete`, and `GET /api/groups/info` (members + shared media + extracted links + polls).
  - Updated `TgAvatar` (`imageUrl`, unseen/seen story rings), added `StoriesStrip` + full-screen `StoryViewerScreen` (`lib/widgets/story_widgets.dart`), `UserProfileSheet` (`lib/widgets/user_profile_sheet.dart`), `GroupInfoScreen` (`lib/screens/groups/group_info_screen.dart`), Settings photo/story actions, and clickable links in `TgBubble` (`url_launcher`).
- **Telegram Night dark mode:**
  - Added `TgColors` `ThemeExtension`, `buildDarkTheme()`, and `ThemeController` (persists `System default` / `Light` / `Dark` via `shared_preferences`) in `app_theme.dart` and `main.dart`.
  - Updated all shared widgets and screens to adapt via `context.tg`, and added **Settings → Appearance → Theme** picker.
- **Group chat polls & AI quiz generator:**
  - Added migration `009_group_polls.sql` (`group_polls`, `group_poll_options`, `group_poll_votes`, plus `msg_type`/`poll_id` on `group_messages`).
  - Added `POST /api/groups/poll-create` (single/multi-choice voting polls & quiz polls), `POST /api/groups/poll-vote` (quiz answer lock + reveal, poll vote toggle/switch, FCM `group_poll_vote` push), `GET /api/groups/poll`, and `POST /api/groups/poll-generate` (AI MCQ generator for 1–5 questions via Groq/Gemini).
  - Added `GroupPollBubble` and `CreatePollSheet` (`lib/widgets/group_poll_widgets.dart`) with animated percentage bars, quiz correct/wrong + explanation reveal, and 1-to-5 AI quiz batch posting from the `+` menu and app-bar poll button.
- **Group chat migrated to Hostinger MySQL + FCM realtime + ImgBB image sharing:**
  - Diagnosed Firestore failure on device (`403 PERMISSION_DENIED: Permission denied on the service.` on `firestore.googleapis.com`).
  - Removed `cloud_firestore` dependency; added `backend/migrations/007_group_messages.sql`, `008_group_message_images.sql`, `backend/utils/groups.php`, `backend/utils/fcm.php` (pure-PHP FCM HTTP v1 topic push), `GET /api/groups/messages` (supports `after_id` incremental sync), `POST /api/groups/send` (membership-checked, optional `image_url`, triggers FCM `group_<id>` data push), and `POST /api/groups/upload-image` (server-side ImgBB upload using `IMGBB_API_KEY` secret).
  - Updated `deploy.yml` to pass optional `FIREBASE_SERVICE_ACCOUNT_B64` and `IMGBB_API_KEY` into `backend/.env`.
  - Added `GroupMessage` model (`lib/models/group_message_model.dart`), updated `ChatService`, `TgBubble`/`TgChatInput`, and `GroupChatScreen` for MySQL load/send + ImgBB photo sharing (gallery/camera, caption preview, full-screen zoom) + optimistic bubbles + `FirebaseMessaging.onMessage` realtime updates + adaptive fallback polling (30s when FCM active, 4s otherwise).
  - Restored `google-services.json` locally (gitignored), added `kotlin-android` plugin in `app/build.gradle.kts`, and relaxed `flutter_local_notifications` constraint to `>=22.3.3 <24.0.0` for Dart 3.11.3 compatibility.
  - Verified: PHP syntax lint clean across all new/edited PHP files, `flutter analyze` clean on modified Dart files, 18 unit tests passing, `flutter build apk --debug` succeeded.

### 2026-12-05 (night, 5)
- Google sign-in added (Continue with Google + dev test account); phone-number login hidden behind `kPhoneLoginEnabled`.
- Backend: `verify.php` fixed and now stores email/name; migration 006 adds `users.email` and makes `phone` nullable; `/users/me` returns email.
- Settings shows the Google email and signs out of Google on log out.
- Pending: Firebase console steps in 6.2. analyze clean, 16 tests pass, APK builds.
- Removed the "Use test account (dev)" button from sign-in. The backend `RD_TEST_BYPASS_2026` token still exists (remove before launch).

### 2026-12-05 (night, 4)
- **Practice history:** every finished round (including "review missed" rounds, tagged) is saved via `POST /practice/log`.
  The **Practice history** screen (Decks header history icon, deck ⋮ → Practice history, Settings → Study tools) shows
  Sessions / Cards / Accuracy / Day-streak tiles, a 7-day cards chart, and day-grouped sessions with score rings and durations.
  Tap a session to practise again. Deck rows show "Practised 5m ago · 80%" (`decks/list` now returns `sessions`,
  `last_practiced_at`, `last_score`).
- **Topic-wise AI chats:** `solve-doubt` saves each conversation (`ai_chats` / `ai_messages`; a message stores the full prompt and
  a short `display` label). New chats get an AI-generated 2–5 word topic title. Follow-ups send `chat_id` and the server builds
  context from the saved messages. The AI Tutor home has "Recent chats" (top 3), the header has chat history and new chat, and an
  open chat has a topic header (tap to rename). The **AI chats** screen supports search, open, rename and delete.
- Backend: migration 005, endpoints `practice/log`, `practice/history`, `chats/list|messages|rename|delete`.
- Verified live and in preview: 3 logged sessions with summary and stats; chat created ("Study Day Schedule"), continued with context,
  renamed to "OS study plan", reopened from Recent chats. 16 unit tests pass, analyze is clean, APK builds.

### 2026-12-05 (night, 3)
- **Professional bottom navigation** (`widgets/tg_bottom_nav.dart`): custom Telegram-style bar with a soft shadow, an animated
  tinted pill behind the active tab, filled active icons with a bounce, bold active labels, haptic tick, and an unread-notifications
  badge on Decks. `FadeIndexedStack` keeps tabs alive and cross-fades between them (the fade sits outside `TickerMode`, so the
  outgoing tab finishes fading).
- Note for future edits: don't rewrite PRD.md with PowerShell `Get-Content`/`Set-Content` (5.1 mangles UTF-8). Use the edit tool.

### 2026-12-05 (night, 2)
- **Card language** (English / Hinglish / हिंदी) in the deck builder. It defaults to the aspirant profile language and is stored per schedule
  (migration 004 adds `deck_schedules.language` idempotently via information_schema + PREPARE). Applied through
  `cardLanguageInstruction()` in generation. Verified: a Hinglish deck reads naturally.
- **Edit after creating:** schedules (⋮ → Edit schedule) reuse the builder in edit mode with all fields, and the reminder is re-scheduled
  (`POST /schedules/update` does a full edit when `topic` is sent, pause/resume otherwise). Decks: new **Edit deck** screen (⋮ menu, or the pencil in
  the practice header) for title, subject, exam, public, plus tap-to-edit and delete of cards and adding cards.
  New endpoints `POST /decks/update`, `/cards/update`, `/cards/delete` (owner-checked; card_count kept in sync).
- Verified live (API and web preview): schedule edit daily → weekly Sat, hard, English; deck rename; card answer edit.

### 2026-12-05 (night)
- **AI deck builder** (`screens/ai/deck_builder_screen.dart`): topic with profile-based chips, exam, optional pasted material,
  5–30 cards, Easy/Medium/Hard/Mixed, and Once/Daily/Weekly with time, weekday and a "create first deck now" switch. It shows a
  generation dialog, a "Deck ready → Practise now" sheet, and a scheduled-decks list (pause, generate now, delete).
  Reached from the Decks + button ("Generate with AI"), an AI Tutor Flashcards banner, Settings → Study tools, and Notifications.
- **Notifications:** bell with unread badge (Decks and AI Tutor headers), a Notifications page grouped by day (unread highlight,
  tap to practise the linked deck, mark all read), local phone reminders, tap-to-open, plus catch-up generation on app open and resume.
- **Backend:** migration 003, `utils/deckgen.php` (generation with Groq first, Gemini fallback; strict level instructions,
  medium reasoning effort for non-easy decks), endpoints listed in 3.3, CLI cron script.
  Generated decks are titled by topic, with subtitle "Level · date".
- Verified: API end to end (generate → schedule → run-due → notification → next run +1 day). Hard decks now produce GATE-style
  numericals. Web preview of bell, Notifications, builder (weekly options) and the full "Once" generation flow. 13 unit tests pass,
  analyze is clean, APK builds.

### 2026-12-05 (late)
- Push credentials fixed by user. Aspirant profile, personalised AI and Groq flashcards are **live**
  (`/profile/aspirant` returns 200).
- **Practice mode redesign:** stacked-card look. Swipe right = know, left = still learning, with a colour tint and stamp
  while dragging. Round ✗ / undo / ✓ buttons, animated Learning and Known counters, "N left", shuffle, haptics.
  The answer side shows the question for context, and text size adapts to length.
- **Results screen:** animated score ring, Known / Learning / Time tiles, "Review N missed cards" (re-runs only the misses),
  "Practise all again".

### 2026-12-05 (evening)
- **Fixed group chat crashes:** "multiple heroes share the same tag" (each FAB now has a unique `heroTag`, needed because
  `IndexedStack` keeps every tab alive), and "document path must be a non-empty string" (`firestore_id` was `''`; the app
  falls back to the group id and the backend stores NULL).
- **Aspirant profile:** new `aspirant_profiles` table, migration, `GET/POST /api/profile/aspirant`, and a profile screen
  (exam, year, branch, attempt, stage, daily-hours slider, weak and strong subject chips, goal, AI language) with a completeness bar.
  Reached from Settings and the AI Tutor card.
- **Personalised AI Tutor:** the profile is injected into every prompt, along with the last 6 chat turns and the preferred language.
  The Ask home has a greeting, a profile card ("Tuned for you" or "Personalise your tutor"), 4 quick actions (Plan my day, Quiz me,
  Explain, Revision plan) and suggestions based on weak subjects. Each answer has Copy and Make flashcards; the latest answer also has
  Explain simpler, Give an example and Quiz me on this. Errors have a Retry chip, and there's a New chat button.
- **Flashcards:** Groq fallback when Gemini fails, "From topic" mode with subject chips, 10/15/20 count, profile-matched difficulty.
  The AI tabs use `IndexedStack` so "Make flashcards" hands the answer straight to the generator.
- **Animations:** slide-in page transitions with swipe back (Cupertino builder), fade and slide for lists, chat messages and cards,
  pop-in empty-state art, pulsing personalise prompt, animated progress and checkmarks.
- AI text clean-up now also converts LaTeX (`\frac`, `\cap`, Greek letters, `^{}`) into readable Unicode.
- Verified: analyze clean, 8 unit tests, APK builds, web preview (AI home, quick action, follow-ups, Make flashcards hand-off).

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
