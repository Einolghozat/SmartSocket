#include <Arduino.h>
#include <ArduinoJson.h>
#include <EEPROM.h>
#include <ESP8266WebServer.h>
#include <ESP8266WiFi.h>
#include <WebSocketsServer.h>
#include <stddef.h>
#include <ctype.h>
#include "ProjectConfig.h"

namespace {
constexpr uint32_t configMagic = 0x53534B31;
constexpr uint16_t schemaVersion = 1;
constexpr size_t maxMessageBytes = 1536;

struct StoredConfig {
  uint32_t magic;
  uint16_t version;
  char name[97];       // UTF-8 bytes, not character count.
  char ssid[33];
  char password[65];
  uint32_t checksum;
};

StoredConfig config{};
ESP8266WebServer http(Network::httpPort);
WebSocketsServer websocket(Network::websocketPort);
String deviceId;
String apSsid;
String stationState = "not_configured";
String stationError;
String lastNetworkFingerprint;
bool relayOn = false;
bool stationAttempt = false;
bool networkChangePending = false;
uint32_t networkApplyAt = 0;
uint32_t attemptStartedAt = 0;
uint32_t retryAt = 0;
uint32_t lastSnapshotAt = 0;
uint32_t revision = 0;

bool due(uint32_t now, uint32_t target) {
  return static_cast<int32_t>(now - target) >= 0;
}

uint32_t checksum(const StoredConfig &value) {
  const auto *bytes = reinterpret_cast<const uint8_t *>(&value);
  uint32_t hash = 2166136261UL;
  for (size_t i = 0; i < offsetof(StoredConfig, checksum); ++i) {
    hash = (hash ^ bytes[i]) * 16777619UL;
  }
  return hash;
}

bool validPassword(const String &value) {
  // WPA2 passphrase or a 64-digit PSK; empty means an open router.
  if (value.isEmpty()) return true;
  if (value.length() >= 8 && value.length() <= 63) return true;
  if (value.length() != 64) return false;
  for (size_t i = 0; i < value.length(); ++i) {
    if (!isxdigit(static_cast<unsigned char>(value[i]))) return false;
  }
  return true;
}

void loadConfig() {
  EEPROM.begin(sizeof(StoredConfig));
  EEPROM.get(0, config);
  const bool terminated = config.name[96] == 0 && config.ssid[32] == 0 &&
                          config.password[64] == 0;
  if (config.magic != configMagic || config.version != schemaVersion ||
      config.checksum != checksum(config) || !terminated) {
    memset(&config, 0, sizeof(config));
    config.magic = configMagic;
    config.version = schemaVersion;
    strlcpy(config.name, "پریز هوشمند", sizeof(config.name));
  }
}

bool saveConfig(StoredConfig &next) {
  next.checksum = checksum(next);
  EEPROM.put(0, next);
  if (!EEPROM.commit()) {
    // Restore the in-memory EEPROM buffer to the current known configuration.
    EEPROM.put(0, config);
    return false;
  }
  config = next;
  return true;
}

void addSnapshot(JsonDocument &doc, const char *type = "status") {
  doc["type"] = type;
  doc["protocol"] = 1;
  doc["device_id"] = deviceId;
  doc["name"] = config.name;
  doc["relay"] = relayOn;
  doc["revision"] = revision;
  doc["uptime_ms"] = millis();
  JsonObject wifi = doc["wifi"].to<JsonObject>();
  const bool connected = !networkChangePending && stationState == "connected" &&
                         WiFi.status() == WL_CONNECTED;
  wifi["ssid"] = config.ssid;
  wifi["connected"] = connected;
  wifi["state"] = stationState;
  wifi["error"] = stationError;
  wifi["station_ip"] = connected ? WiFi.localIP().toString() : "";
  wifi["ap_ip"] = WiFi.softAPIP().toString();
  wifi["ap_ssid"] = apSsid;
  wifi["ap_clients"] = WiFi.softAPgetStationNum();
  wifi["rssi"] = connected ? WiFi.RSSI() : 0;
  // Passwords are deliberately never included in any response.
}

String snapshot() {
  JsonDocument doc;
  addSnapshot(doc);
  String result;
  serializeJson(doc, result);
  return result;
}

void broadcastStatus() {
  String message = snapshot();
  websocket.broadcastTXT(message);
  lastSnapshotAt = millis();
}

void sendError(uint8_t client, const String &requestId, const char *code,
               const String &message) {
  JsonDocument doc;
  doc["type"] = "error";
  doc["request_id"] = requestId;
  doc["code"] = code;
  doc["message"] = message;
  String result;
  serializeJson(doc, result);
  websocket.sendTXT(client, result);
}

void sendAck(uint8_t client, const String &requestId) {
  JsonDocument doc;
  addSnapshot(doc, "ack");
  doc["request_id"] = requestId;
  String result;
  serializeJson(doc, result);
  websocket.sendTXT(client, result);
}

bool readText(JsonVariantConst value, String &output) {
  if (!value.is<const char *>()) return false;
  const JsonString text = value.as<JsonString>();
  if (text.size() != strlen(text.c_str())) return false;
  output = value.as<String>();
  return true;
}

void applyStationConfig() {
  networkChangePending = false;
  stationAttempt = false;
  WiFi.disconnect(false); // Keep the soft AP enabled.
  stationError = "";
  if (config.ssid[0] == 0) {
    stationState = "not_configured";
    broadcastStatus();
    return;
  }
  stationState = "connecting";
  stationAttempt = true;
  attemptStartedAt = millis();
  WiFi.begin(config.ssid, config.password);
  broadcastStatus();
}

void serviceStation() {
  const uint32_t now = millis();
  if (networkChangePending) {
    if (due(now, networkApplyAt)) applyStationConfig();
    // Never let the old connection complete a newly scheduled request.
    return;
  }
  if (WiFi.status() == WL_CONNECTED) {
    stationAttempt = false;
    stationState = "connected";
    stationError = "";
  } else if (config.ssid[0] == 0) {
    stationState = "not_configured";
  } else if (stationAttempt) {
    if (now - attemptStartedAt >= Network::connectTimeoutMs) {
      const auto failure = WiFi.status();
      stationError = failure == WL_NO_SSID_AVAIL ? "network_not_found" :
                     failure == WL_CONNECT_FAILED ? "connection_failed" :
                     "connection_timeout";
      WiFi.disconnect(false);
      stationAttempt = false;
      stationState = "failed";
      retryAt = now + Network::retryDelayMs;
    }
  } else {
    if (stationState == "connected") {
      stationState = "disconnected";
      stationError = "connection_lost";
      retryAt = now + 2000;
    }
    if (due(now, retryAt)) {
      applyStationConfig();
    }
  }
  const String fingerprint = stationState + "|" + stationError + "|" +
      (WiFi.status() == WL_CONNECTED ? WiFi.localIP().toString() : "");
  if (fingerprint != lastNetworkFingerprint) {
    lastNetworkFingerprint = fingerprint;
    broadcastStatus();
  }
}

void handleConfig(uint8_t client, const String &id, JsonDocument &doc) {
  StoredConfig next = config;
  bool wifiChanged = false;
  if (doc["name"].isNull() && doc["wifi"].isNull()) {
    sendError(client, id, "invalid_config", "No configuration fields supplied.");
    return;
  }
  if (!doc["name"].isNull()) {
    String name;
    if (!readText(doc["name"], name)) {
      sendError(client, id, "invalid_name", "Name must be text.");
      return;
    }
    name.trim();
    if (name.isEmpty() || name.length() > 96) {
      sendError(client, id, "invalid_name", "Name must contain 1..96 UTF-8 bytes.");
      return;
    }
    strlcpy(next.name, name.c_str(), sizeof(next.name));
  }
  if (!doc["wifi"].isNull()) {
    if (!doc["wifi"].is<JsonObject>()) {
      sendError(client, id, "invalid_wifi", "wifi must be an object.");
      return;
    }
    JsonObject wifi = doc["wifi"].as<JsonObject>();
    String ssid;
    if (!readText(wifi["ssid"], ssid) || ssid.length() > 32) {
      sendError(client, id, "invalid_ssid", "SSID must contain at most 32 UTF-8 bytes.");
      return;
    }
    // A missing password retains the previous password only for the SAME SSID.
    String password = ssid == String(config.ssid) ? String(config.password) : "";
    if (!wifi["password"].isNull() && !readText(wifi["password"], password)) {
      sendError(client, id, "invalid_password", "Password must be text.");
      return;
    }
    if (!validPassword(password)) {
      sendError(client, id, "invalid_password", "Use 8..63 bytes, 64 hex digits, or empty for an open router.");
      return;
    }
    if (ssid.isEmpty()) password = "";
    wifiChanged = ssid != String(config.ssid) || password != String(config.password);
    strlcpy(next.ssid, ssid.c_str(), sizeof(next.ssid));
    strlcpy(next.password, password.c_str(), sizeof(next.password));
  }
  const bool nameChanged = strcmp(next.name, config.name) != 0;
  if ((wifiChanged || nameChanged) && !saveConfig(next)) {
    sendError(client, id, "save_failed", "Could not persist configuration.");
    return;
  }
  ++revision;
  if (wifiChanged) {
    // First deliver confirmation over the current AP connection.
    stationState = config.ssid[0] ? "connecting" : "not_configured";
    stationError = "";
    networkChangePending = true;
    networkApplyAt = millis() + 500;
  }
  sendAck(client, id);
  broadcastStatus();
}

void onWebsocket(uint8_t client, WStype_t type, uint8_t *payload, size_t length) {
  if (type == WStype_CONNECTED) {
    String message = snapshot();
    websocket.sendTXT(client, message);
    return;
  }
  if (type != WStype_TEXT) return;
  if (length == 0 || length > maxMessageBytes) {
    sendError(client, "", "message_too_large", "Message exceeds the size limit.");
    return;
  }
  JsonDocument doc;
  if (deserializeJson(doc, payload, length) || !doc.is<JsonObject>()) {
    sendError(client, "", "invalid_json", "Expected a JSON object.");
    return;
  }
  const String id = doc["request_id"] | "";
  const String command = doc["type"] | "";
  if (id.length() > 80) {
    sendError(client, "", "invalid_request_id", "Request id is too long.");
    return;
  }
  if (command == "get_status") {
    sendAck(client, id);
  } else if (command == "set_relay") {
    if (!doc["on"].is<bool>()) {
      sendError(client, id, "invalid_relay", "on must be a boolean.");
      return;
    }
    const bool desired = doc["on"].as<bool>();
    if (relayOn != desired) {
      relayOn = desired;
      digitalWrite(Hardware::relayPin, relayOn ? Hardware::relayOnLevel : Hardware::relayOffLevel);
      ++revision;
    }
    // Absolute state commands can be repeated safely after a lost response.
    sendAck(client, id);
    broadcastStatus();
  } else if (command == "set_config") {
    handleConfig(client, id, doc);
  } else {
    sendError(client, id, "unknown_command", "Unknown command.");
  }
}

void setupHttp() {
  http.on("/api/status", HTTP_GET, []() {
    http.sendHeader("Cache-Control", "no-store");
    http.send(200, "application/json; charset=utf-8", snapshot());
  });
  http.on("/", HTTP_GET, []() {
    http.send(200, "text/plain; charset=utf-8",
      "SmartSocket ESP8266\nGET /api/status\nWebSocket ws://<device-ip>:81/\n");
  });
  http.onNotFound([]() {
    http.send(404, "application/json", "{\"error\":\"not_found\"}");
  });
  http.begin();
}
} // namespace

