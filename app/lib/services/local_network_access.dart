import 'dart:io';
import 'package:flutter/services.dart';

/// Android 17 / target SDK 37 adds a LAN runtime permission.
/// iOS displays its own local-network prompt on the first socket connection.
class LocalNetworkAccess {
  static const _channel = MethodChannel('smart_socket/local_network');
  static Future<void>? _request;
  static bool _denied = false;

  static Future<void> ensure() {
    if (!Platform.isAndroid) return Future.value();
    if (_denied) return Future.error(Exception(
      'دسترسی شبکه محلی رد شده است؛ دسترسی را در تنظیمات برنامه فعال کنید',
    ));
    return _request ??= _ask().whenComplete(() => _request = null);
  }

  static Future<void> _ask() async {
    try {
      final granted = await _channel.invokeMethod<bool>('ensurePermission') ?? false;
      if (!granted) {
        _denied = true;
        throw Exception('برای کنترل پریز، دسترسی به شبکه محلی لازم است');
      }
    } on MissingPluginException {
      throw Exception('فایل MainActivity پروژه نصب نشده است؛ راهنمای آماده‌سازی app را بخوانید');
    }
  }

  static void retryPermission() => _denied = false;
}

