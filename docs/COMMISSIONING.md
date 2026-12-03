# Manual Commissioning

These steps have not been executed during source editing. Start with a low-voltage load and a 3.3 V-compatible relay module.

## Boot and relay

1. Confirm that each power cycle or reset starts with the output OFF.
2. Check that relay polarity matches `relayActiveLow`.
3. Switch the relay from the app and compare the physical output with all connected clients.
4. Check for unwanted pulses during reset and correct the hardware driver/pull-up/down if necessary.

## App and persistence

1. Confirm the glowing bulb splash transitions to the list after three seconds.
2. Add a device with a Persian name and `192.168.4.1`.
3. Restart the app and confirm the record remains.
4. Edit its name and IP from its three-dot menu; confirm subsequent requests use the new address.
5. Delete it and confirm deletion survives an app restart.
6. Confirm invalid and public IPv4 addresses cannot be added.

## Device status and connectivity

1. Check that list status updates every 10 seconds.
2. Confirm gray while checking, green for valid responses, and red on timeout.
3. Power off the board; the app must not continue presenting a confirmed ON state.
4. Restore power and verify automatic recovery on the next check.
5. Point an entry at an unrelated HTTP server; it must not be accepted as SmartSocket.

## Live control and multiple clients

1. Connect two phones through the board AP.
2. Change the relay on one phone and verify immediate updates on the other.
3. Disable one phone's Wi-Fi and confirm controls become unavailable.
4. Restore Wi-Fi and confirm automatic reconnection and fresh state.
5. Background and resume the app.
6. Interrupt a command in transit; verify that sending alone is not treated as confirmation.

## Router provisioning

1. While connected through the board AP, save a valid 2.4 GHz router SSID and password.
2. Wait for connecting status followed by the assigned DHCP address.
3. If a radio channel change interrupts the AP connection, allow the app to reconnect.
4. Add the router address to the device list.
5. Connect the phone to that router and control the board through its new address.
6. Keep another phone on the AP and verify synchronized relay state.
7. Reboot: name and router credentials must remain; the relay must start OFF.
8. Try an incorrect password and verify the AP remains usable and a connection error appears.
9. Save an empty SSID and verify Station stops while AP remains active.
10. Check password retention for the same SSID and the explicit open-network option.

## Import, export, and About

1. Export a list containing multiple devices, including Persian names, to `.ssdevices`.
2. Import it on another phone and compare names and IP addresses.
3. Import it again; duplicate IPs must be skipped without overwriting existing entries.
4. Cancel either file picker; the saved list must remain unchanged.
5. Try a truncated/corrupt archive, unsupported format, and incorrectly named file; each must be rejected before persistence.
6. Open About and check the bulb, developer credit, installed version, and build number.
7. Change only `version` in pubspec, rebuild/reinstall yourself, and verify About reflects the new metadata.

## System permissions

- Verify Android LAN permission behavior where required, including denial.
- Verify the iOS Local Network prompt and recovery after allowing access.
- Keep the phone connected to the AP when the system reports no internet.

