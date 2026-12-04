# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

"App Thuê Thợ" is a Flutter app for hiring repair technicians. It is a single Flutter app with two roles, **customer** and **provider** (the technician, also stored as role `tho`). UI strings and code comments are in Vietnamese, so keep new user-facing text in Vietnamese.

It is backed by Firebase (project `appthuetho`) and a Node.js/Express backend that lives **outside this repo** at `C:\Users\Admin\backend_appthuetho`. That backend has its own CLAUDE.md, tests and `HUONG_DAN_BUOC_1_THANH_TOAN.md`, and it is the contract the app must follow.

Two other backend folders are not the real backend:
- `backend-appthuetho/` in this repo is an obsolete stub (port 3000, in-memory data). Don't use it.
- `Documents\backend-appthuetho` is an older copy that has no vision or payments routes. Ignore it too.

## Commands

```bash
flutter pub get
flutter run                          # main entry: lib/main.dart (both roles)
# optional config read by lib/config/app_config.dart: API_BASE_URL, USE_FIREBASE_EMULATOR,
# FIREBASE_EMULATOR_HOST, SUPPORT_HOTLINE, SUPPORT_EMAIL (no payment-gateway keys live in the app)
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:5000/api --dart-define=SUPPORT_HOTLINE=...
flutter run --dart-define-from-file=config/dart_defines.json
flutter analyze                      # lints: package:flutter_lints/flutter.yaml
flutter test                         # all tests in test/
flutter test test/login_screen_test.dart          # single file
flutter test --plain-name "App Thuê Thợ khởi động"  # single test by name
flutter build apk
dart run flutter_launcher_icons      # regenerate icons from assets/images/icon.png

# Backend (port 5000; needs .env + serviceAccountKey.json in that folder)
cd /c/Users/Admin/backend_appthuetho && npm install && npm start
npm test                             # node:test suite with an in-memory fake Firestore
firebase deploy --only firestore:rules   # run in the backend folder: its firebase.json uses its own firestore.rules
```

All three Flutter tests currently fail in `setUpAll`/startup because `Firebase.initializeApp` has no mock in the test environment.

## Architecture

**Startup (`lib/main.dart`)**:
- Locks the app to portrait and replaces `ErrorWidget` with an on-screen red error dump.
- Initializes Firebase and registers the FCM background handler (top-level, `@pragma('vm:entry-point')`).
- Runs `ApiService.init()` and `NotificationService.init()`.
- Preloads the CSV knowledge base (`CsvKnowledgeBase.loadData()`, `RagService.seedCsvToFirestore()`).
- Wraps the app in a `MultiProvider`.

**Routing**: named routes (as string literals) are defined in `main.dart`. `SplashScreen` reads `users/{uid}.role` from Firestore and goes to `/provider-home` (`ProviderMainScreen`) or `/customer-home` (`CustomerMainScreen`). Everything below those shells uses `Navigator.push` directly.

**State**: uses `provider` with `ChangeNotifier` controllers (`AuthController`, `CustomerController`, `ProviderController`, `CartProvider`), all registered globally in `main.dart`. `get` is a dependency, but `Provider` is the pattern actually in use.

**Layers**:
- `lib/views/{auth,customer,provider}/`: screens split by role. Feature subfolders:
  - `diagnostics/`: symptom → diagnosis → estimate approval, with checklist and estimate screens on the provider side.
  - `sop/`: photo capture and signature pad for job completion.
  - `warranty/`, `tier/`, and `assets/` (customer home appliances).
