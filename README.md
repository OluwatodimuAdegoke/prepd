<img src="docs/screenshots/banner.png" alt="Prepd: Today, Calendar, syllabus import, a note made from slides, and the focus timer" width="100%">

# Prepd

**Every class, prepped.** Prepd is a study planner for college students. Snap your syllabus and every exam, quiz and assignment lands on a calendar with reminders. Snap lecture slides and get a study note with tables, formulas, diagrams and flashcards. When it's time to work, a focus timer tracks your sessions.

Built with Flutter and Firebase, with Gemini reading the syllabi and slides on the server.

> Status: in active development. Android is tested on a real device; iOS and web builds come later.

## What it does

| | |
|---|---|
| **Syllabus import** | Choose a PDF or photograph the pages. The server reads it and returns the course, class times, grade weights and every dated item. Anything with a guessed or missing date is flagged for you to check before it's saved. |
| **Calendar and reminders** | Agenda, month and day views. Deadlines are colour-coded by type, and reminders fire before each one (three days and one day ahead by default, or your own times). You can plan focus sessions into free gaps in your day. |
| **Notes from slides** | Snap a lecture's slides and the whole deck goes to Gemini in one request, so ideas that run across slides stay together. Charts become tables, formulas become LaTeX, and every block links back to the slide it came from. You can keep building notes after leaving the page; a notification says when they're ready. |
| **Notes you write** | A block editor for paragraphs, lists, callouts, tables, math, code and diagrams, with undo and redo. |
| **Flashcards** | Cards come with each note, and a review session shows the slide each card came from. |
| **Focus timer** | Flip-clock timer with 25/50/90-minute or custom lengths. Flip the phone face down to start; picking it up counts as a pick-up. An alarm sounds when time's up, even with the screen off. |
| **Terms and courses** | Organise courses by term, switch between past and upcoming terms, and see what's due across all of them. |

<p>
  <img src="docs/screenshots/courses.png" width="24%" alt="Courses list">
  <img src="docs/screenshots/course.png" width="24%" alt="A course's deadlines">
  <img src="docs/screenshots/syllabus-review.png" width="24%" alt="Reviewing what was read from a syllabus">
  <img src="docs/screenshots/flashcards.png" width="24%" alt="Flashcard review">
</p>

## How it's built

```
app/
├── lib/
│   ├── models/      Notes, blocks, slides, terms, courses, deadlines, focus sessions
│   ├── providers/   Riverpod state: library, planner, focus timer, background note jobs
│   ├── data/        Firestore repositories (sync per signed-in user)
│   ├── services/    Uploads, syllabus reader, note generation, reminders, flip detection
│   ├── screens/     One folder per area: today, calendar, courses, note, study, setup…
│   └── widgets/     Shared UI: navigation shell, cards, note blocks
├── functions/       Cloud Functions (Node 22)
│   ├── lib/gemini.js         The one place that talks to Gemini
│   ├── lib/syllabus.js       Syllabus schema, prompt and validation
│   ├── lib/slides_gemini.js  Slides → note in one request
│   └── index.js              startGeneration, runGeneration, readSyllabus
└── test/            Widget and unit tests
```

**App:** Flutter, Riverpod 3, go_router, flutter_local_notifications, sensors_plus, image_picker and file_picker.

**Backend:** Firebase Auth (Google sign-in), Cloud Firestore, Cloud Storage and Cloud Functions.

**AI:** Google Gemini through `@google/genai`, using structured JSON output.

### Design decisions worth a look

- **The model's output is never trusted as-is.** Every reply is shaped by a JSON schema and then checked again on the server (`cleanSyllabus`, `toBlock`). Impossible dates, unknown item types, end times before start times and malformed diagram edges are dropped or flagged rather than saved.
- **One request per document.** A syllabus or a whole slide deck is read in a single call; a deck is split only when the photos exceed the inline size limit. This keeps context across slides and keeps the app inside the free daily quota.
- **Resilient model choice.** The model list is configurable with fallbacks. If every named model is retired, the server lists the models the key can use and picks the newest stable Flash-Lite on its own.
- **Fair use.** Syllabus reads are rate-limited per user per day in a Firestore transaction, and a read that fails because the AI is busy is refunded.
- **Private by default.** Uploaded syllabus files live under the user's own Storage path, can only be created by that user, are capped at 10 MB, and are deleted as soon as they've been read.
- **Long work outlives the screen.** Note generation runs in an app-wide job runner, so leaving the page doesn't cancel it and the result arrives as a notification.
- **Dates are handled as dates.** Calendar maths uses day arithmetic rather than `Duration(days:)`, which drifts across daylight-saving changes.

## Tests

```bash
cd app && flutter test                 # 75 widget and unit tests
cd app/functions && npm test           # 16 server tests (schema, validation, model fallback)
```

The app tests drive whole flows: signing in, importing a syllabus and saving the course, generating a note and choosing what to keep, editing blocks with undo, and the focus timer.

## Running it

You need Flutter 3.44+, Node 22, the Firebase CLI and a Firebase project of your own. The project's Firebase config isn't in the repo.

```bash
cd app
flutter pub get
flutterfire configure                  # writes lib/firebase_options.dart and android/app/google-services.json (git-ignored)
firebase deploy                        # Firestore and Storage rules, Cloud Functions
firebase functions:secrets:set GEMINI_API_KEY
flutter run
```

Signed out, or with no server, the app runs on built-in sample data.

## Background

Prepd grew out of two earlier projects of mine. One is [College-Planner](https://github.com/OluwatodimuAdegoke/College-Planner), a 2024 React Native planner where everything was typed in by hand. The other is Slide-to-Notes, a slides-to-notes app. Prepd rebuilds both ideas in Flutter, and syllabus import removes the manual entry that held the first one back.
