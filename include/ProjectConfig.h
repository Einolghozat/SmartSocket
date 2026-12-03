#pragma once
#include <Arduino.h>

namespace Hardware {
constexpr uint8_t relayPin = D4;  
constexpr bool relayActiveLow = true; // Change for an active-HIGH relay module.
constexpr uint8_t relayOnLevel = relayActiveLow ? LOW : HIGH;
constexpr uint8_t relayOffLevel = relayActiveLow ? HIGH : LOW;
}

namespace Network {
constexpr uint16_t httpPort = 80;
constexpr uint16_t websocketPort = 81;
constexpr uint8_t maxApClients = 8;
constexpr char apPassword[] = "12345678"; // CHANGE before deployment, 8..63 ASCII chars.
constexpr char apPrefix[] = "SmartSocket-";
constexpr uint32_t connectTimeoutMs = 30000;
constexpr uint32_t retryDelayMs = 30000;
constexpr uint32_t snapshotIntervalMs = 5000;
}

