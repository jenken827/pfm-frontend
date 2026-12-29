# file_selector_harmonyos（本地补丁副本）

来自 pub.dev 的 `file_selector_harmonyos 1.1.0`，只保留 `lib/`、`ohos/` 和必需的包元数据。

上游把 `ohos/src/main/ets/plugin/FIleSelectorUtil.ets` 的首字母写成了大写 `I`，
而 `FileSelectorApiImpl.ets` 里按 `FileSelectorUtil` 引用。Linux 的大小写敏感文件系统上
Hvigor/Rollup 找不到模块，HAP 编译因此失败。本副本把文件名改为 `FileSelectorUtil.ets`。

另外，`FileSelectorApiImpl.ets` 的 `readFileContent()` 原来会把选中的文件整块读进
`ArrayBuffer`。本项目上传的可能是 GB 级文件，整块读入会 OOM；本副本只读取元数据，
`bytes` 留空，Dart 侧只用 `path`（缓存副本）流式读取。

调用方必须使用 `XFile.path`。由于 `XFile.fromData` 的 bytes 是空数组，调用
`readAsBytes()` / `openRead()` 会得到空内容，而不是缓存文件的内容。

本项目只在 `isOhos()` 分支使用该插件；其它平台继续使用 `file_picker`（Android 的
`file_selector` 实现同样会把整个文件读入内存后再写缓存）。
