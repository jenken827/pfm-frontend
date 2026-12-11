# 云坞（CloudDock）

pfm 的 Flutter 客户端（Android / iOS / Windows / macOS / Linux），以及随客户端分发的
BLAKE3 原生加速库。

**Web 端不在本仓库**：浏览器用的那套界面由 `pfm` 后端内置（`server/webui/`，原生
HTML/CSS/JS，`//go:embed` 打进二进制，没有构建步骤），和后端同一个仓库、同一次发布。
本仓库里的 `web/` 只是 Flutter 模板残留，产品不用它。

接口是 REST/JSON，服务端在 [`pfm`](https://github.com/jenken827/pfm)；应用侧 protobuf
数据结构在独立契约仓库 [`pfm-proto`](https://github.com/jenken827/pfm-proto)，本仓库以
`package:pfm_proto` 的形式按 tag 依赖（不 clone、不复制 proto 源）。

```
lib/            # 应用代码（blocs / pages / router / api / models …）
  api/          # HTTP 客户端与 proto3 JSON 编解码
  blocs/        # flutter_bloc 状态
  pages/        # 页面
native/         # BLAKE3 的 Rust 实现（dart:ffi 加速，可选）
test/           # widget / 单元测试
android|ios|macos|linux|windows   # 各平台工程
dev.sh          # 依赖 / 运行 / 构建 / 发布统一入口
```

## 依赖

| 组件 | 要求 |
|---|---|
| Flutter / Dart | Flutter 3.47+，Dart `^3.13.0`（统一用 `puro` 管理 SDK 版本） |
| pfm-proto | 按 git tag 取（`pubspec.yaml` 里的 `git: ref:`），不用 clone |
| Rust + Android NDK | 可选，只影响上传哈希吞吐（缺了就退回纯 Dart BLAKE3） |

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
./dev.sh native android   # 可选：构建 BLAKE3 原生库（host / android / android-multi）
./dev.sh all              # 依赖 → 代码生成 → 分析 → 构建
```

`build` / `all` 会自动把 `pubspec.yaml` 的版本号补成「语义版本 + 日期构建号」，并把交付包按
`clouddock_<版本>_<YYYYMMDD>-<短commit8>_<平台>.<扩展名>` 拷到 `release/`（该目录不进版本控制）。

推送前至少跑一遍分析；`.github/workflows/ci.yml` 在每次 push / PR 时跑 analyze 与 test，
与本地命令一致。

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
