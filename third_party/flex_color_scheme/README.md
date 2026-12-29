# flex_color_scheme（本地补丁副本）

来自 pub.dev 的 `flex_color_scheme 8.4.0`，只保留 `lib/` 和 `LICENSE`。
`lib/src/flex_adaptive.dart` 与 `lib/src/flex_color_scheme.dart` 中对
`TargetPlatform` 的 switch 增加了 `default` 分支：鸿蒙版 Flutter 在枚举里增加了
`TargetPlatform.ohos`，原版 switch 无法穷尽，HAP 编译会失败；补丁将未知平台按 Android
处理。其他平台行为不变。
