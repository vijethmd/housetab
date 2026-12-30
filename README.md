# HouseTab

Track what you spend and what your house spends. There's an app for Android and
a website for iPhones, [housetab.web.app](https://housetab.web.app), and people
using either can share a house.

- Make an account, then create a house or join one with its six-character code.
- Add an expense. It goes to the house too unless you switch that off.
- See the week, month or year: the total, who paid, and where it went. Share it as a PDF.
- Works offline and catches up when you're back online.

## The online database

It's already set up on Firebase's free plan, with the data stored in Mumbai. You
can see it in the
[Firebase console](https://console.firebase.google.com/project/housetab-83b926).

After you edit `firestore.rules`, which decides who can see what, upload it with:

```bash
node tool/setup_firebase.mjs
```

That's also the command that set everything up, so it's safe to run again. If
your Firebase sign-in has expired, run `firebase login --reauth` first.

To use a Firebase project of your own instead, delete `.firebaserc` and run the
same command. It makes a new one.

## Put it on a phone

**Android.** On the phone, open the
[latest release](https://github.com/vijethmd/housetab/releases/latest), download
`HouseTab.apk` and open it. The first time, Android asks you to allow installs
from your browser. It needs Android 7 or newer.

To build the file yourself:

```bash
flutter build apk --release
```

It's saved as `build/app/outputs/flutter-apk/app-release.apk`. Build updates on
the same computer each time. Phones refuse an update built on a different one
until the old app is removed.

**iPhone.** Open [housetab.web.app](https://housetab.web.app) in Safari, tap Share,
then *Add to Home Screen*. If you can't see Share, tap ••• first. Then open
HouseTab from the new icon and sign in there. It looks and works like an app,
also without a signal.

After you change something, put the new version of the website online with:

```bash
firebase deploy --only hosting
```

People see it the second time they open HouseTab.

**iPhone, as a real app.** This takes more work, and only installs it on your own
phone. Install Xcode from the App Store and open it once so it finishes setting
up. You don't need CocoaPods. Open `ios/Runner.xcworkspace`, pick your Apple
account as the team under *Signing & Capabilities*, plug in the phone and run:

```bash
flutter run --release
```

With a free Apple account the app stops opening after 7 days, until you install
it again. To put it on housemates' iPhones you need Apple's paid developer
program, which includes TestFlight.

## Try changes without touching real data

A plain `flutter run` uses the real database. This runs a throwaway one on your
computer instead, which is empty each time it starts.

```bash
firebase emulators:start --project demo-housetab --only auth,firestore
```

In another terminal, start the app in an Android emulator or iPhone simulator, or
add `-d chrome` to see the website:

```bash
flutter run --dart-define=LOCAL=true
```

To see it with a full year of spending, create a house in the app, then add two
housemates using its invite code:

```bash
npm install --prefix firestore_tests
```

```bash
node firestore_tests/housemates.mjs ABC234
```

## Run the tests

```bash
flutter test
```

The access rules have their own tests. Stop the throwaway database first:

```bash
npm test --prefix firestore_tests
```

## Before you publish to the app stores

- **Google Play** needs your own signing key. The release build uses a test key
  for now: see `android/app/build.gradle.kts`.
- **Apple** requires a way to delete your account inside the app. That isn't
  built yet.

## Good to know

- One house per person at a time, up to 20 people.
- An iPhone signs people out of a website they haven't opened in Safari for a
  week. HouseTab on the Home Screen stays signed in.
- The website works on computers too, but only while they're online.
- Changing the currency changes the symbol. Amounts aren't converted.
- PDF reports can't show names written in scripts such as Hindi or Kannada yet.
  The app itself can.
