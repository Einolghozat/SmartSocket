import 'dart:convert';
import 'dart:typed_data';
import '../models/socket_device.dart';

/// SmartSocket binary device exchange format. No JSON or Wi-Fi credentials.
class DeviceArchive {
  static const extension = 'ssdevices';
  static const maxBytes = 1024 * 1024;
  static const maxDevices = 1000;
  static const _magic = [0x53, 0x53, 0x44, 0x56]; // SSDV
  static const _formatVersion = 1;

  static Uint8List encode(List<SocketDevice> devices) {
    if (devices.length > maxDevices) {
      throw const FormatException('حداکثر ۱۰۰۰ دستگاه در هر فایل مجاز است');
    }
    final builder = BytesBuilder(copy: false)..add(_magic);
    void u16(int value) {
      final data = ByteData(2)..setUint16(0, value, Endian.big);
      builder.add(data.buffer.asUint8List());
    }
    u16(_formatVersion);
    u16(0); // Reserved flags.
    final count = ByteData(4)..setUint32(0, devices.length, Endian.big);
    builder.add(count.buffer.asUint8List());
    for (final device in devices) {
      if (validateDeviceName(device.name) != null || !isValidIpv4(device.host)) {
        throw const FormatException('نام یا IP دستگاه نامعتبر است');
      }
      for (final field in [device.name, device.host]) {
        final bytes = utf8.encode(field);
        u16(bytes.length);
        builder.add(bytes);
      }
    }
    final body = builder.takeBytes();
    if (body.length + 4 > maxBytes) {
      throw const FormatException('اندازه فایل بیش از حد مجاز است');
    }
    final crc = ByteData(4)..setUint32(0, _crc32(body), Endian.big);
    return (BytesBuilder(copy: false)
      ..add(body)..add(crc.buffer.asUint8List())).takeBytes();
  }

  static List<SocketDevice> decode(Uint8List bytes) {
    if (bytes.length < 16 || bytes.length > maxBytes) {
      throw const FormatException('اندازه فایل دستگاه‌ها نامعتبر است');
    }
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) {
        throw const FormatException('این فایل متعلق به SmartSocket نیست');
      }
    }
    if (data.getUint16(4, Endian.big) != _formatVersion ||
        data.getUint16(6, Endian.big) != 0) {
      throw const FormatException('نسخه قالب فایل پشتیبانی نمی‌شود');
    }
    final end = bytes.length - 4;
    if (_crc32(Uint8List.sublistView(bytes, 0, end)) != data.getUint32(end, Endian.big)) {
      throw const FormatException('فایل ناقص یا خراب است');
    }
    final count = data.getUint32(8, Endian.big);
    if (count > maxDevices) {
      throw const FormatException('تعداد دستگاه‌ها بیش از حد مجاز است');
    }
    var offset = 12;
    String text(int maxLength) {
      if (offset + 2 > end) throw const FormatException('فایل ناقص است');
      final length = data.getUint16(offset, Endian.big);
      offset += 2;
      if (length == 0 || length > maxLength || offset + length > end) {
        throw const FormatException('اطلاعات دستگاه در فایل نامعتبر است');
      }
      final value = utf8.decode(Uint8List.sublistView(bytes, offset, offset + length));
      offset += length;
      return value;
    }
    final devices = <SocketDevice>[];
    for (var i = 0; i < count; i++) {
      final name = text(96).trim();
      final host = text(15);
      if (validateDeviceName(name) != null || !isValidIpv4(host)) {
        throw const FormatException('نام یا IP نامعتبر در فایل دستگاه‌ها');
      }
      devices.add(SocketDevice(id: 'archive-$i', name: name, host: host));
    }
    if (offset != end) throw const FormatException('داده اضافی در فایل وجود دارد');
    return devices;
  }

  static int _crc32(Uint8List bytes) {
    var crc = 0xffffffff;
    for (final byte in bytes) {
      crc ^= byte;
      for (var bit = 0; bit < 8; bit++) {
        crc = (crc >>> 1) ^ ((crc & 1) == 1 ? 0xedb88320 : 0);
      }
    }
    return (crc ^ 0xffffffff) & 0xffffffff;
  }
}

