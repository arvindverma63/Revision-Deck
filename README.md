# RevisionDeck

> Build your deck. Find your squad.

A Flutter + PHP app for Indian competitive exam aspirants to create AI-powered flashcard decks and find nearby study partners.

## Quick Start

### 1. Backend (PHP + XAMPP)

```bash
# 1. Start XAMPP → Apache + MySQL
# 2. Place backend/ in C:/xampp/htdocs/revisiondeck-backend/
# 3. Run schema.sql in phpMyAdmin (create database: revisiondeck first)

cd backend
composer install
cp .env.example .env   # fill in your keys
```

Test: `http://localhost/revisiondeck-backend/health`

### 2. Flutter App

```bash
cd flutter_app
flutter pub get

# Connect Firebase (generates firebase_options.dart)
flutterfire configure

# Run on emulator
flutter run
```

## Project Structure

```
revisiondeck/
├── backend/          PHP REST API (XAMPP)
│   ├── api/          Endpoints: auth, decks, cards, match, groups, ai
│   ├── config/       DB + Firebase connections
│   ├── middleware/   Firebase token verification
│   └── utils/        JSON response helpers
├── flutter_app/      Flutter (Android)
│   └── lib/
│       ├── screens/  UI screens per module
│       ├── services/ API, Auth, Chat (Firestore)
│       ├── models/   User, Deck, Group
│       └── widgets/  FlashcardWidget, StreakWidget
└── schema.sql        MySQL schema
```

## API Keys Needed

| Key | Where to get |
|-----|-------------|
| `GEMINI_API_KEY` | https://aistudio.google.com → Get API Key |
| `GROQ_API_KEY` | https://console.groq.com → API Keys |
| Firebase credentials | https://console.firebase.google.com |

## Modules

- **RevisionDeck** — Flashcard create/practice + AI generator (Gemini)
- **Peer Matching** — Auto-suggest top 5 study partners by exam/city/vibe
- **Study Groups** — Max 5 members, real-time chat (Firestore), daily check-in
- **AI Doubt Solver** — Ask any question (Groq Llama 3.1)
