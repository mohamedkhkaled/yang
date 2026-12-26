# Yang 💞

Flutter app for two-player online mini-games using Firebase Anonymous Authentication, Cloud Firestore, and callable Cloud Functions.

Games: Memory, XO, Hangman, Mastermind, Connect 4.

## Firebase project setup

- Android package: `com.yanggames.yang`.
- Keep `google-services.json` at `android/app/google-services.json`.
- Enable **Anonymous** under Firebase Authentication.
- Create the Cloud Firestore database.
- Firebase project configuration is in `firebase.json`; select the matching Firebase project before deployment.

## Security model

- Mobile clients may read a room only when their authenticated UID is in its `players` map.
- Clients cannot create, update, or delete room documents directly.
- Room creation, joining, and game moves use callable Cloud Functions.
- Hidden game material (Memory deck, Hangman word, Mastermind code) is stored in `rooms/{roomId}/private/server`, which clients cannot read.
- Do not publish the Firestore rules independently of the callable Functions: the current client expects room writes to be server-mediated.

## Deploy backend

From a trusted machine with Firebase CLI installed and authenticated, select the Firebase project that owns this app, then deploy the Functions and Firestore rules together:

```bash
firebase use --add
firebase deploy --only functions,firestore:rules
```

Cloud Functions deployment may require the Firebase project to use the Blaze billing plan. Review Firebase billing and quotas before deployment.

## Build Android APK

Run **Build Yang App** manually from GitHub Actions after backend deployment and Firebase configuration are verified. The workflow compiles the Functions TypeScript and then analyzes/builds the Flutter Android app.
