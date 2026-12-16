# Chickenville

Chickenville is a Flutter idle game for Android.

## Run locally

Install Flutter stable and an Android SDK, then run:

```sh
flutter pub get
flutter run
```

## Build a release APK

Create an upload keystore outside this project (for example,
`$HOME/.android/egg-empire-upload.jks`) and copy
`android/key.properties.example` to `android/key.properties`. Fill in the
keystore alias, passwords, and the absolute keystore path in the copied file.
Never commit `key.properties` or the keystore. Without `android/key.properties`,
release builds use the debug key for local testing and are not suitable for
distribution or updates.

```sh
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. For
distribution, keep the same application ID and signing key for every update.
Increase the version code (the integer after `+` in `pubspec.yaml`) for every
release so Android can recognize it as newer. The Android launcher icon is defined in
`android/app/src/main/res/drawable/ic_egg_empire.xml`.

## Balance values

The economy follows the Egg, Inc. wiki: egg values and upgrade thresholds
(`assets/data/eggs.json`), per-level research prices
(`assets/data/common_research.json`), boost tiers (`assets/data/boosts.json`),
and the farm value, Soul Egg and silo formulas in `lib/game/engine.dart`.
Values marked TUNABLE or PLACEHOLDER in `lib/config/balance.dart` are our own
(hatchery rates, running chicken bonus, drone rewards, Golden Egg price scale).
Our own changes to wiki data: chicken-count trophies pay half the wiki's Golden
Eggs, and epic research costs twice the scaled wiki price.

`test/balance_sim_test.dart` is the pacing gate: a simulated player must reach
each of the first three egg upgrades in 10 to 30 minutes. Run `flutter test`
after any balance change.

## Garden

The Garden (More menu) replaces Prophecy Eggs. It unlocks the first time
you reach the third egg and stays open after prestige. Crops grow in real time
from a planting timestamp, are ready for 45 minutes, then wither. A seed costs
90 seconds of base earnings (before the running-chicken bonus and boosts).
Candy Corn is available from the start and compounds the Soul Egg bonus (8
plots harvested daily for a year is worth about 240 Prophecy Eggs), and the
four utility crops grow the strongest version of each boost, which can no
longer be bought (Best Bird Feed ×50 and Supreme Tachyon Prism ×1000, both for
20 minutes). All tuning is in `assets/data/garden.json`; the rules are in
`lib/game/garden.dart` and tested in `test/garden_test.dart`.
