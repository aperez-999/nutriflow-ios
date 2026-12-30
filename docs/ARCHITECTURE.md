# Architecture

The app is a client for the [NutriFlow website](https://github.com/aperez-999/nutriflow)'s API. The
server holds the data. The phone keeps a copy so it opens at once, and an outbox so logging works
without a connection.

```
Views (Features)  →  Stores (@Observable)  →  APIClient  →  the website's /api
                          ↕
              DiskCache, outbox, Apple Health
```

## Stores

Everything runs on the main actor by default. The account and its data live in four `@Observable`
stores.

| Store | Holds |
| --- | --- |
| `SessionStore` | Who is signed in. The token is in the Keychain. A 401 from any call ends the session and login says why |
| `TodayStore` | Meals, workouts, check-ins, weigh-ins and the outbox. Today and Fuel read from it, and Train takes its workouts from it |
| `LibraryStore` | Saved plans and the exercise library |
| `CoachStore` | Conversations with the coach |

Views stay thin. Rules that can be worked out from the logs are plain types in `Core`, so they can
be tested without a screen or a server: `WorkoutPlanner` fills in a session, `NextMeal` picks
plates, `Notebook` reads a written workout, `RestAdvice` times a rest, and `Pattern` looks for
habits.

## Opening the app

1. The stores load the last copy from `DiskCache`, so the first screen has data.
2. The account, logs, plans and conversations refresh at the same time in the background.
3. Workouts recorded by a watch are imported from Apple Health.

Coming back to the app reloads the logs when they're more than five minutes old or the day has
changed.

## Logging once, with or without a connection

- Every food and workout is given its own id on the phone before it's sent. The server saves an id
  once, so sending it again returns the entry it already has.
- When there's no connection, or the server is having trouble, the entry goes to the outbox. It
  shows in the day like any other and is sent when the connection returns.
- The outbox is kept in Application Support, because iOS can clear the Caches folder. It survives
  an expired session.
- Editing or deleting an entry that's still waiting changes the one in the outbox.
- An answer that says the entry itself is wrong is final, so it isn't tried again.

## The day's plan

`Readiness` is a Swift port of the website's `shared/readinessScore.js`. The app doesn't show the
score. `DayPlan` uses it, with the check-in, the split and recent workouts, to choose today's
session and how hard it should be.

`ReadinessParityTests` replays 72 days scored by the JavaScript version and fails if any answer
differs. After changing the formula, regenerate them with the website's repository checked out next
to this one, in a folder named `nutriflow`:

```bash
TZ=America/New_York node scripts/readiness-fixtures.mjs
```

## Apple Health

Read only. The app reads sleep, heart rate variability, resting heart rate, active energy, weight
and workouts. Heart numbers are compared with the last 30 days of the same person. An imported
workout carries an id from Health, so it's never added twice.

Debug builds can write sample data for the Simulator, with the `-seedHealth` launch argument.

## Notifications

All local, with no push server. `Reminders` plans the three reminders again whenever something is
logged, so the evening one goes away once the day has an entry. `RestClock` runs the rest between
sets. It stores when the rest ends instead of counting, so it's right after the app has been closed.

## Launch arguments for tests

Debug builds only.

| Argument | |
| --- | --- |
| `-resetSession` | Start signed out, with default settings |
| `-skipIntro`, `-holdIntro` | Skip the launch intro, or keep it on screen |
| `-skipOnboarding` | Go straight to the tabs after signing up |
| `-seedHealth` | Fill Apple Health with sample data |
