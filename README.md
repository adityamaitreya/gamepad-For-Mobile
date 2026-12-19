# Gamepad

Turns an Android phone into a Bluetooth game controller. The phone registers as a
standard Bluetooth HID gamepad, so the laptop needs no driver or companion app.
Each phone connects from its own Bluetooth address and shows up as its own controller.

Needs Android 9 or newer, on a phone whose manufacturer has left Android's
Bluetooth HID device feature enabled. The app says so if it's missing.

## Connect

1. Open the app, allow Nearby devices and turn on Bluetooth.
2. Tap **Pair a new laptop**.
3. In the laptop's Bluetooth settings, pair with the phone and accept on both sides.

After that the app reconnects to the last laptop whenever it's opened. Keep it on
screen while playing: Android only lets the app in front act as a controller.

See [CONTROLS.md](CONTROLS.md) for what every button does.

## Build

```sh
export JAVA_HOME=~/development/jdk-21
flutter test
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

## Code

| File | What it does |
| --- | --- |
| `android/.../HidGamepad.kt` | Bluetooth HID registration, connection, report descriptor |
| `android/.../MainActivity.kt` | Permissions, system dialogs, bridge to Flutter |
| `lib/pad_state.dart` | Controller state, 13-byte report, send timing |
| `lib/controls.dart` | Sticks, D-pad, buttons |
| `lib/pad_screen.dart` | The controller screen |
| `lib/pad_layout.dart` | Position and size of each control, saved layout |
| `lib/edit_layout_screen.dart` | Layout editor |
| `lib/connect_screen.dart` | Permission, pairing and laptop list |

The descriptor in `HidGamepad.kt` and `toReport()` in `pad_state.dart` describe the
same bytes, so change them together.
# gamepad-For-Mobile
