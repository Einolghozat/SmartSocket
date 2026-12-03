import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/socket_device.dart';
import '../services/device_api.dart';
import '../services/socket_session.dart';
import '../widgets/bulb.dart';

class SettingsPanel extends StatefulWidget {
  const SettingsPanel({
    super.key, required this.device, required this.session,
    required this.onSaveLocal, required this.onAddRouterDevice,
  });
  final SocketDevice device;
  final SocketSession session;
  final Future<void> Function(String name, String host) onSaveLocal;
  final Future<void> Function(SocketSnapshot status) onAddRouterDevice;
  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  final _localForm = GlobalKey<FormState>();
  final _boardForm = GlobalKey<FormState>();
  late final TextEditingController _localName;
  late final TextEditingController _host;
  final _boardName = TextEditingController();
  final _ssid = TextEditingController();
  final _password = TextEditingController();
  bool _loadedBoard = false;
  bool _localBusy = false;
  bool _boardBusy = false;
  bool _adding = false;
  bool _replacePassword = false;
  bool _openNetwork = false;
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    _localName = TextEditingController(text: widget.device.name);
    _host = TextEditingController(text: widget.device.host);
    _hydrate();
    widget.session.addListener(_onStatus);
  }

  void _hydrate() {
    final status = widget.session.snapshot;
    if (status == null) return;
    _boardName.text = status.name;
    _ssid.text = status.ssid;
    _password.clear();
    _replacePassword = false;
    _openNetwork = false;
    _loadedBoard = true;
  }

  void _onStatus() {
    if (!mounted) return;
    setState(() {
      if (!_loadedBoard) _hydrate();
    });
  }

  @override
  void didUpdateWidget(SettingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      oldWidget.session.removeListener(_onStatus);
      widget.session.addListener(_onStatus);
      _loadedBoard = false;
      _hydrate();
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onStatus);
    for (final controller in [_localName, _host, _boardName, _ssid, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _saveLocal() async {
    if (!_localForm.currentState!.validate()) return;
    setState(() => _localBusy = true);
    try {
      await widget.onSaveLocal(_localName.text.trim(), _host.text.trim());
      if (mounted) showMessage(context, 'ذخیره شد');
    } catch (error) {
      if (mounted) showMessage(context, 'ذخیره نشد: $error');
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  Future<void> _saveBoard() async {
    if (!_boardForm.currentState!.validate()) return;
    setState(() => _boardBusy = true);
    final session = widget.session;
    try {
      await session.configure(
        name: _boardName.text.trim(),
        ssid: _ssid.text,
        password: _replacePassword ? (_openNetwork ? '' : _password.text) : null,
      );
      if (!mounted) return;
      setState(() => _hydrate());
      showMessage(context, 'تنظیمات ذخیره شد');
    } catch (error) {
      if (mounted) showMessage(context, networkError(error));
    } finally {
      if (mounted) setState(() => _boardBusy = false);
    }
  }

  String? _validateSsid(String? text) {
    final value = text ?? '';
    if (utf8.encode(value).length > 32 || value.contains('\u0000')) {
      return 'SSID باید حداکثر ۳۲ بایت باشد';
    }
    if (value.isNotEmpty && value != widget.session.snapshot?.ssid && !_replacePassword) {
      return 'برای شبکه جدید، تغییر رمز را فعال کنید';
    }
    return null;
  }

  String? _validatePassword(String? text) {
    if (!_replacePassword || _openNetwork || _ssid.text.isEmpty) return null;
    final value = text ?? '';
    final length = utf8.encode(value).length;
    if ((length >= 8 && length <= 63) || RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value)) {
      return null;
    }
    return 'رمز باید ۸ تا ۶۳ بایت یا ۶۴ رقم هگز باشد';
  }

  Future<void> _addRouterDevice(SocketSnapshot status) async {
    setState(() => _adding = true);
    try {
      await widget.onAddRouterDevice(status);
    } catch (error) {
      if (mounted) showMessage(context, 'افزودن IP ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final status = session.snapshot;
    final editable = session.online && !_boardBusy && !_localBusy;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _section('مشخصات دستگاه', Form(
          key: _localForm,
          child: Column(children: [
            TextFormField(
              controller: _localName, enabled: !_localBusy && !_boardBusy,
              decoration: const InputDecoration(labelText: 'نام نمایشی'),
              validator: validateDeviceName,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _host, enabled: !_localBusy && !_boardBusy,
              textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'آدرس IP'),
              validator: (value) => isValidIpv4(value ?? '') ? null : 'یک IPv4 معتبر وارد کنید',
            ),
            const SizedBox(height: 14),
            FilledButton.tonal(
              onPressed: _localBusy || _boardBusy ? null : _saveLocal,
              child: Text(_localBusy ? 'در حال ذخیره…' : 'ذخیره'),
            ),
          ]),
        )),
        const SizedBox(height: 16),
        _section('تنظیمات برد', !_loadedBoard ?
          const Text('به دستگاه متصل شوید') : Form(
          key: _boardForm,
          child: Column(children: [
            TextFormField(
              controller: _boardName, enabled: editable,
              decoration: const InputDecoration(labelText: 'نام دستگاه'),
              validator: validateDeviceName,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _ssid, enabled: editable,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'نام وای‌فای روتر (SSID)',
              ),
              validator: _validateSsid,
              onChanged: (value) {
                if (value != session.snapshot?.ssid && !_replacePassword) {
                  setState(() => _replacePassword = true);
                }
              },
            ),
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('تغییر رمز وای‌فای روتر'),
              value: _replacePassword,
              onChanged: editable ? (value) => setState(() => _replacePassword = value) : null,
            ),
            if (_replacePassword) ...[
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('شبکه بدون رمز'),
                value: _openNetwork,
                onChanged: editable ? (value) => setState(() => _openNetwork = value ?? false) : null,
              ),
              if (!_openNetwork) TextFormField(
                controller: _password, enabled: editable,
                textDirection: TextDirection.ltr,
                obscureText: !_showPassword,
                autocorrect: false, enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'رمز وای‌فای روتر',
                  suffixIcon: IconButton(
                    tooltip: 'نمایش / پنهان‌کردن رمز',
                    onPressed: () => setState(() => _showPassword = !_showPassword),
                    icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                  ),
                ),
                validator: _validatePassword,
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: editable ? _saveBoard : null,
              icon: const Icon(Icons.save_outlined),
              label: Text(_boardBusy ? 'در حال ارسال…' : 'ذخیره روی برد'),
            )),
          ]),
        ), action: IconButton(
          tooltip: 'بروزرسانی تنظیمات',
          onPressed: editable ? () => setState(_hydrate) : null,
          icon: const Icon(Icons.sync_rounded),
        )),
        const SizedBox(height: 16),
        if (status != null) _networkCard(status),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _networkCard(SocketSnapshot status) {
    final live = widget.session.online;
    final connected = live && status.stationConnected;
    final stateText = !live ? 'اطلاعات آخرین اتصال' :
      switch (status.stationState) {
        'connected' => 'متصل به روتر',
        'connecting' => 'در حال اتصال به روتر…',
        'failed' => 'اتصال به روتر ناموفق بود',
        'disconnected' => 'ارتباط با روتر قطع شد',
        _ => 'وای‌فای روتر تنظیم نشده است',
      };
    final reason = switch (status.stationError) {
      'network_not_found' => 'شبکه پیدا نشد',
      'connection_failed' => 'نام و رمز را بررسی کنید',
      'connection_timeout' => 'زمان اتصال تمام شد',
      'connection_lost' => 'ارتباط روتر از دست رفت',
      _ => '',
    };
    return _section('شبکه', Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(stateText, style: TextStyle(color: connected ? const Color(0xFF44DB9E) : Colors.white70)),
        if (reason.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(reason, style: const TextStyle(color: Colors.orangeAccent)),
        ),
        const SizedBox(height: 16),
        _info('وای‌فای برد', status.apSsid),
        _info('IP برد', status.apIp),
        _info('نام روتر', status.ssid.isEmpty ? '—' : status.ssid),
        _info('IP روتر', status.stationIp.isEmpty ? '—' : status.stationIp),
        _info('تعداد اتصالات', status.apClients.toString()),
        if (connected && isValidIpv4(status.stationIp)) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: status.stationIp));
              if (mounted) showMessage(context, 'IP روتر کپی شد');
            },
            icon: const Icon(Icons.copy_rounded), label: const Text('کپی IP روتر'),
          ),
          FilledButton.tonal(
            onPressed: _adding ? null : () => _addRouterDevice(status),
            child: Text(_adding ? 'در حال افزودن…' : 'افزودن دستگاه'),
          ),
        ],
      ],
    ));
  }

  Widget _info(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      const SizedBox(height: 4),
      SelectableText(value, textDirection: TextDirection.ltr),
    ]),
  );

  Widget _section(String title, Widget child, {Widget? action}) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
          if (action != null) action,
        ]),
        const SizedBox(height: 16),
        child,
      ]),
    ),
  );
}


