# Yang 💞

Flutter Android app for five two-player online mini-games: Memory, XO, Hangman, Mastermind, and Connect 4.

## Free-tier architecture

- Firebase Authentication (Anonymous) is used only for player identity.
- Cloudflare Workers handles room creation, joining, game turns, and validation.
- Cloudflare D1 stores room state and private game secrets.
- Cloudinary stores Memory images using the configured unsigned upload preset.
- GitHub Actions builds the Android APK.

No Firebase Cloud Functions or Firestore database is used by the app. Free services have usage quotas and are not unlimited; check each provider's current limits before publishing to many players.

## Firebase setup

- Firebase project: `yang-5bf53`
- Android package: `com.yanggames.yang`
- Keep `android/app/google-services.json` in the repository.
- Enable **Anonymous** sign-in in Firebase Authentication.
- Do not enable billing or deploy Firebase Cloud Functions.

## Cloudflare setup

1. Create a D1 database named `yang-rooms`.
2. For a new database, run `backend/worker/schema.sql` in the D1 console. For the existing Yang database, run `backend/worker/migrations/0002_add_ludo_battleship_dots_boxes.sql` once to expand the allowed game types without deleting existing rooms.
3. In `backend/worker/wrangler.toml`, replace the database ID placeholder with the database ID from Cloudflare.
4. Deploy `backend/worker/src/index.js` as a Worker named `yang`, with a D1 binding named `DB` pointing to `yang-rooms`.
5. Copy the deployed Worker URL into `workerBaseUrl` in `lib/main.dart`.

The Worker verifies Firebase ID tokens against Google's published Firebase signing keys. It does not trust a UID supplied by the app. Private Memory decks, Hangman words, and Mastermind codes remain server-side in D1.

## Cloudinary setup

The app uses the unsigned upload preset configured in `lib/main.dart`. Memory images are uploaded when the room is created; only secure Cloudinary URLs are stored in the room.

## Build

After the Worker URL is configured and Firebase's Android configuration is present, run **Build Yang App** from GitHub Actions. Download the `Yang-APK` artifact from the completed workflow run.


The Arabic **ارسم وخمّن** game uses a built-in Arabic word bank; existing D1 databases must also run `backend/worker/migrations/0003_add_arabic_draw_guess.sql` before deploying the updated Worker.
