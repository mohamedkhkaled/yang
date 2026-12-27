# Yang 💞

Flutter Android app for nine two-player online mini-games: Memory, XO, Hangman, Mastermind, Connect 4, Ludo, Battleship, Dots & Boxes, and Arabic Draw & Guess.

## Free-tier architecture

- Firebase Anonymous Authentication provides player identity.
- Cloudflare Workers handles rooms, turns, and server-side game validation.
- Cloudflare D1 stores room state and private game secrets.
- Cloudinary stores images selected for Memory.
- GitHub Actions builds the Android APK.

Free services have usage quotas and are not unlimited.

## Firebase

- Firebase project: `yang-5bf53`
- Android package: `com.yanggames.yang`
- Keep `android/app/google-services.json` in the repository.
- Enable Anonymous sign-in in Firebase Authentication.

## Cloudflare

- Worker: `yang`
- D1 database: `yang-rooms`
- D1 binding: `DB`
- Worker source: `backend/worker/src/index.js`

For a brand-new database, run `backend/worker/schema.sql` once.

For the existing database that started with the original five-game schema, run these migrations in order, once each:
1. `backend/worker/migrations/0002_add_ludo_battleship_dots_boxes.sql`
2. `backend/worker/migrations/0003_add_arabic_draw_guess.sql`

The current Worker verifies Firebase ID tokens against Google's published signing keys. Private game secrets are stored in D1 and are not returned to other players.

## Cloudinary

Memory images are uploaded using the unsigned upload preset configured in `lib/main.dart`. The Worker accepts secure Cloudinary image URLs only.

## Build

After confirming Firebase, Cloudinary, the D1 schema, and the Worker deployment, run **Build Yang App** from GitHub Actions on the `main` branch. Download the `Yang-APK` artifact from the successful workflow run.
