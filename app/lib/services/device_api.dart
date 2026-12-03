import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../models/socket_device.dart';
import 'local_network_access.dart';

class DeviceApi {
  Future<SocketSnapshot> status(String host) async {
    if (!isValidIpv4(host)) throw const FormatException('IP باید در شبکه محلی باشد');
    await LocalNetworkAccess.ensure();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3)
      ..findProxy = (_) => 'DIRECT';
    try {
      return await (() async {
        final request = await client.getUrl(Uri(
          scheme: 'http', host: host, port: 80, path: '/api/status',
        ));
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        final response = await request.close();
        if (response.statusCode != 200) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        // Bound memory even if an IP points to an unrelated server.
        final bytes = <int>[];
        await for (final chunk in response) {
          bytes.addAll(chunk);
          if (bytes.length > 8192) {
            throw const FormatException('پاسخ بیش از اندازه بزرگ است');
          }
        }
        final data = jsonDecode(utf8.decode(bytes));
        if (data is! Map<String, dynamic>) {
          throw const FormatException('پاسخ نامعتبر');
        }
        return SocketSnapshot.fromJson(data);
      })().timeout(const Duration(seconds: 3));
    } finally {
      client.close(force: true);
    }
  }
}

String networkError(Object error) {
  if (error is TimeoutException) return 'مهلت پاسخ تمام شد';
  if (error is FormatException) return error.message.toString();
  if (error is SocketException) return 'دستگاه در شبکه در دسترس نیست';
  if (error is WebSocketException) return 'ارتباط زنده برقرار نشد';
  if (error is HttpException) return 'پاسخ HTTP دستگاه نامعتبر است';
  return error.toString().replaceFirst('Exception: ', '');
}

