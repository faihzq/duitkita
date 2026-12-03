# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Run app (debug). secrets.json (git-ignored) holds {"PLACES_API_KEY": "..."}
# for Makan's "Fill from Google Maps"; without the flag that button is hidden.
flutter run --dart-define-from-file=secrets.json

# Build release AAB — this is what Google Play accepts (not an APK)
flutter build appbundle --release --obfuscate --split-debug-info=build/debug-info --dart-define-from-file=secrets.json

# Build release APK (split per ABI, obfuscated) — sideloading / direct install only
flutter build apk --release --split-per-abi --shrink --obfuscate --split-debug-info=build/debug-info --dart-define-from-file=secrets.json

# Lint
flutter analyze

# Tests
flutter test
flutter test test/widget_test.dart  # single file
# Screen tests (test/screens/) use testScreen() from test/helpers/text_stress.dart,
# not testWidgets: each runs as written, then on a 360×640 phone at 1.3× and 2.0×
# system font, so any text overflow fails. Use scrollIntoView() before tapping or
# expecting anything that large text may push below the fold.

# Security rules tests (Firestore + Storage emulators; needs Java + firebase CLI)
cd rules_tests && npm install && npm run emulate

# End-to-end on the Android emulator against the local Firebase emulators
# (never the real project; USE_EMULATORS is ignored in release builds).
# Screenshots land in build/screenshots/.
firebase emulators:start --only auth,firestore,functions,storage --project duitkita-8451b
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/invite_flow_test.dart --dart-define=USE_EMULATORS=true -d emulator-5554
# Or play with the app by hand against the emulators:
flutter run --dart-define=USE_EMULATORS=true -d emulator-5554
```

## Architecture

### State Management — Riverpod
All state is managed via `flutter_riverpod`. Patterns used:
- `StreamProvider.family` for Firestore real-time streams (groups, payments, members, debts)
- `StateNotifierProvider` for auth state (`authControllerProvider` → `AuthController` extends `StateNotifier<AuthState>`)
- `ConsumerWidget` / `ConsumerStatefulWidget` throughout — no `StatelessWidget`/`StatefulWidget` except in entry files

No Bloc, no GoRouter. Navigation is plain `Navigator.push/pop`. Any future work referencing "Bloc + GoRouter" should instead use the existing Riverpod + Navigator pattern.

### Routing
`MaterialApp(home: AuthWrapper())` — no named routes.

`AuthWrapper` (`lib/core/auth_wrapper.dart`) handles the cold-start auth race: it watches `authStateProvider` but also checks `FirebaseAuth.instance.currentUser` as a synchronous fallback, preventing a flash to LoginScreen on re-launch. Wrap in `KeyedSubtree(key: ValueKey(uid))` ensures widget tree fully rebuilds on auth change.

Main app shell is `MainNavigation` (`lib/screens/main_navigation.dart`) — an `IndexedStack` with 4 tabs: Home, Groups, Debts, and an optional JDT tab (shown only when `showJdtMatches` is `true` in the user's profile).

### Firebase Services (`lib/services/`)
Each domain has its own service class + Riverpod providers at the bottom of the same file:
- `AuthService` — Firebase Auth, Google Sign-In
- `GroupService` — groups collection, subcollection `members`
- `PaymentService` — payments subcollection under groups; handles auto-approve logic and `batchVerifyPayments`
- `DebtService` — peer-to-peer debts (top-level `debts` collection)
- `MakanService` — places to eat; one top-level `makan_spots` list shared by every signed-in user (the app is used by one family). Anyone adds/edits; only `addedBy` deletes. Hours logic is pure, in `lib/features/makan/makan_hours.dart`
- `NotificationService` — FCM push + local notifications. Devices are registered per user in `users/{uid}.fcmTokens`; the legacy `fcmToken` field is still written and read for older versions
- `UpdateService` — in-app update checks

### Firestore Structure
```
groups/{groupId}
  members/{userId}          ← subcollection
  payments/{paymentId}      ← subcollection

debts/{debtId}              ← top-level, peer-to-peer

users/{userId}              ← profiles — readable by their owner only
public_profiles/{userId}    ← name/username/photo, mirrored by the
                              mirrorPublicProfile function; anyone signed in reads
```

`ProfileService.getUserProfile(uid)` reads `users` for the signed-in user and `public_profiles` for anyone else, so other people's email and phone are never available on the client. Email lookup goes through the `findUserByEmail` callable.

Membership is by invitation: nobody is written into a group's `memberIds` or a trip's `travellerIds` by someone else. Admins / organisers add the uid to `invitedIds` with details in `invites.{uid}` (`PendingInvite`); the invitee accepts on Home (`PendingInvitesCard`), which moves them in — for groups together with their own non-admin member row — or declines. `firestore.rules` enforces it; only the creator can change `createdBy`, and only to an existing member.

Payment status flow: `pending` → `confirmed` / `rejected`.

Auto-approve is a per-group flag `autoApprovePayments` on `GroupModel`. When `true`, payments submitted via `AddPaymentScreen` are created as `confirmed` immediately. The flag is resolved from the already-watched `groupAsync` in `build()` — do not use `ref.read(groupStreamProvider(...)).valueOrNull` inside an async callback, as the stream may not have emitted yet.

`updateMemberStats` in `GroupService` accepts a `count` parameter (default 1) to correctly handle multi-month payment submissions. Stats are updated at submission time only — `confirmAllPendingPayments` and `batchVerifyPayments` intentionally skip stats to avoid double-counting. That client increment is only optimistic: the `reconcileStatsOn*` Cloud Functions (`functions/member_stats.js`) recompute `totalPaid`/`paymentCount` from the payments themselves after every payment write or stats edit, and the rules only let members *raise* their own stats.

### Theming (`lib/config/app_theme.dart`)
Material 3. Primary: `#6A1B9A` (purple). Accent: `#00BFA5` (teal). Section accent colors: Groups=purple, Debts=blue `#1565C0`, Bills=orange `#E65100`, JDT=red/gold. Always use `AppTheme` constants rather than inline colors.

### Models (`lib/models/`)
Plain Dart classes with `fromMap(Map, id)` / `toMap()`. Key models: `GroupModel`, `GroupMember`, `PaymentModel`, `DebtModel`, `UserProfile`.

### Pending Redesign
`docs/design/duitkita_redesign/` (and `docs/design/home_focus/`) contain JSX + HTML design references for a full app redesign. Implementation has not started. New screens go in `lib/features/<feature>/` using Riverpod + Navigator (not Bloc/GoRouter despite what the design docs may imply).
