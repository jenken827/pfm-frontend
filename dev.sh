#!/usr/bin/bash

set -e

# 显示帮助信息
show_help() {
    cat << EOF
用法: $0 [选项] [平台]

选项:
  get          获取 Flutter 依赖包
  add          添加 Flutter 依赖包（puro flutter pub add）
  run          运行 Flutter 应用（puro flutter run），可指定设备
  run-ohos     用鸿蒙版 Flutter 运行应用（可指定设备）
  sign-ohos    给未签名 HAP 手动签名（读取 ohos/.sign/manual-sign.json）
  clean        清理 Flutter 构建缓存
  icon         执行 flutter_launcher_icons 图标生成
  splash       执行 flutter_native_splash 启动页生成
  build_runner 执行 build_runner 代码生成
  gen-l10n     生成 l10n 本地化代码
  analyze      运行 flutter analyze 静态检查
  native       构建 BLAKE3 原生库（可选加速；host / android / android-multi / clean）
  build        执行 Flutter 构建（会自动更新构建号）
  all          执行所有任务（默认行为）
  help         显示此帮助信息

平台 (仅用于 build 和 all 命令):
  android      构建 Android APK
  ios          构建 iOS
  windows      构建 Windows 应用
  macos        构建 macOS 应用
  linux        构建 Linux 应用
  web          构建 Web 应用
  ohos         构建 HarmonyOS HAP（需设置 OHOS_FLUTTER）
  apk          Android APK 的别名
  appbundle    构建 Android App Bundle

示例:
  $0 get                     # 获取依赖包
  $0 add <package_name>      # 添加依赖包
  $0 run                     # 运行应用（默认设备）
  $0 run windows             # 运行应用（Windows设备）
  $0 run chrome              # 运行应用（Chrome浏览器）
  $0 run-ohos                # 用鸿蒙版 Flutter 运行
  $0 icon                    # 只生成应用图标
  $0 splash                  # 只生成启动页
  $0 build_runner            # 只运行代码生成
  $0 build android           # 只构建 Android APK
  $0 build windows           # 只构建 Windows 应用
  $0 build apk               # 构建Android APK（apk是android的别名）
  $0 build ohos              # 构建 HarmonyOS HAP（需 OHOS_FLUTTER）
  $0 sign-ohos               # 给未签名 HAP 手动签名
  $0 all android             # 执行所有任务并构建 Android APK
  $0 all                     # 执行所有任务（默认构建 Android APK）
  $0                         # 默认执行所有任务

环境变量:
  OHOS_FLUTTER       鸿蒙版 Flutter 的可执行文件路径（…/flutter_flutter/bin/flutter），
                     构建 / 运行 ohos 时必填；该 SDK 与 puro 管理的普通 Flutter 分开
  OHOS_CODESIGN      设为 0 时只产出未签名 HAP（仅编译验证，不能安装）；
                     默认用 OHOS_SIGN_CONFIG 手动签名
  OHOS_SIGN_CONFIG   手动签名配置，默认 ohos/.sign/manual-sign.json
  OHOS_SIGN_TOOL     hap-sign-tool.jar 路径；默认取 HOS_SDK_HOME 下的 SDK
  HOS_SDK_HOME       HarmonyOS SDK 根目录（签名时用来查找 hap-sign-tool.jar）

注意:
  - 只有在执行 'build' 或 'all' 命令时才会自动更新构建号
  - 如果不指定平台，默认构建 Android APK
  - 'add' 命令支持添加多个包，如: $0 add dio hive
  - 鸿蒙构建还需要 HarmonyOS SDK / ohpm / hvigor / hdc；本脚本只负责调用
    OHOS_FLUTTER 并整理产物，不替调用方安装 SDK
  - 鸿蒙 HAP 会先用 native/sqlite 编译的 libsqlite3.so 替换 Dart 原生资产，再签名
EOF
}

# 构建标识：<构建日期>-<短 commit>，构建期注入 About 页（源码里不放占位符）
BUILD_ID="$(date +%Y%m%d)-$(git rev-parse --short=8 HEAD 2>/dev/null || echo unknown)"

# 鸿蒙构建用的 OHOS Flutter。普通 Flutter 不包含 ohos 目标，必须单独指定。
# 不设默认值：SDK 路径属于本机环境信息，调用方通过 OHOS_FLUTTER 传入。
OHOS_FLUTTER="${OHOS_FLUTTER:-}"
OHOS_TARGET_ABI="ohos-arm64"
OHOS_CODESIGN="${OHOS_CODESIGN:-1}"
OHOS_SIGN_CONFIG="${OHOS_SIGN_CONFIG:-ohos/.sign/manual-sign.json}"
OHOS_SIGN_TOOL="${OHOS_SIGN_TOOL:-}"
# 与普通 Flutter 共用 pubspec.lock：解析依赖时统一用 pub.dev（锁文件里记录的源），
# 避免普通 Flutter 与鸿蒙 Flutter 因 PUB_HOSTED_URL 不同而反复重写锁文件。
OHOS_PUB_HOSTED_URL="${OHOS_PUB_HOSTED_URL:-https://pub.dev}"
# flutter build hap 会把 pubspec 版本写进 AppScope/app.json5，构建前备份、结束后还原
OHOS_APP_JSON_BACKUP=""


# 检查必要的命令是否存在
check_command() {
    if ! command -v "$1" &> /dev/null; then
        echo "❌ 错误: 命令 '$1' 未找到，请安装后重试"
        exit 1
    fi
}

# 检查Flutter和Dart命令
check_flutter_commands() {
    if ! command -v puro &> /dev/null; then
        echo "❌ 错误: puro命令未找到，请确保Puro已正确安装并配置PATH"
        exit 1
    fi

    # 验证 puro flutter 和 puro dart 是否可用
    if ! puro flutter --version &> /dev/null; then
        echo "❌ 错误: puro flutter 不可用，请确保Puro已正确配置Flutter"
        exit 1
    fi

    if ! puro dart --version &> /dev/null; then
        echo "❌ 错误: puro dart 不可用，请确保Puro已正确配置Dart"
        exit 1
    fi
}