void setup() {
  // OFF before networking, flash loading, or serial initialization.
  digitalWrite(Hardware::relayPin, Hardware::relayOffLevel);
  pinMode(Hardware::relayPin, OUTPUT);
  Serial.begin(115200);
  loadConfig();

  char suffix[7];
  snprintf(suffix, sizeof(suffix), "%06X", ESP.getChipId());
  deviceId = String("ss-") + suffix;
  apSsid = String(Network::apPrefix) + suffix;

  WiFi.persistent(false);
  WiFi.mode(WIFI_AP_STA);
  WiFi.setAutoReconnect(false);
  WiFi.hostname(deviceId);
  WiFi.softAPConfig(IPAddress(192,168,4,1), IPAddress(192,168,4,1), IPAddress(255,255,255,0));
  const bool apReady = WiFi.softAP(apSsid.c_str(), Network::apPassword, 1, false,
                                 Network::maxApClients);
  setupHttp();
  websocket.begin();
  websocket.onEvent(onWebsocket);
  websocket.enableHeartbeat(15000, 3000, 2);
  if (config.ssid[0]) applyStationConfig();
  Serial.printf("\nSmartSocket %s | AP: %s | IP: %s | AP ready: %s\n",
    deviceId.c_str(), apSsid.c_str(), WiFi.softAPIP().toString().c_str(),
    apReady ? "yes" : "NO");
}

void loop() {
  http.handleClient();
  websocket.loop();
  serviceStation();
  if (millis() - lastSnapshotAt >= Network::snapshotIntervalMs) broadcastStatus();
  delay(1); // Feed the watchdog; no blocking Wi-Fi connection loop.
}

