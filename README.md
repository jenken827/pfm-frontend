# 云坞（CloudDock）

pfm 的 Flutter 客户端（Android / iOS / HarmonyOS NEXT / Windows / macOS / Linux），以及可选的
BLAKE3 原生加速库；鸿蒙包内的 SQLite 使用单独编译的原生库。HarmonyOS 仅支持 NEXT 5.x 及以上
（API 17+）；4.x 及更早系统请使用 Android APK。

**Web 端不在本仓库**：浏览器用的那套界面由 `pfm` 后端内置（`server/webui/`，原生
HTML/CSS/JS，`//go:embed` 打进二进制，没有构建步骤），和后端同一个仓库、同一次发布。
本仓库里的 `web/` 只是 Flutter 模板残留，产品不用它。

接口是 REST/JSON，服务端在 [`pfm`](https://github.com/jenken827/pfm)；应用侧 protobuf
数据结构在独立契约仓库 [`pfm-proto`](https://github.com/jenken827/pfm-proto)，本仓库以
`package:pfm_proto` 的形式按 tag 依赖（不 clone、不复制 proto 源）。

> **这是客户端仓库，不包含服务端，也不提供公共托管服务。** 使用前需要自行部署
> [`pfm`](https://github.com/jenken827/pfm) 服务端，并在应用中连接自己的服务器。

```
lib/            # 应用代码（blocs / pages / router / api / models …）
  api/          # HTTP 客户端与 proto3 JSON 编解码
  blocs/        # flutter_bloc 状态
  pages/        # 页面
native/         # BLAKE3 的 Rust 实现（dart:ffi 加速，可选）与 OHOS 用的 SQLite 源码
test/           # widget / 单元测试
android|ios|ohos|macos|linux|windows   # 各平台工程
dev.sh          # 依赖 / 运行 / 构建 / 发布统一入口
```

## 依赖

| 组件 | 要求 |
|---|---|
| Flutter / Dart | Flutter 3.47+，Dart `^3.13.0`（统一用 `puro` 管理 SDK 版本） |
| pfm-proto | 按 git tag 取（`pubspec.yaml` 里的 `git: ref:`），不用 clone |
| Rust + Android NDK | 可选，只影响上传哈希吞吐（缺了就退回纯 Dart BLAKE3） |
| Flutter OHOS + HarmonyOS SDK | 仅构建鸿蒙 HAP 时需要；`OHOS_FLUTTER` 指向 OHOS 版 Flutter 的 `bin/flutter`，SDK 通过 `HOS_SDK_HOME` / `OHOS_SDK_HOME` / `DEVECO_SDK_HOME` 提供 |

```bash
puro flutter pub get          # 或 ./dev.sh get
```

## 常用命令

```bash
./dev.sh get              # 拉依赖
./dev.sh gen-l10n         # 生成 l10n
./dev.sh build_runner     # 生成路由 / Hive 适配器等 *.g.dart
./dev.sh analyze          # 静态检查（必须 No issues found）
./dev.sh test             # widget / 单元测试
./dev.sh run              # 跑起来（可指定设备）
./dev.sh build android    # 构建 APK；产物另拷一份到 release/
./dev.sh build ohos       # 构建 HarmonyOS HAP（需要 OHOS_FLUTTER / HarmonyOS SDK）
./dev.sh sign-ohos        # 给未签名 HAP 手动签名（需 ohos/.sign/ 下的 AGC 材料）
./dev.sh native android   # 可选：构建 BLAKE3 原生库（host / android / android-multi / ohos / sqlite-ohos）
./dev.sh all              # 依赖 → 代码生成 → 分析 → 构建
```

`build` / `all` 会自动把 `pubspec.yaml` 的版本号补成「语义版本 + 日期构建号」，并把交付包按
`clouddock_<版本>_<YYYYMMDD>-<短commit8>_<平台>.<扩展名>` 拷到 `release/`（该目录不进版本控制）。

推送前至少跑一遍分析；`.github/workflows/ci.yml` 在每次 push / PR 时跑 analyze 与 test，
与本地命令一致。

## HarmonyOS NEXT（OHOS）构建

鸿蒙端使用 Flutter OHOS 版，产出 Stage 模型 `.hap`，仅支持 HarmonyOS NEXT 5.x 及以上
（API 17+），4.x 及更早系统继续使用 Android APK。

```bash
export OHOS_FLUTTER=/path/to/flutter/bin/flutter      # OHOS 版 Flutter
export HOS_SDK_HOME=/path/to/command-line-tools/sdk   # 或 OHOS_SDK_HOME / DEVECO_SDK_HOME
bash dev.sh build ohos
```

- 需要 HarmonyOS Command Line Tools（或 DevEco Studio 自带工具链）与 JDK 17+；
  `ohpm`、`hvigorw`、`hdc`、`node` 应在 `PATH` 中。
- `build_ohos` 会用 OHOS Flutter 自动执行 `pub get`；环境变量 `PUB_HOSTED_URL` 只影响
  这一次解析（默认仍用 pub.dev，避免共享仓库的 `pubspec.lock` 漂移）。它会改写
  `.dart_tool/package_config.json`，之后跑普通 `analyze` / `test` 前先执行 `bash dev.sh get`。
- 可选的 BLAKE3 原生库用 `bash dev.sh native ohos` 或 `bash native/build_native.sh ohos`
  构建，需要已安装 `aarch64-unknown-linux-ohos` 的 Rust target；缺 Rust 或原生工具链时
  自动退回纯 Dart 哈希。
- 鸿蒙 HAP 里的 SQLite 不使用 Dart `sqlite3` 包的预编译库（其把 OHOS 当成 Linux，下载的是
  glibc 版本），而是用 `native/sqlite` 的源码经 OHOS LLVM 编译；`build ohos` 会在签名前替换进去。
  详见 [`native/sqlite/README.md`](native/sqlite/README.md)。
- 没有签名材料时做编译验证：`OHOS_CODESIGN=0 bash dev.sh build ohos`，产物在
  `build/ohos/hap/`，不能安装到真机。

### 签名与安装

真机安装必须使用华为 AGC 签发的证书与 Profile，OpenHarmony 社区默认调试证书不被 NEXT
信任。`hdc` 本地安装只接受**调试证书 + 调试 Profile**（Profile 需加入设备 UDID，且
`bundle-name` 与 `ohos/AppScope/app.json5` 的 `bundleName` 一致）；发布证书/Profile 只用于
AGC 分发。项目包名为 `com.shifangyuan.pfm`。

```bash
OHOS_CODESIGN=0 bash dev.sh build ohos   # 产出未签名 HAP
bash dev.sh sign-ohos                    # 读取 ohos/.sign/manual-sign.json，输出到 release/
```

`ohos/.sign/` 不入库。把 `.p12`、`.cer`、`.p7b` 放进去，并创建
`manual-sign.json`（相对路径，含明文密码，`chmod 600`）：

```json
{
  "keystore": "debug.p12",
  "keystorePassword": "***",
  "keyAlias": "debug",
  "keyPassword": "***",
  "certificate": "debug.cer",
  "profile": "debug.p7b"
}
```

`sign-ohos` 直接调用 SDK 的 `hap-sign-tool.jar`（默认按 `HOS_SDK_HOME` 查找，可用
`OHOS_SIGN_TOOL` 覆盖）。签名前会校验 Profile 的 `bundle-name` 与 HAP 的 `bundleName`，
不一致直接失败；Profile 是发布类型时会提示 `hdc` 通常只接受调试 Profile。最终安装包请走
`build ohos`（内部用 `OHOS_SIGN_CONFIG` 签名）或 `sign-ohos`：SQLite 替换发生在签名前，
DevEco Studio 的自动签名不会执行这一步；`sign-ohos` 也不读取 DevEco 生成的加密
`ohos/.sign/sign-config.json5`。

`READ_IMAGEVIDEO` 是受限权限，Profile 的 `acls.allowed-acls` 必须包含它；否则 `hdc install`
会在授权阶段以 `9568289` 失败。需要相册自动备份时，在 AGC 的调试 Profile 中加入该受限权限。

### 平台差异与已知限制

- 权限：`INTERNET`、`GET_NETWORK_INFO`、`READ_IMAGEVIDEO`；不申请写入相册。
  `network_config.json` 允许明文 HTTP，便于连接自建服务；只使用 HTTPS 时可关闭。
- 未适配或降级的功能：通讯录备份、短信/通话记录/录音备份、iOS/Android 后台保活与本地通知、
  应用内视频播放（改为提示 + 外部播放器）、整目录上传、打开已下载文件。相册备份首版只备份图片；
  鸿蒙端只备份本地可读图片，不申请云相册权限，媒体库计数中当前应用不可读的资源会被跳过。
- 鸿蒙文件选择器返回的是应用缓存副本；鸿蒙上的相册备份与文件选择缓存副本在上传成功后删除。
  其它平台仍使用 `file_picker`；不要全局换用 `file_selector`（Android 实现会把整个文件读入内存）。
  由于首版不能打开已下载文件，下载文件仅保留在应用私有下载目录。
- 鸿蒙专用依赖：`flutter_secure_storage_ohos`、`url_launcher_ohos`、`webview_flutter_ohos`、
  `file_selector_harmonyos`、`share_plus_ohos`、`package_info_plus_harmonyos`、
  `path_provider` 的 OHOS 适配分支。
- 鸿蒙安全存储统一通过 `lib/services/secure_storage.dart` 的 `AppSecureStorage`：上游
  `flutter_secure_storage` 的 Dart 层选择平台时未覆盖 OHOS，因此鸿蒙实现直接使用
  `flutter_secure_storage_ohos`，其它平台仍走上游。业务代码不要直接构造上游的
  `FlutterSecureStorage`。
- `sqlite3` 原生库：鸿蒙使用 `native/sqlite` 自编版本；Android / iOS / Linux / Windows / macOS
  继续使用 `sqlite3` 包按平台下载的预编译库。
- 兼容固定与本地补丁：`hive_ce_flutter` 固定 2.3.4、`talker_flutter` 固定 5.3.0（更新版本会
  引入未覆盖 OHOS 的 `material_ui`/`cupertino_ui`）；`third_party/flex_color_scheme` 给
  `TargetPlatform` switch 补默认分支；`third_party/file_selector_harmonyos` 修正大小写不一致的
  `.ets` 文件名，并去掉把选中文件整块读入内存的逻辑。该包的 Pigeon 生成文件
  `lib/src/file_selector_api.g.dart` 是上游随包源码，`third_party/.gitignore` 已加例外，必须入库。
  升级这些依赖前先确认 Android/Web 与 HAP 都能构建。
- 共享 Dart 代码用 `isOhos()` 判断平台，不直接引用 `TargetPlatform.ohos`。

## 应用介绍（应用市场文案）

以下文案可直接用于应用商店 / 开发者平台，说明这是一个**开源客户端**，使用前需要自行部署服务端。

### 中文

**简短介绍**

云坞（CloudDock）是一个开源的个人文件管理客户端，需要连接你自行部署的 PFM 服务端使用，不提供公共存储空间或托管服务。

**详细介绍**

云坞（CloudDock）是一个开源的个人文件管理客户端，不是开箱即用的公共网盘，也不提供公共存储空间或托管服务。本应用仅为客户端，需要配合你自行部署的 PFM 服务端使用；首次打开应用时，请先填写你的服务器地址并登录，没有服务端时无法使用文件管理功能。

连接服务端后，云坞可以把分布在不同存储介质里的文件统一到一个虚拟目录中：上传、浏览、搜索、预览和分享文件，通过服务端提供的 WebDAV 挂载到其他设备，并在后台完成离线下载和备份。云盘只是存放字节的介质，目录、标签、历史版本和回收站都由 PFM 服务端维护，数据与文件始终由你掌控。

客户端与服务端均为开源项目（AGPL-3.0）：

客户端源码：https://github.com/jenken827/pfm-frontend  
服务端源码：https://github.com/jenken827/pfm

### English

**Short description**

CloudDock is an open-source personal file manager client. It requires your own self-hosted PFM server; no public storage or hosted service is provided.

**Full description**

CloudDock is an open-source personal file manager client. It is not a ready-to-use public cloud drive and does not provide public storage or a hosted service. The app is only the client and must be used with a PFM server that you deploy yourself. On first launch, enter your server address and sign in; without a server, file management features cannot be used.

Once connected, CloudDock brings files from different storage providers into one virtual directory: upload, browse, search, preview and share files, mount directories over the server's WebDAV endpoint, and run offline downloads and backups in the background. Cloud drives only store the bytes; the directory tree, tags, version history and recycle bin are managed by your PFM server, and your files stay yours.

Both client and server are open source (AGPL-3.0):

Client source: https://github.com/jenken827/pfm-frontend  
Server source: https://github.com/jenken827/pfm

## 与后端、proto 契约的关系

- **proto 是独立契约，既不属于本仓库，也不属于后端**：`.proto` 源、生成的 Go 结构 / GORM
  实体 / Dart 包都在 `pfm-proto` 里生成并入库。本仓库只依赖它发布的 `dart/` 子包（`pubspec.yaml`
  的 `ref` 取 tag，实际 commit 钉在 `pubspec.lock`）；不 clone、不放 `.proto`、不手写生成代码。
- **接口是 REST/JSON，字段名按 proto3 JSON 口径**（`driver_id` ↔ `driverId`），解析走
  `mergeFromProto3Json`。新增或改动页面时先 `curl` 一遍真实接口，再写视图与测试。
- **改协议的顺序**：`pfm-proto` 改 `.proto` → 发新 tag → 本仓库升 `pubspec.yaml` 的 `ref`
  → 后端升 `go.mod`。
- 后端的架构、接口约定与部署见 `pfm` 仓库的 README。

## 许可

AGPL-3.0（见 `pfm` 仓库的 LICENSE）。
