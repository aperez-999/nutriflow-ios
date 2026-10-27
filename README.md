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

Debug builds talk to `http://localhost:3000`, so use the Simulator for them (on a phone,
"localhost" is the phone). Release builds talk to the deployed site: set
`AppConfig.productionURL` in `Core/AppConfig.swift` to the Vercel URL.

## Test it

- **In Xcode:** ⌘U runs everything. The unit tests need nothing else. The account UI test
  skips itself unless it is given a backend.
- **Full run with the account UI test**, against a backend on a throwaway database (never the
  real one, since the test creates accounts):

  ```bash
  TEST_RUNNER_NUTRIFLOW_API_URL=http://localhost:3001 \
    xcodebuild test -project NutriFlowApp.xcodeproj -scheme NutriFlowApp \
    -destination 'platform=iOS Simulator,name=iPhone 17'
  ```

## Code layout

```
NutriFlowApp/
├── App/           # Entry point and the signed-in / signed-out switch
├── Core/
│   ├── API/       # APIClient, errors, endpoints and their models
│   └── Auth/      # Session (Keychain), the session store, the remembered account
├── Design/        # Colors (Assets.xcassets), type, motion and shared components
├── Features/      # One folder per area: Auth, Today, ...
└── Resources/     # Fonts (Big Shoulders, Schibsted Grotesk; SIL Open Font License)
NutriFlowAppTests/     # Swift Testing: API, errors, session (Support/ has the stub server)
NutriFlowAppUITests/   # XCTest UI tests: welcome, and sign up → sign out → log in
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
- Secrets never go in `UserDefaults`: the session token is in the Keychain.
- New screens use the `Design/` components and tokens rather than raw colors or system fonts.
