# RunTrack

An Android running tracker built with Flutter. It records runs with GPS, keeps
going with the screen locked, and turns each run into splits, best times and a
daily streak. There is no account and no server: runs stay on the phone.

<p>
  <img src="docs/screenshots/home.png" width="19%" alt="Home screen with a 42-day streak and this week's totals">
  <img src="docs/screenshots/run.png" width="19%" alt="A run with its route coloured by pace">
  <img src="docs/screenshots/splits.png" width="19%" alt="Splits for each kilometre and an elevation graph">
  <img src="docs/screenshots/progress.png" width="19%" alt="Monthly goal, monthly distances and streak calendar">
  <img src="docs/screenshots/share-card.png" width="19%" alt="Share card with the route's shape, distance, time and pace">
</p>

*Screenshots use sample data. The routes are made up, and the map background is
left blank.*

## Features

- **Live tracking** of distance, time and pace on a map, including while the
  phone is locked
- **Optional auto-pause** when you stop, and a **live finish time** for a chosen
  distance
- **Run details:** kilometre splits, elevation, estimated calories, and the
  route coloured by pace
- **Best times** for standard and custom distances, with targets and
  predictions. A fast 5 km inside a longer run counts too
- **Streaks** with two rest days a week, a calendar and a monthly goal
- **Share card** showing the route's shape without a map or place names
- **Home screen widget** with the streak and this week's distance
- **Backup and restore** to a file you choose

## How it is built

| Part | Choice |
|---|---|
| App | Flutter and Dart |
| Android side | Kotlin: foreground service, widget, share menu, backup file picker |
| Storage | SQLite (`sqflite`) |
| Location | `geolocator` |
| Maps | `flutter_map` with OpenStreetMap |
| State | `ChangeNotifier` and an `InheritedWidget`, with no state package |

Some of the more interesting parts:

- **Cleaning up GPS** ([run_tracker.dart](lib/tracking/run_tracker.dart)):
  ignores inaccurate, late and jumping points, and small drift while standing
  still.
- **Finding best times** ([best_effort.dart](lib/analysis/best_effort.dart)):
  finds the fastest stretch of a given distance anywhere in a run.
- **Surviving interruptions** ([run_store.dart](lib/history/run_store.dart)):
  points are saved during the run, so an interrupted run can be recovered.
- **A widget that needs no background work**
  ([home_widget.dart](lib/home_widget/home_widget.dart)): the app prepares the
  next 14 days of text in advance.

```
lib/
  tracking/     GPS, the run in progress and the Android service
  analysis/     splits, elevation, calories, pace colours, predictions
  history/      saved runs, streaks and totals
  best/         best times and targets
  backup/       backup file format and restore
  map/ share/ home_widget/ settings/
  screens/ widgets/
test/           unit and widget tests
tool/           makes the screenshots above
```

## Run it

You need Flutter with Dart 3.14.4 or newer, and an Android phone or emulator.

```
flutter pub get
flutter run
```

Checks:

```
flutter analyze
flutter test
```

To make the screenshots again:

```
flutter test tool/screenshots_test.dart
```

A release build needs your own signing key. Put `key.properties`, with
`storeFile`, `storePassword`, `keyAlias` and `keyPassword`, in a folder called
`RunTrack-key` in your home folder, next to the key file. Keep that folder out
of the repository.

## Privacy

- Runs are stored only on the phone, and leave it only when you share a card or
  save a backup.
- Backups hold full routes and are not encrypted.
- Maps are downloaded from OpenStreetMap, so its servers can see which map areas
  are requested.

## Limits

- Android only.
- Calories are estimates, and elevation from phone GPS is rough.
- GPS accuracy has not been measured against other running apps yet.

## Credits

Designed and tested by Vikram.

Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright).
