import 'dart:io';

import 'package:flutter/foundation.dart';

bool isDesktop() {
  return !kIsWeb &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
}

/// 是否为 HarmonyOS NEXT。
///
/// 不直接写 `TargetPlatform.ohos`：普通 Flutter 没有该枚举项，普通平台的
/// analyze/test 会编译失败；按平台名的字符串判断在普通与 OHOS Flutter 上都成立。
bool isOhos() {
  return !kIsWeb && defaultTargetPlatform.name == 'ohos';
}

bool isMobile() {
  return !kIsWeb &&
      (Platform.isAndroid || Platform.isIOS || isOhos());
}

bool isWeb() {
  return kIsWeb;
}