# 检查鸿蒙版 Flutter
#
# 普通 Flutter 没有 ohos 目标；这里只认调用方给的 OHOS_FLUTTER，
# 不猜机器路径，也不替调用方安装 HarmonyOS SDK。
check_ohos_flutter() {
    if [[ -z "$OHOS_FLUTTER" ]]; then
        echo "❌ 错误: 未设置 OHOS_FLUTTER，请指向鸿蒙版 Flutter 的 bin/flutter"
        echo "   例如: OHOS_FLUTTER=/path/to/flutter_flutter/bin/flutter bash dev.sh build ohos"
        exit 1
    fi
    if [[ ! -x "$OHOS_FLUTTER" ]]; then
        echo "❌ 错误: OHOS_FLUTTER 不可执行: $OHOS_FLUTTER"
        exit 1
    fi
    if ! "$OHOS_FLUTTER" --version &> /dev/null; then
        echo "❌ 错误: OHOS_FLUTTER 无法运行: $OHOS_FLUTTER"
        exit 1
    fi
}

# 更新版本构建号
update_build_number() {
    echo "🔧 开始更新构建号..."
    
    # 检查sed命令
    if [[ "$OSTYPE" == "darwin"* ]]; then
        if command -v gsed &> /dev/null; then
            SED_CMD="gsed"
        else
            SED_CMD="sed"
            check_command "sed"
        fi
    else
        SED_CMD="sed"
        check_command "sed"
    fi

    # 检查其他必要命令
    check_command "date"
    check_command "grep"
    check_command "cp"
    check_command "rm"
    # 检查git命令
    check_command "git"

    # 检查pubspec.yaml文件是否存在
    if [[ ! -f "pubspec.yaml" ]]; then
        echo "❌ 错误: pubspec.yaml文件未找到"
        exit 1
    fi

    # 获取当前版本信息
    if ! CURRENT_VERSION_LINE=$(grep -E '^version: [0-9]+\.[0-9]+\.[0-9]+(\+[0-9a-zA-Z_\.+-]+)?$' pubspec.yaml); then
        echo "❌ 错误: 无法从pubspec.yaml中读取版本号"
        exit 1
    fi

    # 提取主版本号和构建号
    CURRENT_VERSION=$(echo "$CURRENT_VERSION_LINE" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
    CURRENT_BUILD=$(echo "$CURRENT_VERSION_LINE" | grep -oE '\+[0-9a-zA-Z_\.+-]+' | sed 's/\+//' || echo "")

    # 获取当前日期，格式为YYYYMMDD
    CURRENT_DATE=$(date +%Y%m%d)
    # 获取当前commit hash的前8位
    COMMIT_HASH=$(git rev-parse --short=8 HEAD)
    # 同一天需要发多个版本时，可在 pubspec 里显式写入更高的构建号；
    # 否则自动使用当天日期，保证 versionCode 单调递增。
    BUILD_CODE="$CURRENT_DATE"
    if [[ "$CURRENT_BUILD" =~ ^[0-9]+$ ]] && (( 10#$CURRENT_BUILD >= 10#$CURRENT_DATE )); then
        BUILD_CODE="$CURRENT_BUILD"
    fi
    # 构建新的构建号：日期/显式构建号 + commit hash（用于versionName）
    NEW_BUILD_NUMBER="${BUILD_CODE}-${COMMIT_HASH}"
    echo "当前版本: $CURRENT_VERSION, 当前构建号: $CURRENT_BUILD, 新构建号: $NEW_BUILD_NUMBER"

    # 备份原始pubspec.yaml文件
    cp pubspec.yaml pubspec.yaml.backup
    echo "✅ 已备份pubspec.yaml文件"

    # 构建新的版本字符串 - versionCode 只允许数字：默认当天日期，或 pubspec 里显式指定的更高值
    # The version format will be: MAJOR.MINOR.PATCH+VERSION_CODE
    NEW_VERSION="$CURRENT_VERSION+$BUILD_CODE"

    # 使用适当的sed命令进行替换
    # 用 -E (ERE) 标准量词,避免 BRE 的 \( 后跟 \+ 在部分 sed 实现上行为未定义
    if [[ "$OSTYPE" == "darwin"* ]]; then
        if [[ "$SED_CMD" == "gsed" ]]; then
            $SED_CMD -i -E "s/^version: [0-9]+\.[0-9]+\.[0-9]+(\+[0-9a-zA-Z_.+-]+)?$/version: $NEW_VERSION/" pubspec.yaml
        else
            $SED_CMD -i '' -E "s/^version: [0-9]+\.[0-9]+\.[0-9]+(\+[0-9a-zA-Z_.+-]+)?$/version: $NEW_VERSION/" pubspec.yaml
        fi
    else
        $SED_CMD -i -E "s/^version: [0-9]+\.[0-9]+\.[0-9]+(\+[0-9a-zA-Z_.+-]+)?$/version: $NEW_VERSION/" pubspec.yaml
    fi

    # 验证更新是否成功
    if grep -q "version: $NEW_VERSION" pubspec.yaml; then
        echo "✅ 版本构建号已成功更新为: $NEW_VERSION"
        echo "ℹ️  注意: Android versionCode使用 $BUILD_CODE，完整构建信息为 $NEW_BUILD_NUMBER"
    else
        echo "❌ 版本构建号更新失败，恢复备份文件"
        cp pubspec.yaml.backup pubspec.yaml
        rm pubspec.yaml.backup
        exit 1
    fi
}

# 恢复构建号（在构建完成后）
restore_build_number() {
    if [[ -f "pubspec.yaml.backup" ]]; then
        echo "🔄 恢复原始构建号..."
        cp pubspec.yaml.backup pubspec.yaml
        rm pubspec.yaml.backup
        echo "✅ 构建号已恢复"
    fi
}

# 备份鸿蒙 app.json5：
# flutter build hap 会把 pubspec 的版本写进 AppScope/app.json5（并重排成严格 JSON），
# 构建后必须还原，否则每次构建都会把日期构建号留在仓库里。
backup_ohos_app_json() {
    if [[ ! -f "ohos/AppScope/app.json5" ]]; then
        return 0
    fi
    OHOS_APP_JSON_BACKUP="$(mktemp "${TMPDIR:-/tmp}/pfm-app-json.XXXXXX")"
    cp -p "ohos/AppScope/app.json5" "$OHOS_APP_JSON_BACKUP"
}

restore_ohos_app_json() {
    if [[ -n "$OHOS_APP_JSON_BACKUP" && -f "$OHOS_APP_JSON_BACKUP" ]]; then
        cp -p "$OHOS_APP_JSON_BACKUP" "ohos/AppScope/app.json5"
        rm -f "$OHOS_APP_JSON_BACKUP"
        OHOS_APP_JSON_BACKUP=""
    fi
}

# 生成应用图标
generate_icons() {
    echo "🎨 生成应用图标..."
    puro flutter pub run flutter_launcher_icons
    if [[ -d ohos ]]; then
        echo "📱 生成鸿蒙分层图标..."
        python3 tools/generate_ohos_icons.py
    fi
    echo "✅ 应用图标生成完成"
}

# 生成启动页
generate_splash() {
    echo "🌅 生成启动页..."
    puro flutter pub run flutter_native_splash:create
    echo "✅ 启动页生成完成"
}

# 运行代码生成
run_build_runner() {
    echo "🔨 运行代码生成..."
    # --force-jit：本机 Dart 3.10 下依赖图含 native hooks(sqlite3 等)，
    # AOT 编译 build.dart 报 "dart compile does not support build hooks"，
    # JIT 模式可正常生成。
    puro flutter pub run build_runner build --delete-conflicting-outputs --force-jit
    echo "✅ 代码生成完成"
}

# 执行Flutter构建
run_flutter_build() {
    local PLATFORM="${1:-android}"  # 默认构建 android
    
    echo "🏗️  执行Flutter构建..."
    echo "🎯 目标平台: $PLATFORM"
    
    # 获取应用名称、版本号和构建号
    APP_NAME=$(grep -E '^name: ' pubspec.yaml | sed 's/name: //' | tr -d ' ')
    # 交付包文件名前缀：不用 Dart 包名（pfm 会与后端交付物撞名），统一用产品名 CloudDock
    ARTIFACT_NAME="${ARTIFACT_NAME:-clouddock}"
    VERSION_INFO=$(grep -E '^version: ' pubspec.yaml | sed 's/version: //')
    VERSION=$(echo "$VERSION_INFO" | cut -d'+' -f1)
    BUILD_NUMBER_DATE=$(echo "$VERSION_INFO" | cut -d'+' -f2)
    
    # 获取当前commit hash的前8位 for filename
    COMMIT_HASH=$(git rev-parse --short=8 HEAD)
    BUILD_NUMBER="${BUILD_NUMBER_DATE}-${COMMIT_HASH}"
    
    echo "应用名称: $APP_NAME"
    echo "交付包前缀: $ARTIFACT_NAME"
    echo "版本号: $VERSION"
    echo "构建号: $BUILD_NUMBER"
    
    # 根据平台执行不同的构建命令
    case "$PLATFORM" in
        android|apk)
            build_android_apk "$ARTIFACT_NAME" "$VERSION" "$BUILD_NUMBER"
            ;;
        appbundle)
            build_android_appbundle "$ARTIFACT_NAME" "$VERSION" "$BUILD_NUMBER"
            ;;
        ios)
            build_ios "$ARTIFACT_NAME" "$VERSION" "$BUILD_NUMBER"
            ;;
        windows)
            build_windows "$ARTIFACT_NAME" "$VERSION" "$BUILD_NUMBER"
            ;;
        macos)
            build_macos "$ARTIFACT_NAME" "$VERSION" "$BUILD_NUMBER"
            ;;
        linux)
            build_linux "$ARTIFACT_NAME" "$VERSION" "$BUILD_NUMBER"
            ;;
        web)
            build_web "$ARTIFACT_NAME" "$VERSION" "$BUILD_NUMBER"
            ;;
        ohos)
            build_ohos "$ARTIFACT_NAME" "$VERSION" "$BUILD_NUMBER"
            ;;
        *)
            echo "❌ 错误: 不支持的平台 '$PLATFORM'"
            echo "支持的平台: android, apk, appbundle, ios, windows, macos, linux, web, ohos"
            exit 1
            ;;
    esac
}


