# NutriFlow for iPhone

The NutriFlow app: the same account, data and daily verdict as the website, built natively in
SwiftUI. [PLAN.md](PLAN.md) has the phases and what makes the app different.

- **Runs on** every iPhone with iOS 17 or later (iPhone XS / XR, 2018, and newer), portrait.
- **Built with** Apple's frameworks only: no third-party packages, no paid services.
- **Talks to** the website's API (`/api` on the Express backend).

## Run it

Requirements: a Mac with Xcode 27 (free). No Apple Developer Program membership is needed to
run in the Simulator or on your own iPhone.

1. Start the website's backend in the `nutriflow` folder: `npm --prefix backend run dev`
   (API on `http://localhost:3000`).
2. Open `NutriFlowApp.xcodeproj`, pick an iPhone simulator and press Run (⌘R).

Barcode scanning needs a real iPhone (the Simulator has no camera); there, the app offers to
type the number instead, which runs the same lookup.

In the Simulator, Debug builds talk to your Mac's backend at `http://localhost:3000`. On a real
iPhone (and in Release builds) the app talks to the deployed site, `https://nutriflowdev.vercel.app`
(`AppConfig` in `Core/AppConfig.swift`), so the website's latest backend must be deployed.

## Test it

- **In Xcode:** ⌘U runs everything. The unit tests need nothing else. The UI tests that create
  accounts skip themselves unless they are given a backend.
- **Full run with the account UI test**, against a backend on a throwaway database (never the
  real one, since the test creates accounts):

  ```bash
  TEST_RUNNER_NUTRIFLOW_API_URL=http://localhost:3001 \
    xcodebuild test -project NutriFlowApp.xcodeproj -scheme NutriFlowApp \
    -destination 'platform=iOS Simulator,name=iPhone 17'
  ```

- **Readiness parity:** the readiness score is ported from the website's
  `shared/readinessScore.js`, and `ReadinessParityTests` replays 72 scenarios the website itself
  scored. After changing the formula on either side, regenerate the fixtures (with the website
  checked out next to this repo) and port the change:

  ```bash
  TZ=America/New_York node scripts/readiness-fixtures.mjs
  ```

## Code layout

```
NutriFlowApp/
├── App/           # Entry point and the signed-in / signed-out switch
├── Core/
│   ├── API/       # APIClient, errors, and the endpoints: auth, logs, search, coach, library
│   ├── Auth/      # Session (Keychain), the session store, the remembered account
│   ├── Coach/     # Conversations, the coach's quick actions, and reading its plans
│   ├── Library/   # Saved plans
│   ├── Logs/      # Meals, workouts, check-ins, day keys, nutrition and portions, usual foods
│   ├── Readiness/ # Readiness, the day summary, fuel targets and advice, how a food fits the day
│   ├── Settings/  # Appearance and the check-in reminder (kept on the phone)
│   └── Store/     # The on-phone cache of the account's data
├── Design/        # Colors (Assets.xcassets), type, motion, components, controls, sheets
├── Features/      # One folder per tab or flow: Auth, Today, Fuel, Coach, Library, Me, Scan
└── Resources/     # Fonts (Big Shoulders, Schibsted Grotesk; SIL Open Font License)
NutriFlowAppTests/     # Swift Testing: API, session, readiness parity, Today, food, fuel, coach
NutriFlowAppUITests/   # XCTest UI tests: sign-in, a first day, barcode to log, Fuel, coach to Library
scripts/               # readiness-fixtures.mjs
```

## Design

Same system as the website's `DESIGN.md`: black-ink-on-paper chrome, color only for the three
flows (fuel green, train orange, recover blue), Big Shoulders for headings and numbers,
Schibsted Grotesk for text, 1px borders instead of shadows. Colors live in the asset catalog
with light and dark values. In the app, motion goes a little further: numbers roll up, bars
fill, buttons respond to touch, and haptics confirm sign-in, choices and errors. Reduce Motion
turns the movement off.

## Conventions

- Views stay thin: networking lives in `Core/API`, state in stores (`@Observable`).
- Everything runs on the main actor by default (Swift 6); only test doubles opt out.
- Secrets never go in `UserDefaults`: the session token is in the Keychain. The cache of the
  account's data (Caches folder, file protection on) is deleted when the account signs out.
- New screens use the `Design/` components and tokens rather than raw colors or system fonts.
