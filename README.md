# TripSync — Group Travel Planner

Trip details get buried in the group chat. TripSync keeps a group's trip, itinerary, votes, and shared expenses in one place.

## Run

### Versions

| Tool | Version |
|---|---|
| Flutter | 3.47.4 (stable channel) |
| Dart | 3.13.3 (`pubspec.yaml`: `sdk: ^3.13.3`) |
| Xcode | 27.0 (macOS only) |

Check yours with `flutter --version`. A newer stable 3.x Flutter is fine as long as it ships Dart 3.13.3 or later.

### Target platform

**iOS only** (iPhone, iOS 15.0 or later). The app can't run on Android, web, or macOS. You need a Mac with Xcode to run it. iOS plugins come through Swift Package Manager.

### Setup (once)

```bash
flutter doctor          # Flutter and Xcode should both have a green check
flutter pub get
```

### Run on the iOS Simulator

1. Add a simulator if you don't have one: in Device Hub, click the plus sign to add an iPhone model.
2. In VS Code, open `lib/main.dart`, use "flutter: select device" to pick the simulator in the device selector, then **Run → Run Without Debugging** (`⌃F5`). From a terminal, `flutter run` does the same.

The first build takes a few minutes. Saving a file hot-reloads the app; in a terminal run, press `r` for hot reload, `R` for hot restart, and `q` to quit.

### Run on a physical iPhone

No paid Apple Developer account needed; a free Apple ID works.

**On the iPhone (once):**

1. Connect it to the Mac with a cable, unlock it, and tap **Trust This Computer**.
2. Turn on **Settings → Privacy & Security → Developer Mode** (at the bottom). The iPhone restarts; confirm **Turn On** after it boots.

**In Xcode (once):**

3. Sign in: **Xcode → Settings… (⌘,) → Accounts → + → Apple ID**.
4. Open the project from the repo root: `open ios/Runner.xcworkspace`.
5. In the left sidebar click the blue **Runner**, then the **Signing & Capabilities** tab on the right panel.
6. Check **Automatically manage signing** and pick your **Team**, e.g. "Your Name (Personal Team)".
7. If Xcode shows **Failed Registering Bundle Identifier**, the bundle identifier is taken (`com.example.finalProject` is). Change **Bundle Identifier** to anything unique, e.g. `com.<yourname>.tripsync` (letters, digits, dots, and hyphens only). The "No profiles ... were found" error under it clears too.

**Run:**

8. In VS Code, open `lib/main.dart`, pick the iPhone in the device selector, then **Run → Run Without Debugging** (`⌃F5`). If the iPhone isn't listed, run **Developer: Reload Window** and check again. From a terminal: `flutter devices` to find its id, then `flutter run`.
9. macOS asks for the **login keychain** password so `codesign` can use your new signing certificate. This is your **Mac login password** (the one you unlock the Mac with), not your Apple ID password. Click **Allow**; it may ask a few times during the build.
10. The app installs but won't open until you trust yourself as a developer: on the iPhone, **Settings → General → VPN & Device Management → Developer App → Apple Development: <your Apple ID> → Trust**. Then open the app, or run it again from VS Code.

**Good to know:**

- **Don't commit `ios/Runner.xcodeproj/project.pbxproj`** after these steps. It now holds your Team ID and your bundle identifier, which would break signing for everyone else. Each person does steps 3–7 on their own Mac.
- With a free Apple ID the app **expires after 7 days**. Run it again from VS Code to reinstall; you don't need to trust it again.
- If the keychain never accepts your Mac password, the keychain password is out of sync (e.g. you changed your Mac password once). Try your old Mac password first. If that fails: **Keychain Access → Settings → Reset Default Keychains**, then click **Try Again** in Signing & Capabilities.

To check the 10-second sync, run the app on two devices (a simulator and an iPhone, or two simulators), sign in to the same trip on both, and make a change on one.

### Test and analyze

```bash
flutter test
dart analyze   # `flutter analyze` crashes when the project path has non-ASCII characters
```

Tests use in-memory repositories, so they don't need a device or Firebase. Each feature's tests are in `test/features/<feature>/`; the AI-generated tests are in `test/ai_test.dart`. GitHub Actions (`.github/workflows/tests.yml`) runs `flutter analyze` and `flutter test` on every push and pull request.

## Structure (MVVM)

