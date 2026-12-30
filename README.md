# NutriFlow for iPhone

The iPhone app for [NutriFlow](https://nutriflowdev.vercel.app), a fitness and nutrition tracker
that keeps your meals, workouts and sleep in one place and plans the day from them.

It's a native SwiftUI app that shares its account, database and API with the
[NutriFlow website](https://github.com/aperez-999/nutriflow), so anything you log on one shows up
on the other.

<p>
  <img src="docs/images/today.png" width="24%" alt="Today: the date, today's push session, the next step, a dinner made of foods eaten before, and the day's fuel">
  <img src="docs/images/fuel.png" width="24%" alt="Fuel: 1,138 calories left, protein, carbs and fat against their targets, and what dinner has room for">
  <img src="docs/images/workout.png" width="24%" alt="A live push day: last time's weights filled in, one set ticked off and the rest timer counting down">
  <img src="docs/images/coach.png" width="24%" alt="Coach: four questions to start with, picked from the day's plan and what's left to eat">
</p>

<sub>Screenshots use a demo account with four weeks of sample data.</sub>

## The idea

Most trackers stop at the numbers. NutriFlow uses them to say what to do next: which session to
train today, and what to eat for the next meal.

How it works:

- The morning check-in is two taps: how you feel, and how long you have to train. It answers with
  today's session, picked from your split, what you trained last and anything that's sore.
- Food and workouts are logged the way you'd say them. "Two eggs, toast and a coffee" becomes three
  foods with amounts, and "Bench 135 x 8, 8, 6" becomes three sets compared with last time.
- Up next suggests plates for your next meal from foods you've eaten before, sized to what's left
  of the day.

## Features

| | |
| --- | --- |
| **Today** | The day's session, one button for the next step, Up next, and where food, training and recovery stand |
| **Fuel** | A food diary by meal, targets for calories and nutrients, a month calendar, saved meals, and your weight over time with what you burn worked out from it |
| **Coach** | A chat that can see your logs and goals. It remembers what you tell it and builds training and meal plans |
| **Train** | A workout notebook you write or speak, live sessions set by set, the muscles you've worked this week, saved plans, and an exercise library with muscle maps and moving form figures |
| **Profile** | Your body, goals and coaching style, the days you've logged, last week in numbers, and patterns in your logs |

**Food**

- Search the USDA database, scan a barcode, photograph a meal or a nutrition label, say it, or
  type the numbers yourself.
- Enter amounts in grams, ounces, cups or servings. Weigh food raw or cooked and the app converts
  to whichever the entry counts.
- Estimates from a sentence or a photo can be checked and changed before they're logged.

**Training**

- A live session starts with the last one like it, weights included, plus an exercise or two you
  haven't done lately.
- The rest timer suits the lift and the reps, remembers your changes for each exercise, and sends
  a notification when the rest is over.
- Calories come from published MET values, or from your watch when it recorded the workout.

**On the phone**

- With Apple Health connected, sleep fills in your check-in, and workouts and weigh-ins import
  themselves.
- Meals, workouts and check-ins can be logged with no signal. They're sent when you're back online.
- Reminders for the morning check-in, for days with nothing logged, and for the week on Sundays.
- Light and dark mode, themes, and layouts that hold up at the largest text sizes.

## Privacy and security

- No ads, no analytics and no tracking, and no third-party packages.
- Apple Health is read only, and only the types you allow.
- The session token is kept in the Keychain. Cached data is protected on disk and removed when
  you sign out.
- Sign in with email and password, with optional two-step codes by email. An optional Face ID
  lock covers the app whenever you leave it.
- You can download your data or delete your account from Settings.

The full privacy policy and terms are in the app, under Settings.

## Built with

- **App:** Swift 6, SwiftUI with Observation, Swift Charts, HealthKit, VisionKit, Speech,
  UserNotifications, LocalAuthentication. Apple's frameworks only.
- **Backend:** the website's Express and MongoDB API, documented in its
  [API reference](https://github.com/aperez-999/nutriflow/blob/main/docs/API.md). The coach and
  the food estimates run there.
- **Runs on:** iPhone with iOS 17 or later.

## Run it

You need a Mac with Xcode 27. A free Apple ID is enough to run it on your own iPhone.

1. Open `NutriFlowApp.xcodeproj`. Under the app target's **Signing & Capabilities**, choose your
   own team and change the bundle identifier to one of your own.
2. Choose your iPhone and press Run.
3. The first time, trust your developer profile on the phone under Settings, General,
   VPN & Device Management.

With a free account, iOS stops opening the app after 7 days. Run it again from Xcode without
deleting it first, and everything on the phone stays.

**Which server it uses**

| Build | Server |
| --- | --- |
| iPhone, and any release build | `https://nutriflowdev.vercel.app` |
| Debug in the Simulator | `http://localhost:3000`, the website's backend running on your Mac |
| `NUTRIFLOW_API_URL` set in the scheme | That address |

**Google sign-in** is built but hidden until there's an iOS OAuth client ID. Put yours in
`Core/AppConfig.swift` and add it to the server's `GOOGLE_CLIENT_IDS`.

## Tests

Press ⌘U in Xcode. Unit tests need nothing else. Most screen tests create accounts, so they skip
themselves unless you point them at a backend. Use one with a throwaway database:

```bash
TEST_RUNNER_NUTRIFLOW_API_URL=http://localhost:3001 \
  xcodebuild test -project NutriFlowApp.xcodeproj -scheme NutriFlowApp \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

GitHub Actions builds the app, runs the unit tests and compares the readiness formula with the
website's on every push and pull request.

The screen tests cover the main flows from sign-up to a finished workout. One of them walks the
main screens at the largest text size and runs Apple's accessibility audit on each.

## Repository layout

```
NutriFlowApp/
  App/                Entry point, the tabs, the launch intro
  Core/               Everything that isn't a screen: API, sign-in, logs, Health, reminders
  Design/             Colors, type, spacing, motion and shared components
  Features/           One folder per tab or flow
  Resources/          Fonts and their licenses
NutriFlowAppTests/    Unit tests (Swift Testing)
NutriFlowAppUITests/  Screen tests (XCTest)
scripts/              Generates the fixtures that check the app's formula against the website's
```

## More

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the app is put together, and how it logs
  offline without duplicates
- [DESIGN.md](DESIGN.md): the design system every screen follows

## Good to know

- Calories, portions and targets are estimates, and none of it is medical advice.
- The App Store, TestFlight and Sign in with Apple need the paid Apple Developer Program, so the
  app isn't published yet.
