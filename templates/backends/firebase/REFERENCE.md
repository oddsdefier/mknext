# Firebase reference for Next.js

## Official primary sources

Verify current signatures against these official pages before writing code:

- [Web modular SDK setup](https://firebase.google.com/docs/web/setup)
- [Firebase Admin SDK setup](https://firebase.google.com/docs/admin/setup)
- [Server session cookies with Auth Admin](https://firebase.google.com/docs/auth/admin/manage-cookies)
- [Cloud Firestore quickstart](https://firebase.google.com/docs/firestore/quickstart)
- [Cloud Firestore Security Rules](https://firebase.google.com/docs/firestore/security/get-started)
- [Cloud Storage Security Rules](https://firebase.google.com/docs/storage/security/get-started)
- [Local Emulator Suite](https://firebase.google.com/docs/emulator-suite)
- [Firebase App Hosting for Next.js](https://firebase.google.com/docs/app-hosting/get-started)

## Free tier notes

- The Spark no-cost plan includes Authentication, Cloud Firestore, Hosting, and Local Emulator Suite.
- Cloud Functions and some Storage buckets may require the Blaze pay-as-you-go plan with free monthly quotas. Keep Next.js server logic inside Next.js Route Handlers and Server Actions to stay on Spark and Vercel.

## Environment contract

```env
# Public Firebase web app configuration, enforced by Security Rules
NEXT_PUBLIC_FIREBASE_API_KEY=replace_me
NEXT_PUBLIC_FIREBASE_AUTH_DOMAIN=your-project.firebaseapp.com
NEXT_PUBLIC_FIREBASE_PROJECT_ID=your-project
NEXT_PUBLIC_FIREBASE_STORAGE_BUCKET=your-project.firebasestorage.app
NEXT_PUBLIC_FIREBASE_MESSAGING_SENDER_ID=replace_me
NEXT_PUBLIC_FIREBASE_APP_ID=replace_me

# Server-only Admin SDK credentials. Never prefix with NEXT_PUBLIC_.
FIREBASE_PROJECT_ID=your-project
FIREBASE_CLIENT_EMAIL=firebase-adminsdk@your-project.iam.gserviceaccount.com
FIREBASE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\nREPLACE_ME\n-----END PRIVATE KEY-----\n"

# Optional local emulator wiring
NEXT_PUBLIC_USE_FIREBASE_EMULATOR=false
# FIRESTORE_EMULATOR_HOST=127.0.0.1:8080
# FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
```

- `NEXT_PUBLIC_FIREBASE_API_KEY` is a public Firebase project identifier that `mknext audit` permits. Keep `FIREBASE_PRIVATE_KEY`, `FIREBASE_CLIENT_EMAIL`, and downloaded `*firebase-adminsdk*.json` files server-only and untracked.
- Unescape newline characters in `FIREBASE_PRIVATE_KEY` with `key.replace(/\\n/g, '\n')` inside `lib/env.server.ts`.

## Security and architecture rules

### Modular imports and singletons

- Use tree-shakable modular imports from `firebase/app`, `firebase/auth`, `firebase/firestore`, `firebase-admin/app`, `firebase-admin/auth`, and `firebase-admin/firestore`. Do not use the deprecated compat SDK.
- Guard app initialization with `getApps().length === 0 ? initializeApp(...) : getApp()` so Next.js Fast Refresh reuses the existing instance.
- Import `server-only` on line 1 of `lib/firebase/admin.ts` and `lib/env.server.ts`. The `anti-slop/no-server-import-in-client` rule blocks `firebase-admin` imports in `'use client'` files.

### Authentication verification

- Never trust a client-supplied `uid` or unverified ID token in Server Actions or Route Handlers.
- Exchange client ID tokens for `HttpOnly`, `Secure`, `SameSite=Lax` session cookies with `adminAuth.createSessionCookie(...)`. Verify every privileged server request with `adminAuth.verifySessionCookie(sessionCookie, true)` so revoked sessions fail.

### Deny-by-default Security Rules

- Start `firestore.rules` and `storage.rules` with a deny-all rule. Open only paths that check `request.auth != null`, document ownership such as `request.auth.uid == userId`, field types, and payload size limits.
- `firebase-admin` bypasses Security Rules. Run authorization checks before every `adminDb` read or write.

### Local Emulator Suite

- Run `pnpm exec firebase emulators:start` locally instead of writing to production Firestore during development or tests.
- When `FIRESTORE_EMULATOR_HOST` and `FIREBASE_AUTH_EMULATOR_HOST` are set, `firebase-admin` connects to the local emulators without production service-account keys.