- `lib/services/`: reads go straight to Firestore, but only for docs the user belongs to (`jobs` rules allow only `customerId`/`technicianId` == uid). Jobs inviting a technician come from `GET /api/jobs/pending` (`JobService.fetchPendingJobs` / `watchPendingJobs`, 20 s polling), never from a `status in pending` Firestore query. Writes that touch money or status go through the backend (see below). The deployed rules are `firestore.rules` and `storage.rules` in the **backend** folder, statically checked by its `tests/rulesStatic.test.js`. The copies in this repo (`firestore.rules`, `firestore.rules.txt`, `storage.rules`) are stale. Change the backend's copy when you add collections.
- `lib/models/`, `lib/utils/formatters.dart`, `lib/config/app_config.dart` (`--dart-define` values). The theme is set inline in `main.dart`; there is no shared widget or theme module.

**Backend access (`lib/services/api_service.dart`)**: `ApiService.baseUrl` can be changed at runtime.
- Default: `http://10.0.2.2:5000/api` on Android (the emulator's address for the host machine), `http://localhost:5000/api` elsewhere.
- Users can override it from `views/server_settings_screen.dart`. The value is saved in SharedPreferences. Real devices need this, for example with a LAN IP or ngrok URL.
- `SocketService` derives its socket URL from `baseUrl`. Image and video uploads (`utils/*_upload_helper.dart`) also go through `baseUrl`.
- Errors are wrapped in `ApiException(statusCode, message)`. Callers branch on the code: 402 = not enough wallet balance, 409 = conflict or anti-fraud block.

## App ↔ backend contract

Money and status fields are server-write-only in the rules, so the client never writes them. The only client write on `jobs` is a technician adding themselves to `rejectedBy`.

**Job status** (`lib/models/job_status.dart` mirrors the backend's `src/modules/orders/orderStatus.js`):
- `jobs.status` holds uppercase canonical values: `PENDING → ACCEPTED → EN_ROUTE → ARRIVED_INSPECTING → (QUOTED_WAITING_APPROVAL) → IN_PROGRESS → COMPLETED_PENDING_CONFIRM → CLOSED`, plus `CANCELLED` and `DISPUTED`. The backend also writes a lowercase `legacyStatus`.
- Older docs may still hold lowercase values (`pending`, `completed`, ...).
  - Compare through `JobStatus.normalize()`, `isClosed()` and the other helpers.
  - Query with `whereIn: JobStatus.pendingValues` or `JobStatus.closedValues`.
  - Lowercase `'pending'`/`'in_progress'` checks elsewhere in `lib/` belong to tickets and warranty, not jobs.
- Every transition is a backend endpoint, wrapped in `JobService`. Each returns an `ActionResult` (`ok`, `code`, `message`, `data`, `blockedByFraud`). The endpoints, all under `jobs/:id/`:
  - `accept`, `en-route`;
  - `check-in`: a GPS gate, default ≤100 m; the body includes `accuracy` and `isMocked`;
  - `start`: fixed-price jobs only;
  - `checklist`, `estimate`, `estimate/decision`: diagnostic jobs;
  - `complete {warrantyDays}`, `cancel`, `dispute`.
- `PUT jobs/:id/status` is only a legacy alias.
- Technicians run the flow in `views/provider/job_progress_screen.dart`.

**Acceptance (OTP/QR)**:
- `complete` moves the job to `COMPLETED_PENDING_CONFIRM` and issues a 6-digit HOTP code in `job_otps/{jobId}`.
- The customer sees the code in `views/shared/completion_code_screen.dart` (`GET jobs/:id/completion-code`), as digits and as a QR (`ATT-OTP:<jobId>:<code>`).
- The technician types or scans it in `views/provider/completion_otp_screen.dart` (`POST jobs/:id/confirm-otp`, using `mobile_scanner`).
  - A correct code closes the job, releases escrow and starts the warranty.
  - Repeated wrong codes lock it: 423 `OTP_LOCKED`.
- With no dispute, the job closes on its own after the backend's `autoReleaseHours`.
- The customer signature (`jobs/:id/sop/acceptance`) is only supplementary evidence.

**Payments**:
- Payment is chosen when the job is created (`POST jobs {paymentMethod: 'WALLET' | 'CASH'}`), or for diagnostic jobs at `estimate/decision`.
  - `WALLET` holds the money in escrow.
  - `CASH`: the customer pays the technician in person, and the commission comes out of the technician's bond.
- Closing the job (OTP, auto-release or admin) settles everything. The backend writes these to the job: `escrow.customerHeld`, `escrowStatus` (`HELD`/`FROZEN`/`RELEASED`...), `cashPortion`, `walletPayout`, `commissionAmount`.
- The escrow flow never sets `paymentStatus`. The UI derives payment state from the fields above and treats `CLOSED` as paid (`order_tracking_screen.dart` `_paymentBadge`).
- The legacy `payments/intent` and `payments/:jobId/cash/{claim,confirm}` endpoints still exist in the backend, but the app no longer uses them.
- The backend signs gateway links only for wallet top-ups (`payments/topups`, used by `views/wallet/topup_screen.dart`). The app holds no gateway keys.

**Wallet**:
- Balances change only through the backend (escrow module plus ledger). Clients may not change `users.balance` or `totalWithdrawn`.
- Withdrawals (provider only), through `WalletService`:
  - request: `POST wallet/withdrawals {amount, bank: {bankName, accountNumber, accountHolder}, note?}`;
  - history: `GET wallet/withdrawals`;
  - admin review: `/api/admin/withdrawals`.

**Technician directory and loyalty** (backend `src/services/loyaltyService.js`, `src/routes/technicians.js`):
- `GET technicians/featured`, `technicians/mine` (customer only), `technicians/:id`, `technicians/loyalty-policy`. They return only public profile fields. The app wraps them in `TechnicianDirectoryService`; `featured` falls back to a Firestore read of approved technicians when the backend is unreachable.
- The level (`none` / `regular` = thợ cũ / `loyal` = thợ thân thiết) is computed server-side from the customer's CLOSED jobs in the window. A dispute or a rating of 2★ or lower blocks it. Policy numbers live in `settings/loyalty`.
- Rebooking: `POST jobs {preferredTechnicianId}`. The server validates the relationship, then invites only that technician (`matchingRound: 0`) for `preferredWindowSeconds`. The scheduler opens round 1 when that window expires or the technician adds themselves to `rejectedBy`.
- The server writes `jobs.loyalty {level, completedJobs, commissionDiscount, minWarrantyDays}` at creation. `commissionDiscount` is applied in `calculateCommission`, and `complete` raises `warrantyDays` to `minWarrantyDays`.
- UI: `views/customer/technicians/` (home sections, directory, profile, policy). The provider job card shows a "Khách cũ chọn riêng bạn" banner.

**AI Vision**: `vision/assistant`, `vision/appliance-diagnosis`, `vision/nameplate` and `vision/nameplate/attach`. Gemini runs only on the server. `services/ai_service_updated.dart` falls back to the bundled CSV (`assets/knowledge_base_thue_tho.csv`) for customer chat when the backend is unreachable.

**Notifications**:
- The backend (`notifyService.js`) always writes `notifications/{uid}/items` first, then sends the FCM push. The app never writes notifications itself, to avoid duplicates.
- `services/notification_service.dart` saves the FCM token to `users/{uid}.fcmToken`. It shows a local popup for foreground pushes.
- Tapping a notification that carries a `jobId` opens `/order-tracking` through `appNavigatorKey`.
  - A tap that cold-starts the app is held until `CustomerMainScreen`/`ProviderMainScreen` call `NotificationService.handlePendingTap()`. Opening it earlier would let the splash's `pushReplacement` cover it.

## Secrets

`android/app/google-services.json` is tracked in git. The old Gemini key in `lib/api_keys.dart` was removed from the working tree, but it is still in git history and must be revoked. The backend's service-account JSON (`backend-appthuetho/appthuetho-firebase-adminsdk-*.json`) is ignored through the `.gitignore` pattern `*-firebase-adminsdk-*.json`. Do not add more secrets to tracked files.
