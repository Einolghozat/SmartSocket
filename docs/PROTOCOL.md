# SmartSocket Protocol v1

All strings are UTF-8. HTTP listens on port 80; WebSocket listens on port 81 at path `/`.
The default AP address is `192.168.4.1`; the router assigns the Station address through DHCP.

## HTTP status

`GET http://<ip>/api/status`

The device list calls this endpoint every 10 seconds, with a three-second overall timeout and no redirects.
HTTP 200 alone is insufficient: the app validates the JSON protocol and device identifier.

Example snapshot:

```json
{
  "type": "status",
  "protocol": 1,
  "device_id": "ss-A1B2C3",
  "name": "Room socket",
  "relay": false,
  "revision": 4,
  "uptime_ms": 123456,
  "wifi": {
    "ssid": "HomeWiFi",
    "connected": true,
    "state": "connected",
    "error": "",
    "station_ip": "192.168.1.108",
    "ap_ip": "192.168.4.1",
    "ap_ssid": "SmartSocket-A1B2C3",
    "ap_clients": 2,
    "rssi": -56
  }
}
```

- `relay` describes the commanded GPIO output; there is no contact or current sensor.
- `revision` changes after relay changes or configuration writes and resets on reboot.
- `device_id` identifies the same board through AP and Station addresses.
- `wifi.connected` describes the board-to-router connection, not phone-to-board reachability.
- `station_ip` is empty while disconnected or applying a different network.
- Station states: `not_configured`, `connecting`, `connected`, `disconnected`, `failed`.
- Station errors: `network_not_found`, `connection_failed`, `connection_timeout`, `connection_lost`.
- Passwords are never included in status messages.

## WebSocket

Connect to `ws://<ip>:81/`.
The board immediately sends a status snapshot, broadcasts relay/configuration/network changes, and sends a periodic snapshot every five seconds.
Up to eight simultaneous WebSocket sessions are supported across both interfaces.

The board sends heartbeat pings every 15 seconds, with a three-second pong timeout and two missed-response limit.
The app sends protocol-level pings every 10 seconds, watches incoming snapshots, and reconnects after 1, 2, 4, 8, then at most 15 seconds.

### Commands

Read status:

```json
{"type":"get_status","request_id":"r1"}
```

Set relay:

```json
{"type":"set_relay","request_id":"r2","on":true}
```

The `on` field must be boolean. Commands set an absolute state, so repeating the same command does not invert the output.

Save configuration:

```json
{
  "type":"set_config",
  "request_id":"r3",
  "name":"Room socket",
  "wifi":{"ssid":"HomeWiFi","password":"example-password"}
}
```

- Name: 1 to 96 UTF-8 bytes after trimming.
- SSID: 0 to 32 UTF-8 bytes; whitespace is significant.
- Password: 8 to 63 bytes, 64 hexadecimal PSK digits, or empty for an open router.
- Name and wifi may be supplied independently; at least one must be present.
- Omitting password retains it only for the same SSID. For a different SSID, omission means an empty password; the app requires an explicit password/open-network choice.
- An empty SSID disables Station connectivity while retaining the AP.
- EEPROM is committed before success is acknowledged.
- Router reconfiguration is deferred by approximately 500 ms to allow the current connection to receive the acknowledgement.
- Connection attempts are nonblocking, with a 30-second timeout and 30-second retry delay.
- Radio channel changes can temporarily disconnect AP clients.

### Responses

An acknowledgement contains the full snapshot with `type: "ack"` and the command's `request_id`.
The app waits up to five seconds. A timeout does not prove that the command was not applied; the next snapshot is authoritative.
Configuration acknowledgement confirms persistence, not router connection success. Monitor `wifi.state` and `station_ip` for that result.

Error example:

```json
{
  "type":"error",
  "request_id":"r3",
  "code":"invalid_password",
  "message":"Use 8..63 bytes, 64 hex digits, or empty for an open router."
}
```

Error codes: `invalid_json`, `message_too_large`, `invalid_request_id`, `invalid_relay`, `invalid_config`, `invalid_name`, `invalid_wifi`, `invalid_ssid`, `invalid_password`, `save_failed`, `unknown_command`.

Maximum JSON payload is 1,536 bytes; request identifiers are limited to 80 bytes.
Invalid commands do not change the relay. Send commands as complete text frames; fragmented commands are not supported by this application handler.

## Binary device exchange file

Extension: `.ssdevices`. This is a separate app-level format, independent of the firmware protocol and application release version.

All integers use big-endian byte order:

| Field | Encoding |
| --- | --- |
| Magic | Four bytes: ASCII SSDV |
| Format version | uint16, currently 1 |
| Reserved flags | uint16, currently 0 |
| Entry count | uint32 |
| Each entry name | uint16 byte length followed by UTF-8 bytes |
| Each entry IP | uint16 byte length followed by UTF-8 bytes |
| Integrity checksum | uint32 CRC32 of all preceding bytes |

Names are limited to 96 bytes and private IPv4 addresses to 15 bytes. Limits are 1 MiB and 1,000 entries per archive.
The decoder rejects unsupported versions, corrupt checksums, truncation, invalid fields, and trailing data before persistence.
Local record IDs are regenerated on import; duplicate IPs are skipped and existing records are retained.
The file contains no passwords or relay states. It is binary and checksummed, but not encrypted.

## Trust boundary

This project assumes a trusted local network. The AP uses a configurable WPA2 password; HTTP/WS does not have a separate token or TLS.
Router passwords appear only in configuration commands and persistent device storage, never status responses or Serial logs.

