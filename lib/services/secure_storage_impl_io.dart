import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart' as upstream;
import 'package:flutter_secure_storage_ohos/flutter_secure_storage_ohos.dart'
    as ohos;

final bool _isOhos = Platform.operatingSystem == 'ohos';

Future<String?> platformSecureRead(String key) {
  if (_isOhos) return ohos.FlutterSecureStorage().read(key: key);
  return upstream.FlutterSecureStorage().read(key: key);
}

Future<void> platformSecureWrite(String key, String value) {
  if (_isOhos) return ohos.FlutterSecureStorage().write(key: key, value: value);
  return upstream.FlutterSecureStorage().write(key: key, value: value);
}