```
lib/
  main.dart                 # entry point, picks the repository implementation
  app.dart                  # MaterialApp, theme, provides AuthService + every repository
  routes.dart               # all route names + route table
  models/                   # plain data classes (fields only)
  data/                     # shared Model layer
    auth_service.dart               # sign in / register / sign out + current user
    firebase_auth_service.dart      # real version (Firebase Auth), used by the app
    in_memory_auth_service.dart     # in-memory version, used by tests
    repositories.dart               # every repository in one object (Firestore or in-memory)
    trip_repository.dart            # trips: create / join / look up / watch
    firestore_trip_repository.dart  # real version, used by the app
    in_memory_trip_repository.dart  # in-memory version, used by tests
  features/<feature>/       # auth, trips, itinerary, voting, expenses
    views/                  # screens (View)
    view_models/            # ChangeNotifier per screen (ViewModel)
    data/                   # this feature's repository, if it needs one (Model)
```

**The rule for each layer:**

- **View** (`views/`): builds widgets from ViewModel state and forwards taps to it. No data loading or business logic. Create the ViewModel with `ChangeNotifierProvider` and read it with `context.watch<XViewModel>()`.
- **ViewModel** (`view_models/`): a `ChangeNotifier` that loads data from repositories, holds the screen's state, handles user actions, and calls `notifyListeners()`. No widgets or `BuildContext`, so it can be unit tested without a UI.
- **Model** (`models/`, `data/`, `features/<feature>/data/`): data classes plus repositories that read and write it. Each repository is an interface with two versions: `firestore_<x>_repository.dart` used by the app and `in_memory_<x>_repository.dart` used by tests. All of them are registered in `data/repositories.dart` and provided in `app.dart`.

**Conventions:**

- The signed-in user comes from `AuthService.currentUser`; ViewModels get `AuthService` passed in instead of hardcoding user ids.
- Trip-scoped screens get the trip id as the route argument:
  `Navigator.pushNamed(context, Routes.itinerary, arguments: tripId)`.
  The exception is Suggest Change, which needs the item too:
  `arguments: SuggestChangeArgs(tripId: tripId, itemId: item.id)`.
- Routing uses Flutter's built-in named routes. The sign-in check lives in `app.dart` (`_route`).
- Money is stored as integer cents (`Expense.amountInCents`), not `double`.

## Firebase

The app is connected to the **CS4530FinalProject** Firebase project (iOS only). `main.dart` initializes Firebase and uses the Firestore repositories. Tests build `TripSyncApp` with in-memory repositories, so they never touch the database.

**Firestore layout:**

```
trips/{tripId}                        name, destination, startDate, endDate (Timestamp),
                                      inviteCode, organizerId, memberIds, createdAt
trips/{tripId}/expenses/{expenseId}   description, amountInCents, paidBy, paidByName,
                                      createdAt
trips/{tripId}/polls/{pollId}         question, options, votes {userId: option},
                                      createdBy, createdAt
trips/{tripId}/itinerary/{itemId}     title, time (Timestamp), meetingPoint,
                                      category (e.g. "food"), createdAt
trips/{tripId}/changeRequests/{id}    itemId, proposedBy, proposedByName,
                                      status ("pending" | "approved" | "declined"),
                                      proposedTitle?, proposedTime?,
                                      proposedMeetingPoint?, proposedCategory?,
                                      originalTitle, originalTime,
                                      originalMeetingPoint, originalCategory,
                                      note?, createdAt, updatedAt
                                      # proposed* left out = unchanged; original* is
                                      # the item when suggested, for "old → new"
inviteCodes/{code}                    tripId    # lets a non-member turn a code into a trip id
```

**Roles:** `organizerId` is the trip's organizer; `memberIds` is everyone in the trip, organizer included. Check a role with `trip.roleOf(currentUserId)`, which returns `TripRole.organizer`, `TripRole.member`, or `null` if the user isn't in the trip.

**Sign in:** the app uses Firebase Auth (email + password). Accounts show up in the Firebase console under **Authentication → Users**, and each user's id there is what goes in `memberIds` / `organizerId`. A trip added by hand in the console also needs a doc in `inviteCodes` (the code as the ID, with a `tripId` field), otherwise no one can join it with the code.

Firestore stays in test mode (open to anyone) until **Feb 1, 2027**, which is after the Dec 14 deadline. We're not writing security rules: the brief doesn't require them, and roles are enforced in the app. If test mode expires, every read and write is denied. To extend it, change the date in Firebase Console → Firestore Database → Rules, then **Publish**.

