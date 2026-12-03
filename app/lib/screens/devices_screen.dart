import 'package:flutter/material.dart';
import '../models/socket_device.dart';
import '../services/device_store.dart';
import '../services/device_transfer.dart';
import '../services/local_network_access.dart';
import '../widgets/bulb.dart';
import '../widgets/device_editor.dart';
import 'about_screen.dart';
import 'device_screen.dart';

enum _HeaderAction { exportDevices, importDevices, refresh, about }

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key, required this.store});
  final DeviceStore store;
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  DeviceStore get store => widget.store;
  bool _busy = false;

  Future<void> _open(SocketDevice device) async {
    if (_busy) return;
    store.setOnList(false);
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => DeviceScreen(device: device, store: store),
      ));
    } finally {
      store.setOnList(true);
    }
  }

  Future<void> _remove(SocketDevice device) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف دستگاه'),
        content: Text('«${device.name}» از فهرست حذف شود؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await store.remove(device.id);
    } catch (error) {
      if (mounted) showMessage(context, 'حذف نشد: $error');
    }
  }

  Future<void> _onMenu(_HeaderAction action) async {
    if (_busy) return;
    if (action == _HeaderAction.about) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const AboutScreen(),
      ));
      return;
    }
    if (action == _HeaderAction.refresh) {
      LocalNetworkAccess.retryPermission();
      await store.refresh();
      return;
    }
    if (!store.storageReady) return;
    setState(() => _busy = true);
    store.setOnList(false);
    try {
      if (action == _HeaderAction.exportDevices) {
        final saved = await DeviceTransfer.exportDevices(store.devices);
        if (saved && mounted) showMessage(context, 'فایل ذخیره شد');
      } else {
        final devices = await DeviceTransfer.importDevices();
        if (devices == null || !mounted) return;
        final added = await store.importDevices(devices);
        if (mounted) {
          final skipped = devices.length - added;
          showMessage(context, '$added دستگاه اضافه شد؛ $skipped تکراری');
        }
      }
    } catch (error) {
      if (mounted) {
        final message = error is FormatException ? error.message : error.toString();
        showMessage(context, 'عملیات انجام نشد: $message');
      }
    } finally {
      store.setOnList(true);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        leading: const Center(child: Bulb(on: true, size: 40)),
        title: const Text('دستگاه‌ها'),
        actions: [
          if (_busy) const Padding(
            padding: EdgeInsets.all(16),
            child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          PopupMenuButton<_HeaderAction>(
            enabled: !_busy,
            tooltip: 'منوی برنامه',
            icon: const Icon(Icons.more_vert),
            onSelected: _onMenu,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _HeaderAction.exportDevices,
                enabled: store.storageReady,
                child: const ListTile(
                  leading: Icon(Icons.file_upload_outlined),
                  title: Text('خروجی دستگاه‌ها'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _HeaderAction.importDevices,
                enabled: store.storageReady,
                child: const ListTile(
                  leading: Icon(Icons.file_download_outlined),
                  title: Text('ورود دستگاه‌ها'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: _HeaderAction.refresh,
                enabled: !store.loading,
                child: const ListTile(
                  leading: Icon(Icons.refresh_rounded),
                  title: Text('بررسی دوباره'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: _HeaderAction.about,
                child: ListTile(
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text('درباره برنامه'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: !store.storageReady || _busy ? null : () => showDeviceEditor(context, store),
        icon: const Icon(Icons.add_rounded), label: const Text('افزودن دستگاه'),
      ),
      body: store.loading ? const Center(child: CircularProgressIndicator()) :
          store.storageError != null ? Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(store.storageError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: store.initialize, child: const Text('تلاش دوباره')),
            ]),
          )) : RefreshIndicator(
        onRefresh: () {
          if (_busy) return Future<void>.value();
          LocalNetworkAccess.retryPermission();
          return store.refresh();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            if (store.devices.isEmpty) ...[
              const SizedBox(height: 40),
              const Bulb(on: false, size: 100),
              const SizedBox(height: 20),
              const Text('دستگاهی اضافه نشده', textAlign: TextAlign.center),
            ],
            for (final device in store.devices) Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _DeviceCard(
                device: device, health: store.health(device.id),
                onTap: () => _open(device),
                onEdit: () {
                  if (!_busy) showDeviceEditor(context, store, device: device);
                },
                onDelete: () => _remove(device),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}


class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device, required this.health, required this.onTap,
    required this.onEdit, required this.onDelete,
  });
  final SocketDevice device;
  final DeviceHealth health;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final online = health.reachability == Reachability.online;
    final checking = health.reachability == Reachability.checking;
    final color = checking ? Colors.grey : online ? const Color(0xFF44DB9E) : Colors.redAccent;
    final label = checking ? 'در حال بررسی' : online ? 'در دسترس' : 'در دسترس نیست';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(24), onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
          child: Row(children: [
            Bulb(on: online && (health.snapshot?.relay ?? false)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(device.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Row(children: [
                Tooltip(message: health.error ?? label, child: StatusDot(color: color)),
                const SizedBox(width: 8),
                Flexible(child: Text(device.host, textDirection: TextDirection.ltr,
                  style: const TextStyle(color: Colors.white60))),
              ]),
            ])),
            PopupMenuButton<String>(
              tooltip: 'گزینه‌های دستگاه',
              onSelected: (action) => action == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('ویرایش')),
                PopupMenuItem(value: 'delete', child: Text('حذف')),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}



