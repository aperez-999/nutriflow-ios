# NutriFlow for iPhone

The iPhone app for [NutriFlow](https://nutriflowdev.vercel.app), a fitness and nutrition
tracker that looks at your meals, workouts and sleep together and gives you a call for the day
each morning: push, hold steady, or recover.

It's written in SwiftUI and uses the same account, database and readiness formula as the
website, so anything you log on one shows up on the other.

## What the app does beyond the website

- With Apple Health connected, the morning check-in starts with last night's sleep and your
  heart-rate variability and resting heart rate, compared with your own 30-day average. You
  only add energy and soreness. The check-in also shows what your answers change today:
  training intensity, the carb target and what to focus on for recovery.
- You can scan a barcode to see how a packaged food fits into the rest of your day, or describe
  a meal in a sentence and get an estimate you can adjust before logging.
- Portions can be entered the way the label or the USDA lists them ("1 cup, cooked"), in grams
  or in ounces, and the app suggests an amount that fits what you have left.
- The carb target moves with the day's verdict and says why, for example "HRV 18% under your
  usual. Recovery day: 30 g fewer carbs."
- Weigh-ins can come from the check-in, the Fuel tab or a smart scale through Apple Health.
  After about two weeks the weekly check-in estimates what you burn and suggests a calorie
  target.
- Workouts recorded on an Apple Watch are imported automatically, without duplicates.
- Reminders run on the phone: the morning check-in, an evening reminder on days with nothing
  logged, and a summary of your week on Sundays.

## Tabs

| | |
| --- | --- |
| **Today** | The verdict and readiness ring (tap for why), the check-in, quick actions, today's plan for fuel, training and recovery, how many of the last 7 days you logged and today's log |
| **Fuel** | A food diary by meal, with a summary you swipe between rings and goal − food = remaining, three nutrients of your choice, and an overview with fiber, sugar, sodium and the week. Weight and its timeline at the foot |
| **Coach** | Chat that can see your goals, today's targets and verdict, what you've eaten and what you've told it. It remembers things you mention, like allergies, and builds plans for the Library |
| **Library** | Saved training and meal plans you can log from directly, and an exercise library with front and back muscle maps |
| **Me** | Your photo, rhythm and week card, goals with body details and suggested targets, your coach's notes, and Settings |

## Privacy and security

- Apple Health is read-only, and only what the check-in and workouts need.
- The session token lives in the Keychain. The cache of your data is protected on disk and
  deleted when you sign out. The app keeps no cookies.
- Sign in with email and password or with Google (the system browser sheet with PKCE, no
  Google SDK). A new Google account finishes signing up before anything is created.
- An optional Face ID lock hides the app when you leave it and asks for Face ID when you come back.
- Changing your password signs out every other device, and Settings can sign them out at any
  time. Settings shows whether your email is confirmed and can send the link again.

## Run it on your iPhone (free)

You need a Mac with Xcode. No paid developer account is needed for your own phone.

1. Open `NutriFlowApp.xcodeproj`. Under the target's **Signing & Capabilities**, pick your
   Apple ID as the team (it shows as "Personal Team").
2. Connect your iPhone, choose it as the run destination and press Run (⌘R).
3. On the phone, open Settings → General → VPN & Device Management and trust your developer
   profile.

Apps signed with a free account stop opening after 7 days. Connect the phone and press Run
again; your data is on the server, so nothing is lost.

On a real iPhone the app always talks to the deployed site. In the Simulator, Debug builds talk
to the backend on your Mac (`npm --prefix backend run dev` in the website's repo,
`http://localhost:3000`). Both are set in `Core/AppConfig.swift`.

**Google sign-in** stays hidden until the app has an iOS OAuth client ID. Create one in Google
Cloud for the bundle ID `perezdev.NutriFlowApp`, paste it into `bundledGoogleClientID` in
`Core/AppConfig.swift`, and add it to the server's `GOOGLE_CLIENT_IDS`.

## Tests

- **⌘U in Xcode** runs everything. Unit tests need nothing else. UI tests that create accounts
  skip themselves unless they are pointed at a backend.
- **With a backend**, always on a throwaway database, since the tests create accounts:

  ```bash
  TEST_RUNNER_NUTRIFLOW_API_URL=http://localhost:3001 \
    xcodebuild test -project NutriFlowApp.xcodeproj -scheme NutriFlowApp \
    -destination 'platform=iOS Simulator,name=iPhone 17'
  ```

- **Readiness parity:** `ReadinessParityTests` replays 72 days the website itself scored, so the
  two never disagree. After changing the formula, regenerate the fixtures with the website's
  repo checked out next to this one: `TZ=America/New_York node scripts/readiness-fixtures.mjs`.

## Built with

Apple's frameworks only: SwiftUI with Observation, Swift Charts, HealthKit, VisionKit for
barcodes, LocalAuthentication, AuthenticationServices and UserNotifications. No third-party
packages and no paid services. iOS 17 or later, iPhone, portrait.

## Code layout

```
NutriFlowApp/
  App/            Entry point, the signed-in and signed-out switch, the launch intro
  Core/
    API/          The API client and its endpoints
    Auth/         Session (Keychain), the session store, Google sign-in, the app lock
    Coach/        Conversations and reading the coach's plans
    Health/       Apple Health: signals, samples, workout import
    Library/      Saved plans
    Logs/         Meals, workouts, check-ins, weights, nutrition and portions
    Notifications/ Reminders, and opening the app from one
    Profile/      Suggested targets
    Readiness/    The readiness score, the day summary, fuel targets and advice, weight plans
    Settings/     Appearance (light, dark, device)
    Store/        The on-phone cache of the account's data
  Design/         Colors, type, motion, components, the muscle map
  Features/       One folder per tab or flow: Auth, Onboarding, Today, Fuel, Coach, Library, Me, Scan
  Resources/      Fonts (Big Shoulders and Schibsted Grotesk, SIL Open Font License)
NutriFlowAppTests/    Swift Testing
NutriFlowAppUITests/  XCTest UI tests
scripts/              readiness-fixtures.mjs
```

## Design

The website's system ([DESIGN.md](https://github.com/aperez-999/nutriflow/blob/main/DESIGN.md)):
black ink on paper, color only for the three flows (fuel green, train orange, recover blue), Big
Shoulders for headings and numbers, Schibsted Grotesk for text, 1px borders instead of shadows.
In the app, numbers roll up, bars fill, and haptics confirm what you did. Reduce Motion turns the
movement off.

## Conventions

- Views stay thin: networking lives in `Core/API`, state in `@Observable` stores.
- Everything runs on the main actor by default (Swift 6).
- Secrets never go in `UserDefaults`.
- Screens use the `Design/` tokens and components, and the `Space` scale for spacing.

## Next

- Sign in with Apple, TestFlight and the App Store (these need the paid Apple Developer Program).
- Widgets for the verdict and rhythm on the Home and Lock Screens.
- A Live Activity for the fuel window after a hard session.
- Siri and Shortcuts: "What kind of day is it?"
- An Apple Watch app for the check-in and the verdict.
