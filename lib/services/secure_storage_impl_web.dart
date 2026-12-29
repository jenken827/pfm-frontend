import 'package:flutter_secure_storage/flutter_secure_storage.dart';

Future<String?> platformSecureRead(String key) =>
    FlutterSecureStorage().read(key: key);

Future<void> platformSecureWrite(String key, String value) =>
    FlutterSecureStorage().write(key: key, value: value);
