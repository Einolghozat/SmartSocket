import 'dart:convert';

bool isValidIpv4(String text) {
  final parts = text.trim().split('.');
  if (parts.length != 4) return false;
  final privateAddress = int.tryParse(parts[0]) == 10 ||
      (int.tryParse(parts[0]) == 192 && int.tryParse(parts[1]) == 168) ||
      (int.tryParse(parts[0]) == 172 && (int.tryParse(parts[1]) ?? 0) >= 16 &&
          (int.tryParse(parts[1]) ?? 256) <= 31);
  return privateAddress && parts.every((part) {
    if (!RegExp(r'^\d{1,3}$').hasMatch(part)) return false;
    final value = int.tryParse(part);
    return value != null && value >= 0 && value <= 255;
  }) && text.trim() != '0.0.0.0' && text.trim() != '255.255.255.255';
}

String? validateDeviceName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'نام دستگاه را وارد کنید';
  if (utf8.encode(name).length > 96) return 'نام باید حداکثر ۹۶ بایت باشد';
  if (name.contains('\u0000')) return 'نام نامعتبر است';
  return null;
}

class SocketDevice {
  const SocketDevice({required this.id, required this.name, required this.host});
  final String id;
  final String name;
  final String host;

  SocketDevice copyWith({String? name, String? host}) =>
      SocketDevice(id: id, name: name ?? this.name, host: host ?? this.host);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'host': host};

  factory SocketDevice.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final host = json['host'];
    if (id is! String || id.isEmpty || name is! String ||
        validateDeviceName(name) != null || host is! String || !isValidIpv4(host)) {
      throw const FormatException('اطلاعات ذخیره‌شده دستگاه نامعتبر است');
    }
    return SocketDevice(id: id, name: name, host: host);
  }
}

class SocketSnapshot {
  const SocketSnapshot({
    required this.deviceId,
    required this.name,
    required this.relay,
    required this.revision,
    required this.ssid,
    required this.stationConnected,
    required this.stationState,
    required this.stationError,
    required this.stationIp,
    required this.apIp,
    required this.apSsid,
    required this.apClients,
  });

  final String deviceId;
  final String name;
  final bool relay;
  final int revision;
  final String ssid;
  final bool stationConnected;
  final String stationState;
  final String stationError;
  final String stationIp;
  final String apIp;
  final String apSsid;
  final int apClients;

  factory SocketSnapshot.fromJson(Map<String, dynamic> json) {
    final wifi = json['wifi'];
    if (json['protocol'] != 1 || json['device_id'] is! String ||
        !(json['device_id'] as String).startsWith('ss-') ||
        json['name'] is! String || json['relay'] is! bool ||
        json['revision'] is! int || wifi is! Map<String, dynamic> ||
        wifi['connected'] is! bool || wifi['ssid'] is! String ||
        wifi['state'] is! String || wifi['station_ip'] is! String ||
        wifi['ap_ip'] is! String || wifi['ap_ssid'] is! String) {
      throw const FormatException('پاسخ مربوط به فریمور SmartSocket نیست');
    }
    return SocketSnapshot(
      deviceId: json['device_id'] as String,
      name: json['name'] as String,
      relay: json['relay'] as bool,
      revision: json['revision'] as int,
      ssid: wifi['ssid'] as String,
      stationConnected: wifi['connected'] as bool,
      stationState: wifi['state'] as String,
      stationError: wifi['error'] as String? ?? '',
      stationIp: wifi['station_ip'] as String,
      apIp: wifi['ap_ip'] as String,
      apSsid: wifi['ap_ssid'] as String,
      apClients: wifi['ap_clients'] as int? ?? 0,
    );
  }
}

enum Reachability { checking, online, offline }

class DeviceHealth {
  const DeviceHealth(this.reachability, {this.snapshot, this.error});
  final Reachability reachability;
  final SocketSnapshot? snapshot;
  final String? error;
}

