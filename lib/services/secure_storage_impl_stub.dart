Future<String?> platformSecureRead(String key) {
  throw UnsupportedError('secure storage is not supported on this platform');
}

Future<void> platformSecureWrite(String key, String value) {
  throw UnsupportedError('secure storage is not supported on this platform');
}
