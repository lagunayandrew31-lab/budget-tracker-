# Budget Tracker

Offline personal budget tracker built with Flutter. Records are stored in SQLite on the device.

## Features
- Safe to spend: what is left this month and per day
- Expenses and income by category, with your own custom categories
- Transaction history grouped by day
- Monthly budgets per category
- Top spend areas, with the history of each category
- Search across every month
- Show amounts with the peso or dollar sign (no conversion)
- Edit a transaction, copy its receipt or leave it out of totals
- Split an expense equally and track who has paid back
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
