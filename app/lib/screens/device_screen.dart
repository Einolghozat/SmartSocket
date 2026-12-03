import 'package:flutter/material.dart';
import '../models/socket_device.dart';
import '../services/device_api.dart';
import '../services/device_store.dart';
import '../services/socket_session.dart';
import '../widgets/bulb.dart';
import 'settings_panel.dart';

class DeviceScreen extends StatefulWidget {
  const DeviceScreen({super.key, required this.device, required this.store});
  final SocketDevice device;
  final DeviceStore store;
  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> with WidgetsBindingObserver {
  late SocketDevice _device;
  late SocketSession _session;
  bool _commandBusy = false;

  @override
  void initState() {
    super.initState();
    _device = widget.device;
    _session = SocketSession(_device.host)..start();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _session.start();
    } else {
      _session.pause();
    }
  }

  Future<void> _saveLocal(String name, String host) async {
    final next = _device.copyWith(name: name, host: host);
    await widget.store.upsert(next);
    if (!mounted) return;
    setState(() {
      if (next.host != _device.host) {
        _session.dispose();
        _session = SocketSession(next.host)..start();
        _commandBusy = false;
      }
      _device = next;
    });
  }

  Future<void> _addRouterDevice(SocketSnapshot status) async {
    if (!status.stationConnected || !isValidIpv4(status.stationIp)) return;
    if (widget.store.devices.any((d) => d.host == status.stationIp)) {
      showMessage(context, 'این IP قبلاً ثبت شده');
      return;
    }
    await widget.store.upsert(SocketDevice(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: _device.name, host: status.stationIp,
    ));
    if (mounted) showMessage(context, 'دستگاه اضافه شد');
  }

  Future<void> _toggle() async {
    final session = _session;
    final status = session.snapshot;
    if (!session.online || status == null || _commandBusy) return;
    setState(() => _commandBusy = true);
    try {
      await session.setRelay(!status.relay);
    } catch (error) {
      if (mounted) showMessage(context, networkError(error));
    } finally {
      if (mounted && identical(session, _session)) setState(() => _commandBusy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: ListenableBuilder(
      listenable: _session,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(_device.name),
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.power_settings_new_rounded), text: 'کنترل'),
            Tab(icon: Icon(Icons.tune_rounded), text: 'تنظیمات'),
          ]),
        ),
        body: Column(children: [
          _ConnectionBanner(session: _session),
          Expanded(child: TabBarView(children: [
            _control(context),
            SettingsPanel(
              key: ValueKey(_device.host),
              device: _device, session: _session,
              onSaveLocal: _saveLocal, onAddRouterDevice: _addRouterDevice,
            ),
          ])),
        ]),
      ),
    ),
  );

  Widget _control(BuildContext context) {
    final status = _session.snapshot;
    final online = _session.online;
    final on = online && (status?.relay ?? false);
    return LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: (constraints.maxHeight - 48).clamp(0.0, double.infinity).toDouble()),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(online ? (on ? 'پریز روشن است' : 'پریز خاموش است') : 'وضعیت پریز مشخص نیست',
            style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 36),
          Semantics(
            button: true, enabled: online && !_commandBusy,
            label: on ? 'خاموش کردن پریز' : 'روشن کردن پریز',
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              width: 220, height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? const Color(0xFF443B24) : const Color(0xFF1B2A33),
                border: Border.all(color: on ? const Color(0xFFFFD66E) : Colors.white12, width: 2),
                boxShadow: on ? [
                  BoxShadow(color: const Color(0xFFFFD66E).withValues(alpha: .2),
                    blurRadius: 55, spreadRadius: 8),
                ] : [],
              ),
              child: Material(
                color: Colors.transparent, shape: const CircleBorder(), clipBehavior: Clip.antiAlias,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: online && !_commandBusy ? _toggle : null,
                  child: Center(child: _commandBusy ? const CircularProgressIndicator() :
                      Bulb(on: on, size: 150)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
          Text(_device.host, textDirection: TextDirection.ltr,
            style: const TextStyle(color: Colors.white38)),
        ]),
      ),
    ));
  }
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner({required this.session});
  final SocketSession session;
  @override
  Widget build(BuildContext context) {
    final online = session.online;
    final connecting = session.state == SessionState.connecting;
    final color = online ? const Color(0xFF44DB9E) : connecting ? Colors.grey : Colors.redAccent;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(children: [
        StatusDot(color: color), const SizedBox(width: 8),
        Expanded(child: Text(
          online ? 'متصل' :
              connecting ? 'در حال اتصال…' : session.error ?? 'ارتباط متوقف است',
          style: TextStyle(color: color, fontSize: 12),
        )),
        if (!online) IconButton(
          onPressed: session.reconnect, tooltip: 'اتصال دوباره', icon: const Icon(Icons.refresh),
        ),
      ]),
    );
  }
}