# 确保 sqlite3 原生库已下载（Android 构建需要）
# - 先检查项目是否依赖 sqlite3
# - 下载到 .sqlite3-cache（持久化，flutter clean 不会清除）
# - 构建时如果 hook 目录不存在，先触发一次失败构建创建目录，再复制文件
ensure_sqlite3_libs() {
    # 暂不需要预先缓存 sqlite3 原生库，已屏蔽（如需恢复，删除下面这行 return 0）
    return 0

    # 检查项目是否依赖 sqlite3
    if ! grep -q "sqlite3:" pubspec.yaml 2>/dev/null; then
        return 0  # 不依赖 sqlite3，跳过
    fi
    
    local SQLITE3_VERSION="sqlite3-3.3.2"
    local BASE_URL="https://github.com/simolus3/sqlite3.dart/releases/download/$SQLITE3_VERSION"
    local PERSISTENT_CACHE=".sqlite3-cache"
    local HOOK_SHARED=".dart_tool/hooks_runner/shared/sqlite3/build"
    
    # 架构映射（Android）
    declare -A ARCH_FILES=(
        ["arm"]="libsqlite3.arm.android.so"
        ["arm64"]="libsqlite3.arm64.android.so"
        ["x64"]="libsqlite3.x64.android.so"
    )
    
    # Windows DLL 文件名
    local WINDOWS_DLL="sqlite3.x64.windows.dll"
    
    # 第一步：确保持久缓存中有所有架构的文件
    # Android
    for arch in "${!ARCH_FILES[@]}"; do
        local cache_file="$PERSISTENT_CACHE/${ARCH_FILES[$arch]}"
        if [ ! -f "$cache_file" ]; then
            echo "📥 下载 ${ARCH_FILES[$arch]}..."
            mkdir -p "$PERSISTENT_CACHE"
            curl -sL -o "$cache_file" "$BASE_URL/${ARCH_FILES[$arch]}"
            if [ -f "$cache_file" ]; then
                echo "✅ $arch 下载完成"
            else
                echo "❌ $arch 下载失败"
                return 1
            fi
        fi
    done
    
    # Windows
    local win_cache="$PERSISTENT_CACHE/$WINDOWS_DLL"
    if [ ! -f "$win_cache" ]; then
        echo "📥 下载 $WINDOWS_DLL..."
        mkdir -p "$PERSISTENT_CACHE"
        curl -sL -o "$win_cache" "$BASE_URL/$WINDOWS_DLL"
        if [ -f "$win_cache" ]; then
            echo "✅ Windows DLL 下载完成"
        else
            echo "❌ Windows DLL 下载失败"
            return 1
        fi
    fi
    
    # 第二步：填充所有 download-* 目录（不管有没有 .tmp 文件）
    # hook 目录 hash 每次都变，策略：给所有 download-* 目录都复制
    local fixed=0
    for download_dir in "$HOOK_SHARED"/download-*/; do
        [ -d "$download_dir" ] || continue
        
        # 检查是否已有有效的库文件（.dll 或 .so 存在且大小 > 0）
        local has_valid_lib=false
        if [ -f "$download_dir/sqlite3.dll" ] && [ -s "$download_dir/sqlite3.dll" ]; then
            has_valid_lib=true
        fi
        if [ -f "$download_dir/libsqlite3.so" ] && [ -s "$download_dir/libsqlite3.so" ]; then
            has_valid_lib=true
        fi
        
        if [ "$has_valid_lib" = true ]; then
            continue
        fi
        
        # 删除可能的 .tmp 文件（忽略锁定错误）
        rm -f "$download_dir"/*.tmp 2>/dev/null || true
        
        # 检查 input.json 确定目标平台和架构
        local is_windows=false
        local arch="arm64"
        for hook_dir in .dart_tool/hooks_runner/sqlite3/*/; do
            [ -d "$hook_dir" ] || continue
            if grep -q '"windows"' "$hook_dir/input.json" 2>/dev/null; then
                is_windows=true
            fi
            if grep -q '"arm"' "$hook_dir/input.json" 2>/dev/null; then
                arch="arm"
            elif grep -q "x64" "$hook_dir/input.json" 2>/dev/null; then
                arch="x64"
            fi
        done
        
        if [ "$is_windows" = true ]; then
            # Windows 平台
            local src_file="$PERSISTENT_CACHE/$WINDOWS_DLL"
            if [ -f "$src_file" ]; then
                cp "$src_file" "$download_dir/sqlite3.dll"
                echo "📋 已填充 Windows DLL 到 $(basename "$download_dir")"
                fixed=$((fixed + 1))
            fi
        else
            # Android 平台
            local src_file="$PERSISTENT_CACHE/${ARCH_FILES[$arch]}"
            if [ -f "$src_file" ]; then
                cp "$src_file" "$download_dir/libsqlite3.so"
                echo "📋 已填充 $arch 到 $(basename "$download_dir")"
                fixed=$((fixed + 1))
            fi
        fi
    done
    
    # 第三步：检查是否所有 hook 目录都有对应的库文件
    # 遍历所有 hook 目录，查找 output.json 中引用的下载目录
    for hook_dir in .dart_tool/hooks_runner/sqlite3/*/; do
        [ -d "$hook_dir" ] || continue
        local output_file="$hook_dir/output.json"
        [ -f "$output_file" ] || continue
        
        # 从 output.json 提取期望的文件路径
        local expected_file=$(grep -o '"file": "[^"]*sqlite3[^"]*"' "$output_file" 2>/dev/null | cut -d'"' -f4)
        if [ -n "$expected_file" ] && [ ! -f "$expected_file" ]; then
            # 文件不存在，需要从持久缓存复制
            local expected_dir=$(dirname "$expected_file")
            mkdir -p "$expected_dir"
            
            # 判断是 Windows 还是 Android
            if echo "$expected_file" | grep -q "\.dll"; then
                # Windows
                local src_file="$PERSISTENT_CACHE/$WINDOWS_DLL"
                if [ -f "$src_file" ]; then
                    cp "$src_file" "$expected_file"
                    echo "📋 从缓存填充 Windows DLL 到 $expected_file"
                    fixed=$((fixed + 1))
                fi
            else
                # Android
                local arch="arm64"
                if grep -q '"arm"' "$hook_dir/input.json" 2>/dev/null; then
                    arch="arm"
                elif grep -q "x64" "$hook_dir/input.json" 2>/dev/null; then
                    arch="x64"
                fi
                local src_file="$PERSISTENT_CACHE/${ARCH_FILES[$arch]}"
                if [ -f "$src_file" ]; then
                    cp "$src_file" "$expected_file"
                    echo "📋 从缓存填充 $arch 到 $expected_file"
                    fixed=$((fixed + 1))
                fi
            fi
        fi
    done
    
    if [ $fixed -gt 0 ]; then
        echo "✅ 已填充 $fixed 个 SQLite 库文件"
    fi
}

# 构建 BLAKE3 原生库（Android）。可选加速：缺 Rust / NDK 时只警告，
# App 会退回纯 Dart 哈希，功能不受影响。
# 多 ABI 用 PFM_BLAKE3_ABIS 覆盖，例如 PFM_BLAKE3_ABIS="arm64-v8a armeabi-v7a"。
ensure_blake3_native_android() {
    if [ ! -f "native/build_native.sh" ]; then
        return 0
    fi
    if ! bash native/build_native.sh android "${PFM_BLAKE3_ABIS:-arm64-v8a}"; then
        echo "⚠️ 未生成原生 BLAKE3 库，本包使用纯 Dart 哈希（功能不受影响）"
    fi
}

# 构建 BLAKE3 原生库（鸿蒙）。可选加速：缺 Rust / 鸿蒙原生工具链时只警告，
# App 会退回纯 Dart 哈希，功能不受影响。
ensure_blake3_native_ohos() {
    if [ ! -f "native/build_native.sh" ]; then
        return 0
    fi
    if ! bash native/build_native.sh ohos; then
        echo "⚠️ 未生成鸿蒙原生 BLAKE3 库，本包使用纯 Dart 哈希（功能不受影响）"
    fi
}

# 为鸿蒙 HAP 编译 SQLite。不能像其它平台那样用 Dart native-assets 的预编译库：
# 该 hook 把 OHOS 当作 Linux，下载的是 glibc 版本，真机加载会失败。
ensure_ohos_sqlite() {
    if [ ! -f "native/build_native.sh" ]; then
        echo "❌ 错误: native/build_native.sh 不存在"
        exit 1
    fi
    bash native/build_native.sh sqlite-ohos
}

# release 包必须用发布密钥签名。android/app/build.gradle.kts 在缺 key.properties 时会
# 悄悄退回 debug 签名：构建照样成功，装到手机上却因为签名不同覆盖不了旧版本。
# 这里在打包前挡一道。
require_release_signing() {
    local root="$1"
    if [[ -f "$root/android/key.properties" ]]; then
        return 0
    fi
    echo "❌ 缺少 android/key.properties（release 签名配置），拒绝构建 release 包"
    echo "   把 pfm-release.jks 与 key.properties 放到 android/ 下（两者都不入库）"
    echo "   否则产物会用 debug 密钥签名，别人手机上无法覆盖安装"
    return 1
}

# 构建 Android APK
build_android_apk() {
    local ARTIFACT_NAME="$1"
    local VERSION="$2"
    local BUILD_NUMBER="$3"
    
    echo "📦 构建 Android APK..."
    echo "版本信息: ${VERSION}_${BUILD_NUMBER}"

    require_release_signing "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || return 1

    ensure_blake3_native_android
    
    # 确保 sqlite3 原生库已下载
    ensure_sqlite3_libs
    
    # 执行构建（使用 ABI 拆分减小体积）
    # sqlite3 hook 首次可能因网络超时失败（~10秒），自动重试即可
    # 预先运行 pub get 创建 hook 目录
    puro flutter pub get

    # 强制刷新 sqlite3 缓存（删除旧的 download-* 目录，重新填充）
    local HOOK_SHARED=".dart_tool/hooks_runner/shared/sqlite3/build"
    if [ -d "$HOOK_SHARED" ]; then
        rm -rf "$HOOK_SHARED"/download-* 2>/dev/null
    fi
    ensure_sqlite3_libs

    if ! puro flutter build apk --release --split-per-abi --no-tree-shake-icons --target-platform android-arm64 --split-debug-info=build/symbols/android --dart-define=PFM_BUILD="$BUILD_ID"; then
        echo "⚠️ 构建失败，再次填充 sqlite3 缓存后重试..."
        # 再次清理并填充
        if [ -d "$HOOK_SHARED" ]; then
            rm -rf "$HOOK_SHARED"/download-* 2>/dev/null
        fi
        ensure_sqlite3_libs
        puro flutter build apk --release --split-per-abi --no-tree-shake-icons --target-platform android-arm64 --split-debug-info=build/symbols/android --dart-define=PFM_BUILD="$BUILD_ID"
    fi
    
    # 查找所有生成的APK文件（split-per-abi 会生成多个）
    local APK_DIR="build/app/outputs/flutter-apk"
    # 交付包再拷一份到仓库根的 release/（命名 <项目>_<版本>_<日期>-<短commit>_<平台>）：
    # build/ 下次构建就被覆盖、当不了"这一版"；release/ 已在 .gitignore 里，**不要** git add。
    # 本仓库根目录就是 Flutter 工程根；交付包统一放 ./release/
    local REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local RELEASE_DIR="$REPO_ROOT/release"
    mkdir -p "$RELEASE_DIR"
    local found=0
    
    for apk in "$APK_DIR"/app-*-release.apk; do
        [ -f "$apk" ] || continue
        found=1
        
        # 提取 ABI 后缀，如 arm64-v8a, armeabi-v7a, x86_64
        local basename=$(basename "$apk")
        local abi=$(echo "$basename" | sed -E 's/app-(.+)-release\.apk/\1/')
        
        # 构建新文件名：<产品名>_<版本号>_<构建日期YYYYMMDD>-<短commit>_<平台/ABI>.apk
        local new_name="${ARTIFACT_NAME}_${VERSION}_${BUILD_NUMBER}_${abi}.apk"
        local new_path="$APK_DIR/$new_name"
        
        cp "$apk" "$new_path"
        cp "$new_path" "$RELEASE_DIR/$new_name"
        
        if [[ -f "$RELEASE_DIR/$new_name" ]]; then
            echo "✅ $new_name ($(du -h "$new_path" | cut -f1))"
        fi
    done
    
    if [[ $found -eq 0 ]]; then
        echo "❌ Flutter构建失败，未找到输出文件"
        echo "🔍 搜索其他可能的输出位置..."
        find build/ -name "*.apk" 2>/dev/null | head -5
        exit 1
    fi
    
    echo "📁 构建产物: $APK_DIR"
    echo "📦 交付包:   $RELEASE_DIR"
}

# 构建 Android App Bundle
build_android_appbundle() {
    local ARTIFACT_NAME="$1"
    local VERSION="$2"
    local BUILD_NUMBER="$3"
    
    # 构建输出文件名
    local OUTPUT_NAME="${ARTIFACT_NAME}_${VERSION}_${BUILD_NUMBER}.aab"
    
    echo "📦 构建 Android App Bundle..."
    echo "目标输出文件名: $OUTPUT_NAME"

    ensure_blake3_native_android
    
    # 确保 sqlite3 原生库已下载
    ensure_sqlite3_libs
    
    
    require_release_signing "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || return 1

    # 执行构建
    puro flutter build appbundle --release --no-tree-shake-icons --dart-define=PFM_BUILD="$BUILD_ID"
    
    # 查找生成的AAB文件
    local DEFAULT_AAB="build/app/outputs/bundle/release/app-release.aab"
    
    if [[ -f "$DEFAULT_AAB" ]]; then
        echo "✅ Flutter构建完成，找到默认输出文件: $(basename "$DEFAULT_AAB")"
        
        # 重命名文件
        local OUTPUT_PATH="build/app/outputs/bundle/release/$OUTPUT_NAME"
        cp "$DEFAULT_AAB" "$OUTPUT_PATH"
        
        if [[ -f "$OUTPUT_PATH" ]]; then
            echo "✅ 文件已重命名为: $OUTPUT_NAME"
            echo "📁 文件位置: $OUTPUT_PATH"
            echo "📊 文件大小: $(du -h "$OUTPUT_PATH" | cut -f1)"
        else
            echo "❌ 文件重命名失败"
            echo "📁 原始文件位置: $DEFAULT_AAB"
        fi
    else
        echo "❌ Flutter构建失败，未找到输出文件"
        find build/ -name "*.aab" 2>/dev/null | head -5
        exit 1
    fi
}

# 构建 iOS
build_ios() {
    local ARTIFACT_NAME="$1"
    local VERSION="$2"
    local BUILD_NUMBER="$3"
    
    echo "📱 构建 iOS..."
    
    # 执行构建
    puro flutter build ios --release --no-tree-shake-icons --dart-define=PFM_BUILD="$BUILD_ID"
    
    if [[ -d "build/ios/iphoneos" ]]; then
        echo "✅ iOS构建完成"
        echo "📁 输出目录: build/ios/iphoneos"
    else
        echo "❌ iOS构建失败"
        exit 1
    fi
}

# 构建 Windows
build_windows() {
    local ARTIFACT_NAME="$1"
    local VERSION="$2"
    local BUILD_NUMBER="$3"
    
    # 构建输出文件名
    local OUTPUT_NAME="${ARTIFACT_NAME}_${VERSION}_${BUILD_NUMBER}"
    
    echo "🪟 构建 Windows..."
    echo "目标输出目录: $OUTPUT_NAME"
    
    # 确保 sqlite3 库已缓存
    ensure_sqlite3_libs

    # permission_handler 的 Windows 实现仍在用 <experimental/coroutine>，新版 MSVC
    # 把它从警告升成硬错误（STL1011），用官方开关压掉；换成 C++20 后删掉这行。
    export CL="/D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS"
    
    # 执行构建
    puro flutter build windows --release --no-tree-shake-icons --dart-define=PFM_BUILD="$BUILD_ID"
    
    if [[ -d "build/windows/x64/runner/Release" ]]; then
        echo "✅ Windows构建完成"
        echo "📁 输出目录: build/windows/x64/runner/Release"
        
        # 可以选择打包成zip
        local ZIP_NAME="${OUTPUT_NAME}.zip"
        if command -v zip &> /dev/null; then
            echo "📦 打包成zip..."
            (cd build/windows/x64/runner && zip -r "../../../$ZIP_NAME" Release)
            echo "✅ 压缩包: $ZIP_NAME"
            echo "📊 文件大小: $(du -h "$ZIP_NAME" 2>/dev/null | cut -f1 || echo "N/A")"
        fi
    else
        echo "❌ Windows构建失败"
        exit 1
    fi
}

# 构建 macOS
build_macos() {
    local ARTIFACT_NAME="$1"
    local VERSION="$2"
    local BUILD_NUMBER="$3"
    
    echo "🍎 构建 macOS..."
    
    # 执行构建
    puro flutter build macos --release --no-tree-shake-icons --dart-define=PFM_BUILD="$BUILD_ID"
    
    if [[ -d "build/macos/Build/Products/Release" ]]; then
        echo "✅ macOS构建完成"
        echo "📁 输出目录: build/macos/Build/Products/Release"
    else
        echo "❌ macOS构建失败"
        exit 1
    fi
}

# 构建 Linux
build_linux() {
    local ARTIFACT_NAME="$1"
    local VERSION="$2"
    local BUILD_NUMBER="$3"
    
    echo "🐧 构建 Linux..."

    # 原生 BLAKE3（可选）：编出来就随包放进 lib/，编不出就退回纯 Dart
    if [ -f "native/build_native.sh" ] && ! bash native/build_native.sh host; then
        echo "⚠️ 未生成宿主原生 BLAKE3 库，使用纯 Dart 哈希（功能不受影响）"
    fi

    # 执行构建
    puro flutter build linux --release --no-tree-shake-icons --dart-define=PFM_BUILD="$BUILD_ID"

    if [[ -d "build/linux/x64/release/bundle" ]]; then
        echo "✅ Linux构建完成"
        echo "📁 输出目录: build/linux/x64/release/bundle"
        # FFI 会先找可执行文件同级的 lib/（见 blake3_native.dart 的候选路径）
        local host_lib
        host_lib="$(ls -1 build/native/*/libpfm_blake3.so 2>/dev/null | head -1 || true)"
        if [ -n "$host_lib" ] && [ -d "build/linux/x64/release/bundle/lib" ]; then
            cp "$host_lib" "build/linux/x64/release/bundle/lib/"
            echo "🔧 已放入原生 BLAKE3 库: $host_lib"
        fi
    else
        echo "❌ Linux构建失败"
        exit 1
    fi
}

