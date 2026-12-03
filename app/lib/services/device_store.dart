import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/socket_device.dart';
import 'device_api.dart';

class DeviceStore extends ChangeNotifier {
  final _preferences = SharedPreferencesAsync();
  final _api = DeviceApi();
  final List<SocketDevice> _devices = [];
  final Map<String, DeviceHealth> _health = {};
  final Map<String, Object> _inFlight = {};
  Timer? _timer;
  bool _foreground = true;
  bool _onList = true;
  bool _disposed = false;
  bool _saving = false;
  bool loading = true;
  bool storageReady = false;
  String? storageError;

  List<SocketDevice> get devices => List.unmodifiable(_devices);
  DeviceHealth health(String id) =>
      _health[id] ?? const DeviceHealth(Reachability.checking);

  Future<void> initialize() async {
    loading = true;
    storageError = null;
    _emit();
    try {
      final raw = await _preferences.getString('smart_socket.devices.v1');
      final loaded = <SocketDevice>[];
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is! List) throw const FormatException('فهرست ذخیره‌شده نامعتبر است');
        for (final item in decoded) {
          loaded.add(SocketDevice.fromJson(Map<String, dynamic>.from(item as Map)));
        }
        if (loaded.map((d) => d.id).toSet().length != loaded.length) {
          throw const FormatException('شناسه تکراری در اطلاعات ذخیره‌شده');
        }
      }
      if (_disposed) return;
      _devices..clear()..addAll(loaded);
      storageReady = true;
    } catch (error) {
      if (_disposed) return;
      storageReady = false;
      storageError = 'خواندن فهرست دستگاه‌ها ناموفق بود: $error';
    }
    loading = false;
    _emit();
    _updatePolling();
  }

  Future<void> upsert(SocketDevice device) async {
    final next = [..._devices];
    final index = next.indexWhere((d) => d.id == device.id);
    if (index < 0) {
      next.add(device);
    } else {
      next[index] = device;
    }
    await _persist(next);
    _health.remove(device.id);
    _inFlight.remove(device.id); // Ignore a response from the previous host.
    _emit();
    if (_foreground && _onList) unawaited(_probe(device));
  }

  Future<void> remove(String id) async {
    await _persist(_devices.where((d) => d.id != id).toList());
    _health.remove(id);
    _inFlight.remove(id);
    _emit();
  }

  /// Merge a fully validated archive in a single persistent write.
  /// Existing devices are retained; duplicate IP addresses are skipped.
  Future<int> importDevices(List<SocketDevice> imported) async {
    String canonicalHost(String host) => host.trim().split('.')
        .map((part) => int.parse(part).toString()).join('.');
    final next = [..._devices];
    final hosts = _devices.map((d) => canonicalHost(d.host)).toSet();
    final ids = _devices.map((d) => d.id).toSet();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var sequence = 0;
    var added = 0;
    for (final device in imported) {
      if (validateDeviceName(device.name) != null || !isValidIpv4(device.host)) {
        throw const FormatException('نام یا IP دستگاه ورودی نامعتبر است');
      }
      final host = canonicalHost(device.host);
      if (!hosts.add(host)) continue;
      String id;
      do {
        id = 'import-$stamp-${sequence++}';
      } while (!ids.add(id));
      next.add(SocketDevice(id: id, name: device.name.trim(), host: host));
      added++;
    }
    if (added == 0) return 0;
    await _persist(next);
    _emit();
    if (_foreground && _onList) unawaited(refresh());
    return added;
  }


  Future<void> _persist(List<SocketDevice> next) async {
    if (!storageReady) throw StateError('ذخیره‌سازی در دسترس نیست');
    if (_saving) throw StateError('ذخیره‌سازی دیگری در حال انجام است');
    _saving = true;
    try {
      await _preferences.setString(
        'smart_socket.devices.v1', jsonEncode(next.map((d) => d.toJson()).toList()),
      );
      if (_disposed) return;
      _devices..clear()..addAll(next);
    } finally {
      _saving = false;
    }
  }

  void setForeground(bool foreground) {
    _foreground = foreground;
    _updatePolling();
  }

  void setOnList(bool onList) {
    _onList = onList;
    _updatePolling();
  }

  void _updatePolling() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || loading || !_foreground || !_onList || !storageReady) return;
    unawaited(refresh());
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => unawaited(refresh()));
  }

  Future<void> refresh() async {
    if (_disposed || !_foreground || !_onList) return;
    // At most four HTTP requests at once for larger lists.
    final devices = [..._devices];
    for (var start = 0; start < devices.length; start += 4) {
      if (_disposed || !_foreground || !_onList) return;
      await Future.wait(devices.skip(start).take(4).map(_probe));
    }
  }

  Future<void> _probe(SocketDevice device) async {
    if (_disposed || _inFlight.containsKey(device.id)) return;
    final token = Object();
    _inFlight[device.id] = token;
    _health[device.id] = const DeviceHealth(Reachability.checking);
    _emit();
    try {
      final status = await _api.status(device.host);
      if (_isCurrent(device, token)) {
        _health[device.id] = DeviceHealth(Reachability.online, snapshot: status);
      }
    } catch (error) {
      if (_isCurrent(device, token)) {
        _health[device.id] = DeviceHealth(Reachability.offline, error: networkError(error));
      }
    } finally {
      if (identical(_inFlight[device.id], token)) _inFlight.remove(device.id);
      _emit();
    }
  }

  bool _isCurrent(SocketDevice device, Object token) =>
      !_disposed && identical(_inFlight[device.id], token) &&
      _devices.any((d) => d.id == device.id && d.host == device.host);

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}


