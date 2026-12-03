# SmartSocket Flutter App

Persian RTL Material 3 app for Android and iOS, with local device management, live relay control, and router provisioning.
Networking uses `dart:io`; Flutter Web is not supported by this source.

## Prepare with your own Flutter SDK

Requirements: Flutter 3.35+ / Dart 3.9+, Android minSdk 24+, and iOS deployment target 13+.
Pub selects compatible dependency releases.

Run these commands yourself in PowerShell:

```powershell
Set-Location -LiteralPath 'H:\#PROJECTS#\SmartSocket\app'
.\tool\prepare.ps1
flutter pub get
flutter run
```

The preparation script generates the platform scaffold with `flutter create --empty --no-pub`, backs up the project sources, and restores them afterward. It does not build or analyze.
Keep its `.bootstrap-...` backup until you have checked the prepared project.

For Android only:

```powershell
.\tool\prepare.ps1 -Platforms android
flutter pub get
```

Build Android yourself:

```powershell
flutter build apk --release
```

iOS builds require macOS and Xcode. Generate the iOS scaffold on your Mac, preserve/restore the supplied `ios/Runner/Info.plist`, and use deployment target 13 or later.

## Manual scaffold generation

Back up `lib/`, `pubspec.yaml`, `analysis_options.yaml`, this README, and these platform files before generating the scaffold:

- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/kotlin/com/smartsocket/smart_socket/MainActivity.kt`
- `ios/Runner/Info.plist`

Then run:

```powershell
flutter create --empty --no-pub --project-name smart_socket --org com.smartsocket --platforms android,ios .
```

Restore the original files before `flutter pub get`. Set `minSdk = 24` or later in the app Gradle configuration; the preparation script handles the usual Flutter template.
The custom Activity package is `com.smartsocket.smart_socket`; changing the organization or project name also requires updating the Kotlin package and path.

## Version: one source of truth

Edit only the `version` field in `pubspec.yaml`. The current release is version 1, expressed as `1.0.0+1`.

`package_info_plus` reads the installed package metadata for the About screen. The part before `+` is the release version, and the part after it is the build number.
No second version constant is maintained in Dart. Rebuild and reinstall after a version change; hot reload does not update native package metadata.

## Devices header menu

A glowing bulb appears on one side of the header and a three-dot menu on the other.

- Export all devices: save a custom `.ssdevices` binary file with the system file picker.
- Import devices: choose a `.ssdevices` file; valid new IPs are merged into the list and duplicates are skipped.
- Refresh: check devices again.
- About: bulb icon, installed version/build number, and the developer credit requested for this project.

Keep the `.ssdevices` extension when saving or sending a file. The recipient imports it through the same menu.

The archive contains names and IPs only, with a signature, format version, and CRC32. It is binary rather than renamed JSON, and is not encrypted.
Corrupt, truncated, unsupported, or invalid files are rejected before changing the device list. Maximum size is 1 MiB and maximum entry count is 1,000 per file. A file-format version is separate from the application version.

## Dependencies

- `shared_preferences`: persistent local list using the Async API.
- `package_info_plus`: runtime application version and build metadata.
- `file_picker`: native document import and export.

These dependencies were added to pubspec only; no package installation command was executed.

## Source layout

- `main.dart`: theme, Persian locale, lifecycle, three-second splash.
- `models/socket_device.dart`: device records, snapshots, and validation.
- `services/device_store.dart`: persistence, import merging, and ten-second polling.
- `services/device_api.dart`: HTTP status with a three-second overall timeout.
- `services/socket_session.dart`: live state, acknowledgements, heartbeat, reconnect.
- `services/local_network_access.dart`: Android LAN permission bridge.
- `services/device_archive.dart`: binary archive codec and integrity validation.
- `services/device_transfer.dart`: native file picker integration.
- `screens/about_screen.dart`: bulb, developer credit, package metadata.
- Other `screens/` and `widgets/`: devices, control, settings, and reusable UI.

## Behavior

Local names and IPs are stored on the phone. Board names and router credentials are written to the ESP after a WebSocket acknowledgement.
Passwords are never returned by the board. Leave password replacement disabled to retain the password for the same SSID; enter credentials or explicitly select an open network for a new SSID.

A command timeout does not imply failure; the next board snapshot remains authoritative.
Disconnected controls are disabled and relay state is shown as unknown.
Polling and live connections stop in the background and resume when the app returns.
The Flutter splash lasts three seconds; operating-system startup time comes before it.

Allow local-network access on the phone. The custom Activity handles Android LAN permission; iOS presents the system prompt on the first connection.
After permanently denying permission, enable it in the application's system settings.

The app validates the SmartSocket protocol; an unrelated HTTP server at an IP is not treated as an online socket.

## Execution status

No Flutter/Dart, pub get, build, test, or analysis commands were run while editing these sources.