**10-second sync (NFR):** "Each saved change must appear on every other trip member's device within 10 seconds." Every screen listens for live updates (`snapshots()` → `Stream`) instead of loading once (`get()`), so a change shows up on other devices as soon as Firestore syncs it. To keep reads low, each ViewModel starts its listener once (never in `build()`), cancels it in `dispose()`, and listens only to its own trip's data (e.g. `trips/{tripId}/expenses`).

**Testing with sign in:**
- `TripSyncApp()` and `InMemoryAuthService()` start signed in as `AuthService.testUser` (`u1`), so the app opens on My Trips and ViewModels get a user.
- `InMemoryAuthService.signedOut()` starts signed out, e.g. `TripSyncApp(auth: InMemoryAuthService.signedOut())`. The test user's password is `InMemoryAuthService.testPassword`; `signInAsTestUser(tester)` in `test/test_helpers.dart` fills in the form.
- Signed out, every screen except Sign In and Register shows Sign In instead (`Routes.public` in `routes.dart`).
- To seed data, pass your own in-memory repositories, e.g. `TripSyncApp(repositories: Repositories(expenses: seededRepo))`. Firestore repositories are tested with `FakeFirebaseFirestore`.

## Features and owners

Each member owned their features end to end: screen, ViewModel, repository, and the database reads and writes behind it.

| Member | Stories | Folders |
|---|---|---|
| Rose | 1 Account access, 2 Create and invite, 3 Join a trip, 6 Reopen the plan (My Trips) + backend setup | `features/auth/`, `features/trips/`, `data/` |
| Marina | 4 Suggest a change, 5 Manage the itinerary | `features/itinerary/` |
| Ella | 7 Choose an activity, 8 Track expenses | `features/voting/`, `features/expenses/` |

### Rose · Accounts, trips, backend

**Story 1 · Account access.** *Purpose:* only signed-in travelers can see their trips.
- Register with email + password, sign in, sign out, with loading and error states (wrong password, email already used). Signed-out users can't reach trip screens.

**Story 2 · Create and invite.** *Purpose:* an organizer starts a trip and shares one code instead of adding people manually.
- Form for trip name, destination, start and end dates (name required, end date not before start). On save, it shows the generated invite code (e.g. `RME27A`) with a copy button. The creator becomes the organizer.

**Story 3 · Join a trip.** *Purpose:* invited friends get into the group's plan with just the code.
- Enter a code, then join and land in the trip. An unknown code shows an error. Joining twice is harmless.

**Story 6 · Reopen the plan (My Trips).** *Purpose:* next morning, a member finds their trip again without scrolling the group chat.
- List of the user's trips. Tapping one opens the trip overview, with buttons to Itinerary, Polls, and Expenses.

**Backend setup.** Firebase project, `FirestoreTripRepository` with roles, and the shared `Repositories` object that provides every repository to the app.

### Marina · Itinerary and suggestions

**Story 5 · Manage the itinerary.** *Purpose:* the organizer keeps one agreed plan everyone follows.
- Everyone sees the itinerary: items with title, time, and place (e.g. "Colosseum · 9 AM · North gate"). The organizer can add, edit, and delete items and approve or decline suggestions. Approve updates the item and marks the request approved in one operation; Decline only marks it declined.

**Story 4 · Suggest a change.** *Purpose:* members propose fixes (a better meeting point) without editing the plan themselves.
- A member picks an item, enters the proposed value, and sees it as "Pending". The official itinerary keeps the old value until the organizer approves. Example: Ben suggests North gate, everyone still sees South gate, and after Approve everyone sees North gate. Each suggestion shows pending / approved / declined.

### Ella · Polls and expenses

**Story 7 · Choose an activity.** *Purpose:* the group sees which activity people prefer, not 40 chat messages.
- The organizer posts a poll with options (e.g. Vatican Museums, Cooking class). Members vote for one option (one vote each, can change it) and see the counts. The organizer can edit a poll: change the question, rename options (votes kept), remove options (their votes deleted), and add options.

**Story 8 · Track expenses.** *Purpose:* everyone can see who paid for what.
- Add an expense with description and amount (amount > 0, description required), shown in a list like "Tickets · €48 · Paid by Ben". The payer can tap their own expense to edit it. Amounts are integer cents. No splitting or who-owes-whom (not in the FR).
