# Budget Tracker

Offline personal budget tracker built with Flutter. Records are stored in SQLite on the device.

## Features
- Monthly balance, income, expenses and budget progress
- Expenses and income by category, with your own custom categories
- Transaction history grouped by day
- Monthly budgets per category
- Spending report by category
- Records from earlier versions are imported on first launch; Settings can clear all data
- Light, dark and system themes, on phones, tablets and web

## Run
```
flutter pub get
flutter run
```

## Test
```
flutter test
```

Before publishing, replace the placeholder contact email in `lib/features/legal.dart`.

## Deploy the web version
Cloudflare does not include Flutter, so the built site is committed in `dist/`.
After changing the app, rebuild it and commit `dist/` with your changes:
```
flutter build web -o dist
```
