import 'package:flutter/material.dart';
import '../models/socket_device.dart';
import '../services/device_store.dart';

Future<void> showDeviceEditor(BuildContext context, DeviceStore store, {SocketDevice? device}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DeviceEditor(store: store, device: device),
    );

class _DeviceEditor extends StatefulWidget {
  const _DeviceEditor({required this.store, this.device});
  final DeviceStore store;
  final SocketDevice? device;
  @override
  State<_DeviceEditor> createState() => _DeviceEditorState();
}

class _DeviceEditorState extends State<_DeviceEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _host;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.device?.name ?? '');
    _host = TextEditingController(text: widget.device?.host ?? '192.168.4.1');
  }
  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.store.upsert(SocketDevice(
        id: widget.device?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: _name.text.trim(), host: _host.text.trim(),
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() { _saving = false; _error = 'ذخیره نشد: $error'; });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(widget.device == null ? 'افزودن دستگاه' : 'ویرایش دستگاه'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name, enabled: !_saving,
              decoration: const InputDecoration(labelText: 'نام دستگاه'),
              validator: validateDeviceName,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _host, enabled: !_saving,
              textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'آدرس IP', hintText: '192.168.4.1'),
              validator: (value) => isValidIpv4(value ?? '') ? null : 'یک IPv4 معتبر وارد کنید',
            ),
            if (_error != null) Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('انصراف')),
        FilledButton(onPressed: _saving ? null : _save,
          child: Text(_saving ? 'در حال ذخیره…' : 'ذخیره')),
      ],
    ),
  );
}


