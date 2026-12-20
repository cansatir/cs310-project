# SpendWise — CS310 Group 2

SpendWise tracks monthly spending by category. Sign in with Firebase, choose
a currency and record expenses on this device. Dashboard and Summary both
use the signed-in user's expense list.

## Run on Android

Use Flutter **3.47.6 stable** with Dart **3.13.5**. Install Android Studio,
an Android SDK including Platform 34 for FlutterFire, the platform requested
by Flutter, and a running Android emulator. Check the toolchain with
`flutter doctor -v`.

```bash
git clone https://github.com/cansatir/cs310-project.git
cd cs310-project
flutter pub get
flutter devices
flutter run -d <android-device-id>
```

Use the device ID printed by Flutter. With one emulator attached, use
`flutter run`. The Android application ID is `com.example.expense_tracker`.
The Firebase client configuration in `lib/firebase_options.dart` and
`android/app/google-services.json` points to the team's Firebase project.
Email/Password must be enabled in Firebase Authentication. Internet access
is needed for account operations. No service account, admin key, separate
API server or Firestore database is needed.

## Walkthrough

1. Register with a name, email and matching passwords of at least eight
   characters, or sign in with an existing test account. Do not commit
   credentials. Firebase restores the signed-in session on restart.
2. In Settings, choose USD, TRY or EUR before creating expenses. Currency
   changes are locked while records exist to avoid relabeling amounts.
3. Add an expense with title, positive amount, category and date. Notes are
   optional. Confirm the save and check the monthly total and category bars.
4. Use the card menu or swipe right to edit. Swipe left or use Delete to
   confirm removal. Failed writes preserve the last saved data. Use Retry
   if the expense list cannot be read.
5. Restart on the same device to check persistence. Use the sign-out icon
   in Settings and switch accounts to verify isolation.

## Data and architecture

- `FirebaseAuthService` maps Firebase sessions to `AuthUser`. `SessionProvider`
  and `AuthGate` control access. A UID change resets navigation, expense
  state and currency, including open forms and dialogs.
- `Expense` stores an ID, title, amount, date, category and optional note.
  `LocalExpenseRepository` reads and writes JSON in SharedPreferences per
  UID. Invalid records surface a read error without overwriting the data.
  The old unowned Step 2 list is never assigned to a signed-in account.
- `ExpenseProvider` publishes changes after persistence succeeds.
  `MonthlySummary` derives totals and category breakdowns from that list.
  Dashboard and Summary each have their own month selector.
  `SummaryPreferences` restores the last selected Summary month per UID
  on this device. Changing it leaves the Dashboard month unchanged.
- `CurrencyPreferences` persists currency per UID. `AppearanceProvider`
  stores a device-wide system, light or dark theme.
- Expense records stay on the device. Signing in on a different installation
  does not download prior expenses. Clearing app data removes local records.

## Verification

```bash
flutter analyze
flutter test
```

Widget tests use a fake authentication stream and local test data. They
cover account switching, sign-out, navigation, invalid storage, retry,
failed deletion, form validation, monthly totals and small phone layouts.
Verify live Firebase sign-up and session restore separately on a device.

## Assets

- Local SpendWise mark: `assets/images/spendwise_mark.png`.
- Roboto Mono Medium: bundled under `assets/fonts/` with its license.
- Settings chart illustration: [Twemoji](https://github.com/twitter/twemoji),
  © Twitter, Inc. and contributors, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/),
  loaded from a version-pinned jsDelivr URL.
