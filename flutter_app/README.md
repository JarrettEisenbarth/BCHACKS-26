# Mesh Sketch

Draw or add text on the canvas, then use **Send to** to choose how to share it:

- **Mesh broadcast:** Share an unencrypted sketch with reachable peers. The app keeps one active broadcast and sends it to new nearby peers as it discovers them.
- **Direct:** Choose a contact whose public key is available to send an end-to-end encrypted sketch.

Open **Inbox** to view and reply to sketches or add reactions. **Settings** is where you change your display name and manage your address book.

## Setup

Install Flutter (this repo pins 3.50.1 in `.fvmrc`). For Android, set up the Android SDK (API 36) and JDK 17. For iOS, install Xcode and CocoaPods, and select your development team in the Runner target's **Signing & Capabilities** settings if you're running on a physical iPhone.

From the repository root:

```sh
cp .env.sample flutter_app/.env
```

Fill in `DITTO_DATABASE_ID`, `DITTO_DEVELOPMENT_TOKEN`, and `DITTO_SERVER_URL` in `flutter_app/.env` with credentials from the [Ditto Portal](https://portal.ditto.live/). Use the same database on both devices. The `.env` file is ignored by Git but bundled with the app, so use development credentials only.

Then run:

```sh
cd flutter_app
flutter pub get
flutter devices
flutter run -d DEVICE_ID
```

Replace `DEVICE_ID` with an ID from `flutter devices`.

## Try offline sync

1. Launch Mesh Sketch on two physical Android or iOS devices with internet access for initial Ditto login. Allow nearby-device and Bluetooth permissions when prompted.
2. Put the devices near each other and disconnect them from the internet. Keep Bluetooth and Wi-Fi enabled so the devices can still connect locally.
3. Draw a sketch on one device and send it as a mesh broadcast. Check the other device's Inbox for the sketch and try replying from there.

Use physical devices to test the offline mesh. For emulator development without peer-to-peer connectivity, set `DEV_ALLOW_CLOUD_PEERS=true` in `.env` to unlock the **Dev cloud peers** toggle in Settings. That's not an offline test.

## Tests

From `flutter_app/`, run `flutter analyze` and `flutter test`. The unit and widget tests can use a placeholder `.env` copied from `.env.sample`; they don't need live Ditto credentials.
