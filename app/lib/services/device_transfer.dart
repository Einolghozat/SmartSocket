import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../models/socket_device.dart';
import 'device_archive.dart';

class DeviceTransfer {
  static Future<bool> exportDevices(List<SocketDevice> devices) async {
    final bytes = DeviceArchive.encode(devices);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    // file_picker 12 writes the bytes on every platform and returns a URI.
    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'ذخیره دستگاه‌های SmartSocket',
      fileName: 'SmartSocket-$stamp.${DeviceArchive.extension}',
      type: FileType.any,
      mimeType: 'application/octet-stream',
      bytes: bytes,
    );
    return savedUri != null;
  }

  static Future<List<SocketDevice>?> importDevices() async {
    // Let the system show custom-extension documents, then validate the file.
    final file = await FilePicker.pickFile(
      dialogTitle: 'انتخاب فایل دستگاه‌های SmartSocket',
      type: FileType.any,
    );
    if (file == null) return null;
    if (!file.name.toLowerCase().endsWith('.${DeviceArchive.extension}')) {
      throw const FormatException('فایل با پسوند .ssdevices انتخاب کنید');
    }
    final knownSize = file.lengthSync();
    if (knownSize != null && knownSize > DeviceArchive.maxBytes) {
      throw const FormatException('حجم فایل باید حداکثر یک مگابایت باشد');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (builder.length + chunk.length > DeviceArchive.maxBytes) {
        throw const FormatException('حجم فایل بیش از حد مجاز است');
      }
      builder.add(chunk);
    }
    return DeviceArchive.decode(builder.takeBytes());
  }
}