# 构建 Web
build_web() {
    local ARTIFACT_NAME="$1"
    local VERSION="$2"
    local BUILD_NUMBER="$3"
    
    # 构建输出文件名
    local OUTPUT_NAME="${ARTIFACT_NAME}_${VERSION}_${BUILD_NUMBER}_web"
    
    echo "🌐 构建 Web..."
    
    # 执行构建
    puro flutter build web --release --no-tree-shake-icons --dart-define=PFM_BUILD="$BUILD_ID"
    
    if [[ -d "build/web" ]]; then
        echo "✅ Web构建完成"
        echo "📁 输出目录: build/web"
        
        # 可以选择打包成zip
        local ZIP_NAME="${OUTPUT_NAME}.zip"
        if command -v zip &> /dev/null; then
            echo "📦 打包成zip..."
            (cd build && zip -r "$ZIP_NAME" web)
            echo "✅ 压缩包: $ZIP_NAME"
            echo "📊 文件大小: $(du -h "build/$ZIP_NAME" 2>/dev/null | cut -f1 || echo "N/A")"
        fi
    else
        echo "❌ Web构建失败"
        exit 1
    fi
}

# 构建鸿蒙 HAP
build_ohos() {
    local ARTIFACT_NAME="$1"
    local VERSION="$2"
    local BUILD_NUMBER="$3"

    local OUTPUT_UNSIGNED="${ARTIFACT_NAME}_${VERSION}_${BUILD_NUMBER}_${OHOS_TARGET_ABI}-unsigned.hap"
    local OUTPUT_SIGNED="${ARTIFACT_NAME}_${VERSION}_${BUILD_NUMBER}_${OHOS_TARGET_ABI}-signed.hap"

    if [[ "$OHOS_CODESIGN" != "0" && ! -f "$OHOS_SIGN_CONFIG" ]]; then
        echo "❌ 错误: 找不到签名配置: $OHOS_SIGN_CONFIG"
        echo "   请按 README 的鸿蒙签名说明准备证书 / Profile 和 manual-sign.json"
        echo "   或设置 OHOS_CODESIGN=0 只做未签名构建"
        exit 1
    fi
    check_command python3

    echo "📦 构建 HarmonyOS HAP..."
    echo "版本信息: ${VERSION}_${BUILD_NUMBER}"
    echo "目标 ABI: ${OHOS_TARGET_ABI}"
    echo "OHOS Flutter: ${OHOS_FLUTTER}"

    # 清掉上一轮产物，避免构建未更新时误打包旧 HAP
    rm -f build/ohos/hap/*.hap
    rm -f ohos/entry/build/default/outputs/default/entry-default-*.hap

    # 一次显式解析依赖，失败时能在这里看清是哪个包的问题
    PUB_HOSTED_URL="$OHOS_PUB_HOSTED_URL" "$OHOS_FLUTTER" pub get
    ensure_blake3_native_ohos
    ensure_ohos_sqlite
    # SQLite 要在签名前替换，所以始终先生成未签名 HAP，再按需手工签名。
    "$OHOS_FLUTTER" build hap \
        --release \
        --no-tree-shake-icons \
        --no-pub \
        --no-codesign \
        --target-platform "$OHOS_TARGET_ABI" \
        --dart-define=PFM_BUILD="$BUILD_ID"

    local HAP=""
    if compgen -G "build/ohos/hap/*.hap" > /dev/null; then
        HAP="$(ls -t build/ohos/hap/*.hap | head -n 1)"
    elif compgen -G "ohos/entry/build/default/outputs/default/*.hap" > /dev/null; then
        HAP="$(ls -t ohos/entry/build/default/outputs/default/*.hap | head -n 1)"
    fi

    if [[ -z "$HAP" || ! -f "$HAP" ]]; then
        echo "❌ HAP 构建失败，未找到输出文件"
        find build/ohos ohos -type f -name '*.hap' 2>/dev/null | head -5
        exit 1
    fi

    python3 tools/patch_ohos_sqlite.py \
        --hap "$HAP" \
        --lib build/native/ohos-arm64/libsqlite3.so

    local BUILD_PATH="build/ohos/hap/$OUTPUT_UNSIGNED"
    mkdir -p build/ohos/hap
    cp "$HAP" "$BUILD_PATH"

    echo "✅ $OUTPUT_UNSIGNED ($(du -h "$BUILD_PATH" | cut -f1))"
    echo "📁 构建产物: $BUILD_PATH"
    if [[ "$OHOS_CODESIGN" == "0" ]]; then
        echo "⚠️  未签名产物，不能安装到真机；请用 $0 sign-ohos 手动签名"
    else
        mkdir -p release
        sign_ohos "$HAP" "release/$OUTPUT_SIGNED"
        echo "📦 交付包: release/$OUTPUT_SIGNED"
    fi
}
# 用 AGC 证书 / Profile 给未签名 HAP 手动签名。
# 密码只从 .sign/manual-sign.json 读取；不依赖 DevEco 的加密 sign-config.json5。
sign_ohos() {
    local HAP="${1:-}"
    if [[ -z "$HAP" ]]; then
        HAP="$(ls -t build/ohos/hap/*-unsigned.hap 2>/dev/null | head -n 1 || true)"
    fi
    if [[ -z "$HAP" || ! -f "$HAP" ]]; then
        echo "❌ 错误: 未找到未签名 HAP，请先执行 OHOS_CODESIGN=0 bash dev.sh build ohos"
        exit 1
    fi
    if [[ ! -f "$OHOS_SIGN_CONFIG" ]]; then
        echo "❌ 错误: 找不到签名配置: $OHOS_SIGN_CONFIG"
        echo "   请按 README 的鸿蒙签名说明准备 certificate/profile 和 manual-sign.json"
        exit 1
    fi
    check_command python3

    local OUT="${2:-}"
    if [[ -z "$OUT" ]]; then
        mkdir -p release
        OUT="release/$(basename "$HAP" | sed 's/-unsigned\.hap$/-signed.hap/')"
    fi

    local SIGN_ARGS=(--config "$OHOS_SIGN_CONFIG" --hap "$HAP" --out "$OUT")
    if [[ -n "$OHOS_SIGN_TOOL" ]]; then
        SIGN_ARGS+=(--sign-tool "$OHOS_SIGN_TOOL")
    fi
    python3 tools/sign_ohos.py "${SIGN_ARGS[@]}"
}

# 获取参数
ACTION="${1:-all}"
PLATFORM="${2:-android}"  # 默认平台为 android

case "$ACTION" in
    get)
        check_flutter_commands
        puro flutter pub get
        ;;

    add)
        check_flutter_commands
        if [[ -z "$2" ]]; then
            echo "❌ 错误: 请指定要添加的包名"
            echo "用法: $0 add <package_name>"
            exit 1
        fi
        echo "📦 添加依赖包: $2"
        puro flutter pub add "$2"
        ;;

    run)
        check_flutter_commands
        ensure_sqlite3_libs
        if [[ -n "$2" ]]; then
            echo "🚀 运行 Flutter 应用（设备: $2）..."
            puro flutter run -d "$2" --dart-define=PFM_BUILD="$BUILD_ID"
        else
            echo "🚀 运行 Flutter 应用..."
            puro flutter run --dart-define=PFM_BUILD="$BUILD_ID"
        fi
        ;;

    run-ohos)
        check_ohos_flutter
        if [[ -n "${2:-}" ]]; then
            echo "🚀 运行鸿蒙应用（设备: $2）..."
            PUB_HOSTED_URL="$OHOS_PUB_HOSTED_URL" "$OHOS_FLUTTER" run -d "$2" --dart-define=PFM_BUILD="$BUILD_ID"
        else
            echo "🚀 运行鸿蒙应用..."
            PUB_HOSTED_URL="$OHOS_PUB_HOSTED_URL" "$OHOS_FLUTTER" run --dart-define=PFM_BUILD="$BUILD_ID"
        fi
        ;;

    sign-ohos)
        sign_ohos "${2:-}" "${3:-}"
        ;;

    clean)
        check_flutter_commands
        echo "🧹 清理 Flutter 构建缓存..."
        puro flutter clean
        echo "✅ Flutter 缓存清理完成"
        ;;

    icon)
        check_flutter_commands
        puro flutter pub get
        generate_icons
        ;;

    splash)
        check_flutter_commands
        puro flutter pub get
        generate_splash
        ;;

    build_runner)
        check_flutter_commands
        puro flutter pub get
        run_build_runner
        ;;

    gen-l10n)
        check_flutter_commands
        echo "🌐 生成 l10n 本地化代码..."
        puro flutter gen-l10n
        echo "✅ l10n 代码生成完成"
        ;;

    analyze)
        check_flutter_commands
        echo "🔍 运行 flutter analyze..."
        puro flutter analyze
        ;;

    native)
        # BLAKE3 原生库（dart:ffi 加速）：Rust 侧构建脚本；缺 Rust / NDK 时跳过，
        # App 会退回纯 Dart 实现，不影响功能。平台参数取 $2（与 build 一致）。
        if [ ! -f "native/build_native.sh" ]; then
            echo "❌ 错误: native/build_native.sh 不存在" >&2
            exit 1
        fi
        # 不给平台参数时交给 Rust 脚本自己决定默认值（与拆分前的用法一致）
        bash native/build_native.sh ${2:+"$2"}
        ;;

    test)
        check_flutter_commands
        echo "🧪 运行 flutter test..."
        puro flutter test "$@"
        ;;

    build)
        if [[ "$PLATFORM" == "ohos" ]]; then
            check_ohos_flutter
        else
            check_flutter_commands
        fi
        # 在第一次修改文件之前就设置 trap，确保任何阶段失败都能恢复
        trap 'restore_build_number; restore_ohos_app_json' EXIT
        backup_ohos_app_json
        update_build_number
        # 鸿蒙构建由 build_ohos 内部用 OHOS Flutter 解析依赖
        if [[ "$PLATFORM" != "ohos" ]]; then
            puro flutter pub get
        fi
        run_flutter_build "$PLATFORM"
        restore_build_number
        restore_ohos_app_json
        trap - EXIT
        ;;

    all|"")
        check_flutter_commands
        if [[ "$PLATFORM" == "ohos" ]]; then
            check_ohos_flutter
        fi
        # 在第一次修改文件之前就设置 trap，确保任何阶段失败都能恢复
        trap 'restore_build_number; restore_ohos_app_json' EXIT
        backup_ohos_app_json
        update_build_number
        puro flutter pub get
        generate_icons
        generate_splash
        run_build_runner
        run_flutter_build "$PLATFORM"
        restore_build_number
        restore_ohos_app_json
        trap - EXIT
        echo "✅ 所有构建任务已完成！"
        ;;

    help|--help|-h)
        show_help
        ;;

    *)
        echo "❌ 错误: 未知参数 '$ACTION'"
        echo ""
        show_help
        exit 1
        ;;
esac