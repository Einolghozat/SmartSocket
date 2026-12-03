import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../models/socket_device.dart';
import 'device_api.dart';
import 'local_network_access.dart';

enum SessionState { connecting, online, offline, paused }

class _Pending {
  _Pending(this.completer, this.timer);
  final Completer<SocketSnapshot> completer;
  final Timer timer;
}

/// One live connection per detail page. All settings and relay commands use WS.
class SocketSession extends ChangeNotifier {
  SocketSession(this.host);
  final String host;
  WebSocket? _socket;
  HttpClient? _connector;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  Timer? _watchdog;
  final Map<String, _Pending> _pending = {};
  int _generation = 0;
  int _attempt = 0;
  int _sequence = 0;
  bool _disposed = false;
  bool _active = false;
  DateTime? _lastMessage;
  SocketSnapshot? snapshot;
  SessionState state = SessionState.offline;
  String? error;
  bool get online => state == SessionState.online;

  void start() {
    if (_disposed || _active) return;
    _active = true;
    unawaited(_connect());
  }

  void pause() {
    _active = false;
    _drop();
    state = SessionState.paused;
    _emit();
  }

  void reconnect() {
    if (_disposed) return;
    _active = true;
    LocalNetworkAccess.retryPermission();
    _attempt = 0;
    _drop();
    unawaited(_connect());
  }

  Future<void> _connect() async {
    if (_disposed || !_active) return;
    final generation = ++_generation;
    state = SessionState.connecting;
    error = null;
    _emit();
    try {
      if (!isValidIpv4(host)) throw const FormatException('IP باید در شبکه محلی باشد');
      await LocalNetworkAccess.ensure();
    } catch (problem) {
      _lost(generation, networkError(problem));
      return;
    }
    if (_disposed || !_active || generation != _generation) return;
    final connector = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..findProxy = (_) => 'DIRECT';
    _connector = connector;
    var expired = false;
    final future = WebSocket.connect(
      Uri(scheme: 'ws', host: host, port: 81, path: '/').toString(),
      customClient: connector,
    );
    // WebSocket.connect cannot be cancelled by Future.timeout alone.
    unawaited(future.then((socket) {
      if (expired || generation != _generation || _disposed || !_active) {
        unawaited(socket.close());
      }
    }, onError: (Object _) {}));
    try {
      final socket = await future.timeout(const Duration(seconds: 4));
      if (_disposed || !_active || generation != _generation) {
        unawaited(socket.close());
        return;
      }
      _socket = socket;
      socket.pingInterval = const Duration(seconds: 10);
      _lastMessage = DateTime.now();
      _subscription = socket.listen(
        (data) => _receive(data, generation),
        onError: (Object error) => _lost(generation, networkError(error)),
        onDone: () => _lost(generation, 'ارتباط با دستگاه قطع شد'),
        cancelOnError: true,
      );
      // ONLINE is only set after receiving a valid SmartSocket snapshot.
      _watchdog = Timer.periodic(const Duration(seconds: 5), (_) {
        final last = _lastMessage;
        if (last == null || DateTime.now().difference(last).inSeconds > 20) {
          _lost(generation, 'مهلت دریافت وضعیت دستگاه تمام شد');
        }
      });
      socket.add(jsonEncode({'type': 'get_status'}));
    } catch (problem) {
      _lost(generation, networkError(problem));
    } finally {
      expired = true;
      connector.close(force: true);
      if (identical(_connector, connector)) _connector = null;
    }
  }

  void _receive(dynamic data, int generation) {
    if (_disposed || generation != _generation) return;
    try {
      if (data is! String || data.length > 8192) {
        throw const FormatException('پیام نامعتبر از دستگاه');
      }
      final decoded = jsonDecode(data);
      if (decoded is! Map<String, dynamic>) throw const FormatException('پیام نامعتبر');
      final type = decoded['type'];
      final id = decoded['request_id'];
      if (type == 'error') {
        final message = decoded['message'] as String? ?? 'فرمان رد شد';
        final pending = _pending.remove(id);
        pending?.timer.cancel();
        pending?.completer.completeError(Exception(message));
        error = message;
        _emit();
        return;
      }
      if (type != 'status' && type != 'ack') return;
      final next = SocketSnapshot.fromJson(decoded);
      // A host must not silently switch to a different physical device.
      if (snapshot != null && snapshot!.deviceId != next.deviceId) {
        throw const FormatException('شناسه برد در این IP تغییر کرده است');
      }
      snapshot = next;
      _lastMessage = DateTime.now();
      _attempt = 0;
      state = SessionState.online;
      error = null;
      if (type == 'ack') {
        final pending = _pending.remove(id);
        pending?.timer.cancel();
        pending?.completer.complete(next);
      }
      _emit();
    } catch (problem) {
      _lost(generation, networkError(problem));
    }
  }

  Future<SocketSnapshot> setRelay(bool on) => _command({'type': 'set_relay', 'on': on});

  Future<SocketSnapshot> configure({
    required String name,
    required String ssid,
    String? password,
  }) => _command({
    'type': 'set_config',
    'name': name,
    'wifi': {'ssid': ssid, if (password != null) 'password': password},
  });

  Future<SocketSnapshot> _command(Map<String, dynamic> data) {
    if (!online || _socket == null) {
      return Future.error(Exception('ابتدا به دستگاه متصل شوید'));
    }
    final id = '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
    final completer = Completer<SocketSnapshot>();
    final timer = Timer(const Duration(seconds: 5), () {
      _pending.remove(id);
      // State is NOT guessed on a timeout. The next snapshot is authoritative.
      completer.completeError(TimeoutException('تأیید فرمان دریافت نشد؛ وضعیت برد را بررسی کنید'));
    });
    _pending[id] = _Pending(completer, timer);
    try {
      _socket!.add(jsonEncode({...data, 'request_id': id}));
    } catch (problem) {
      _pending.remove(id);
      timer.cancel();
      completer.completeError(problem);
    }
    return completer.future;
  }

  void _lost(int generation, String message) {
    if (_disposed || !_active || generation != _generation) return;
    _drop();
    state = SessionState.offline;
    error = message;
    _emit();
    final seconds = min(15, 1 << min(_attempt++, 4));
    _retry = Timer(Duration(seconds: seconds), () => unawaited(_connect()));
  }

  void _drop() {
    ++_generation;
    _retry?.cancel();
    _watchdog?.cancel();
    _connector?.close(force: true);
    _connector = null;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.close());
    for (final pending in _pending.values) {
      pending.timer.cancel();
      pending.completer.completeError(Exception('ارتباط قطع شد؛ نتیجه فرمان را پس از اتصال بررسی کنید'));
    }
    _pending.clear();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _active = false;
    _drop();
    super.dispose();
  }
}

