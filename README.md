# Weight & Watt

<img src="docs/mostly-water.jpg" width="440" alt="A giant salted pretzel on a red bathroom scale. The dial says +4 LB, MOSTLY WATER.">

[![CI](https://github.com/Moranetz/weight-and-watt/actions/workflows/ci.yml/badge.svg)](https://github.com/Moranetz/weight-and-watt/actions/workflows/ci.yml)

Most calculators guess what you burn from your height, age and how active you say you are. This iPhone app uses your own week: what you ate, and which way the scale went. Eat 2,000 calories a day while losing 0.7 pounds, and you burned about 2,350.

People forget food. If you leave out the same 300 calories every day, the app's answer comes out 300 too low. Your log is low by the same amount, so the gap between eating and burning is still right, and the gap is what decides your weight. Forgetting only on weekends is worse, because the error moves.

A salty dinner can add pounds overnight. When the scale jumps further than your food can explain, the dial says MOSTLY WATER and a pretzel lands on it. The math follows a trend for the same reason. It also shows no number until eight days have a weigh-in, and goes blank again when you stop logging. The early weeks are its weak spot: the trend starts at your first weigh-in and lags behind a real change.

It reads both from Apple Health, and there's no server or account.

<p>
  <img src="docs/dashboard.png" width="300" alt="The main screen: a red bathroom scale with a pretzel on it reading +2.3 LB, MOSTLY WATER, and 677 calories left today">
  <img src="docs/maintenance.png" width="300" alt="The weight trend, food against the target for 30 days, and a card saying you burn 2,157 kcal in a day">
</p>

Both screenshots are the app running in the iOS Simulator on its built-in demo data.

## The number

Over a week, the calories you ate either went into body mass or were burned, so:

```
maintenance = average kcal eaten per day − (trend weight change in lb × 3500) ÷ 7
```

Eat 2,000 kcal a day while the trend falls 0.7 lb in a week, and 350 kcal a day came out of body mass. Maintenance is 2,350.

The rules behind the number are in [`WeightAndWatt/Core/Trend.swift`](WeightAndWatt/Core/Trend.swift):

- The weight side is a trend. Days without a weigh-in are filled with a straight line between the weigh-ins on either side, then the series is exponentially smoothed. Four pounds of water overnight moves a 7-day trend by one.
- The week is anchored on your latest weigh-in and pairs it with the seven days of food before it. Today's half-logged calories stay out of the average, so the number does not sag every morning and climb back by dinner.
- It says nothing until there are 8 days with a weigh-in. After that it goes quiet again if the latest weigh-in is more than a week old, if fewer than 4 of the last 8 days have one, or if fewer than 5 of the 7 days have calories logged. The screen says what it is waiting on.
- The estimate uses your full history. The 7d, 30d and 90d buttons change the charts only.

The water call is in [`Core/ScaleReading.swift`](WeightAndWatt/Core/ScaleReading.swift). It compares your latest weigh-in with the one before, up to three days apart. A pound is about 3,500 kcal, so if the food you logged beyond what you burn explains less than half the change, it calls the change mostly water. Under a pound either way it says there is no real change.

Math is done in pounds and kcal. Kilograms and kilojoules are converted at the screen edge, in [`Core/Units.swift`](WeightAndWatt/Core/Units.swift).

## Run it

Built and tested with Xcode 26.6. The app targets iOS 17.

```sh
git clone https://github.com/Moranetz/weight-and-watt.git
cd weight-and-watt
open WeightAndWatt.xcodeproj
```

Pick the `WeightAndWatt` scheme and an iPhone simulator, then run. The app starts in demo mode with 90 days of generated data, so no Health access is needed to look around.

To run on a phone against your own Health data, set your development team and a bundle ID prefix you own in `project.yml`, then regenerate the project with [XcodeGen](https://github.com/yonaskolb/XcodeGen): `xcodegen generate`. `project.yml` is the source of truth for the Xcode project. Regenerate after adding or moving files.

## How it is verified

```sh
swift test
```

This runs 60 tests and needs no simulator. `Package.swift` exposes the Foundation-only `WeightAndWatt/Core` folder as a package for this purpose. The same test files also run inside the app's unit-test target (`Cmd-U` in Xcode).

The tests cover:

- the maintenance formula against hand-worked cases, including the 3,500 kcal per pound constant
- too few weigh-ins, stale weigh-ins, gaps, and missing calorie days
- a partially logged current day
- the day-cutoff bucketing (a 1:30am snack counts toward the previous day when the cutoff is 4am), including daylight-saving days
- when a jump on the scale is called water, food, or nothing
- kg and kJ round trips

CI runs `swift test` and builds the app, widget and test bundle for the simulator on every push. The runner image is pinned to `macos-26`.

Not covered by tests: anything that talks to HealthKit, and the SwiftUI views. The rules for where an entry is timestamped and which span a delete covers are tested as pure functions. The HealthKit calls that use them are not.

## Layout

```
WeightAndWatt/Core/        maintenance math, day bucketing, units, demo data. Foundation only.
WeightAndWatt/Health/      HealthKit reads and writes
WeightAndWatt/Dashboard/   main screen, entry sheets, history
WeightAndWatt/Settings/    settings, CSV export, weigh-in reminder
WeightAndWattWidget/       home-screen widget
WeightAndWattWatch/        watchOS target
WeightAndWattTests/        tests, run by both swift test and Xcode
scripts/                   App Store Connect registration and a pre-upload check
```

## Known gaps

- The watchOS app reads a file from an App Group container. App Groups do not sync between phone and watch, so the watch never receives data. It needs WatchConnectivity.
- A day of water still moves the number, because the trend only softens it. Four pounds overnight can lower the estimate by about 500 kcal until it drains. The card says so that day, and the days after look normal to it.
- The widget's two quick-add buttons are in kcal, even if you use kJ.
- Vacation mode shows a badge and hides the protein warning. It does not freeze the maintenance number.
- The trend is seeded with your first weigh-in, so in the second and third week of use the estimate lags a real change in weight and sits closer to your intake than it should.
- Health lets an app delete only what it wrote. If another app logged a day's food, you can raise that day's total here and cannot lower it.
- Quick-add from the widget in demo mode does not show until the app is relaunched.
