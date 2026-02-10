# Power Monitor

Android app that monitors power outages via Telegram. The phone stays plugged into a charger — when electricity goes out, the charger disconnects and the app sends a Telegram notification. When power returns, it notifies with the outage duration.

## Features

- Detects charger connect/disconnect as a power outage indicator
- Sends notifications to Telegram via Bot API
- Tracks duration of power presence/absence
- Runs in background (foreground service with persistent notification)
- Auto-restarts after device reboot and app updates
- Queues unsent messages when offline (retries every 5 min)

## Message Format

Power outage:
```
⚡ Power Off
🕐 14:35:20 (10.02.2026)
💡 Power was on: 5 h 23 min
```

Power restored:
```
✅ Power On
🕐 14:35:20 (10.02.2026)
🔌 Power was off: 2 h 15 min
```

## Requirements

- Android 7.0+ (API 24)
- Telegram bot (create via [@BotFather](https://t.me/BotFather))
- Chat ID (get via [@userinfobot](https://t.me/userinfobot))

## Installation

1. Download APK from [Releases](../../releases) or build from source
2. Install on phone (allow installation from unknown sources)
3. Open the app, enter bot token and Chat ID
4. Tap "Test" to verify
5. Enable "Background Monitoring"
6. Plug the phone into a charger and leave it

## Build

```bash
flutter pub get
flutter build apk --release
```

APK will be at `build/app/outputs/flutter-apk/app-release.apk`.

## Tech Stack

- Flutter 3.38+
- [flutter_foreground_task](https://pub.dev/packages/flutter_foreground_task) — foreground service
- [battery_plus](https://pub.dev/packages/battery_plus) — charging state detection
- [http](https://pub.dev/packages/http) — Telegram Bot API
- [shared_preferences](https://pub.dev/packages/shared_preferences) — settings storage
