# SmartSocket

Local smart socket control for **ESP8266 / Wemos D1 mini**, with PlatformIO firmware and a Persian Flutter mobile app. The firmware targets ESP8266; ESP32 would require a separate port.

## Project layout

- `platformio.ini`: D1 mini environment and pinned firmware dependencies.
- `include/ProjectConfig.h`: relay pin, polarity, AP password, and timing.
- `src/main.cpp`: HTTP, WebSocket, AP+STA networking, and persistent configuration.
- `app/`: Flutter source, platform customizations, dependencies, and setup instructions.
- `docs/PROTOCOL.md`: device communication contract.
- `docs/COMMISSIONING.md`: manual checks to perform after building and flashing.
- `docs/REFERENCES.md`: technical references.

## Features

- Three-second animated bulb splash screen and Persian RTL interface.
- Add, edit, and delete devices using a local name and private IPv4 address.
- Persistent device list stored on the phone.
- A single `GET /api/status` request checks reachability and relay state every 10 seconds on the devices screen.
- Gray status dot while checking, green for a valid response, and red on timeout or connection failure.
- Live relay control and settings over WebSocket, synchronized across clients.
- Always-on Access Point plus simultaneous router connection in Station mode.
- Device name and router credentials persisted in EEPROM with a schema version and checksum.
- Router-assigned DHCP address reported to clients connected through the device AP.
- Copy the router address or add it as another entry in the app.
- Header menu for binary device export/import, refresh, and About.
- Custom `.ssdevices` files containing device names and IP addresses; import merges entries and skips duplicate IPs.
- About screen with a glowing bulb, developer credit, and package version read through `package_info_plus`.
- Background polling and live connections stop when the app is not active.
- Relay starts OFF after every reset or power cycle.

The AP permits up to eight Wi-Fi clients, with up to eight WebSocket sessions across both network interfaces. Actual capacity depends on memory, signal quality, and traffic.

## Hardware

| Item | Connection |
| --- | --- |
| Relay module IN | D1 / GPIO5 |
| Relay logic ground | Board GND |
| Relay power | According to the module specification |
| Default polarity | Active LOW |

The ESP8266 uses 3.3 V logic. Use a compatible relay module with a driver; do not connect a bare relay coil directly to a GPIO.
Change `Hardware::relayActiveLow` in `include/ProjectConfig.h` to match your module.
A hardware pull-up/down is needed to hold the driver OFF before firmware starts; software cannot guarantee the pin state during reset.

Use an insulated enclosure and appropriate protection for mains wiring. Have mains connections installed by a qualified person and start commissioning with a low-voltage load.

## Firmware setup

Open this folder in VS Code with PlatformIO. Review relay polarity and change the default AP password before deployment.

Run these commands yourself from the project root:

```powershell
pio run
pio run --target upload
pio device monitor --baud 115200
```

No separate filesystem upload is required. Serial output reports the AP name and address.

## First connection

1. Power the board.
2. Connect the phone to `SmartSocket-XXXXXX`; the suffix identifies the board.
3. Default AP password: `SmartPlug8266`.
4. Keep this Wi-Fi connection if the phone reports that it has no internet.
5. Add a device in the app using `192.168.4.1` and your preferred name.
6. Open Settings and save the board name, 2.4 GHz router SSID, and password.
7. Wait for the router connection result. Each attempt has a 30-second timeout, followed by automatic retries.
8. Copy the assigned router IP or add it to the device list with the provided button.
9. Connect the phone to that router and use the router-IP entry.

The list name is a local phone label. The board name is stored on the ESP and visible to all clients.
Changing an IP in the app changes its connection destination; it does not configure a static IP on the board.
Use a DHCP reservation in your router for a stable Station address.

## Flutter setup and versioning

See `app/README.md`. Generate the Flutter platform scaffold with your own SDK, then install dependencies and build yourself.

The application version has one source of truth: the `version` field in `app/pubspec.yaml`.
The About screen reads the installed package version and build number through `package_info_plus`; no display version is hardcoded in Dart. Rebuild and reinstall after changing the version.

## Device transfer

Open the devices-screen header menu to export all saved devices or import a `.ssdevices` file from another user.

The format is binary, with a magic signature, independent file-format version, length-prefixed UTF-8 fields, and CRC32 integrity checking. It contains only names and IP addresses. It is not encrypted and does not include Wi-Fi passwords or relay states.

Imports validate the complete file before one persistent write. Existing entries are retained, duplicate IPs are skipped, and new local identifiers are generated.
Limits: 1 MiB per file and 1,000 entries per archive. Recipients must be on a network that can reach the exported addresses.

## Network behavior

- Destinations are restricted to private IPv4 ranges: `10.0.0.0/8`, `172.16.0.0/12`, and `192.168.0.0/16`.
- HTTP uses port 80; WebSocket uses port 81. No cloud service is required.
- Networking uses `dart:io`, with no broad native cleartext exception enabled.
- Android 17 / target API 37 LAN permission is handled by the custom Kotlin Activity and MethodChannel.
- iOS requests Local Network access. Restore permission in system settings if access was denied.
- Router guest isolation or AP isolation can block communication.
- ESP8266 has one Wi-Fi radio. Connecting to a router may change the AP channel and briefly disconnect clients; the app reconnects.
- If the router subnet is also `192.168.4.0/24`, change the AP subnet in `setup()`, for example to `192.168.50.1`, and update the app entry.
- AP+STA does not provide NAT or internet sharing.
- This version assumes a trusted LAN: HTTP/WS has no separate authentication token or TLS. Do not expose its ports to the internet.
- Router passwords are excluded from responses and logs, but are recoverable from EEPROM.

## Delivery status

Source files only. No Flutter or Dart commands, dependency installation, build, test, or analysis were run. The firmware has not been compiled or exercised on physical hardware in this environment.

