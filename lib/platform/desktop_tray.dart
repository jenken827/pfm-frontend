import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:pfm/l10n/l10n.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// 桌面端托盘服务实现（Windows/macOS/Linux）
class DesktopTray implements TrayListener {
  static final DesktopTray _instance = DesktopTray._();
  static DesktopTray get instance => _instance;

  /// 已应用的托盘文案（避免每次 build 都重设）
  static String? _appliedTooltip;

  DesktopTray._();

  /// 初始化托盘和窗口管理
  static Future<void> init() async {
    await _instance._initWindowManager();
    await _instance._initTray();
  }

  /// 初始化窗口管理器
  Future<void> _initWindowManager() async {
    await windowManager.ensureInitialized();

    // 不要设置 `backgroundColor`：window_manager 在 Windows 上会为此调用
    // SetWindowCompositionAttribute(ACCENT_ENABLE_TRANSPARENTGRADIENT)，
    // 一旦开了这个 accent 策略，DWM 画的标题栏文字与最小化/最大化/关闭按钮
    // 会和标题栏同色（看不见但能点）。保持默认背景即可，窗口内容由 Flutter 铺满。
    const windowOptions = WindowOptions(
      size: Size(1280, 720),
      center: true,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.normal,
    );

    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
      // 阻止窗口关闭，改为隐藏到托盘
      await windowManager.setPreventClose(true);
    });

    // 设置最小尺寸
    await windowManager.setMinimumSize(const Size(800, 600));
  }

  /// 初始化托盘图标
  Future<void> _initTray() async {
    // 根据平台选择图标格式
    final iconPath = Platform.isWindows
        ? 'assets/images/tray_icon.ico'
        : 'assets/images/logo.png';

    await trayManager.setIcon(iconPath);

    // 托盘提示与菜单跟随界面语言；启动时先用系统语言，App 起来后再按用户
    // 选择的语言刷新一次（见 [applyLocale]）
    final l10n = _localizationsFor(PlatformDispatcher.instance.locale);
    _appliedTooltip = l10n.tray_tooltip;
    await trayManager.setToolTip(l10n.tray_tooltip);
    await _setContextMenu(l10n);

    // 注册托盘监听器
    trayManager.addListener(_instance);
  }

  /// 按界面语言刷新托盘提示与右键菜单（幂等，可反复调用）
  static Future<void> applyLocale(Locale locale) async {
    if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) return;
    final l10n = _localizationsFor(locale);
    if (_appliedTooltip == l10n.tray_tooltip) return;
    _appliedTooltip = l10n.tray_tooltip;
    await trayManager.setToolTip(l10n.tray_tooltip);
    await _instance._setContextMenu(l10n);
  }

  /// 语言对应的文案（不支持的语言回落到第一个支持项，不抛异常）
  static AppLocalizations _localizationsFor(Locale locale) {
    final supported = AppLocalizations.supportedLocales.firstWhere(
      (l) => l.languageCode == locale.languageCode,
      orElse: () => AppLocalizations.supportedLocales.first,
    );
    return lookupAppLocalizations(supported);
  }

  /// 设置右键菜单
  Future<void> _setContextMenu(AppLocalizations l10n) async {
    final menu = Menu(
      items: [
        MenuItem(key: 'show_window', label: l10n.tray_menu_show_window),
        MenuItem.separator(),
        MenuItem(key: 'exit', label: l10n.tray_menu_exit),
      ],
    );
    await trayManager.setContextMenu(menu);
  }

  /// 显示窗口
  static Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  /// 隐藏窗口到托盘
  static Future<void> hideToTray() async {
    await windowManager.hide();
  }

  /// 销毁托盘
  static Future<void> destroy() async {
    trayManager.removeListener(_instance);
    await trayManager.destroy();
  }

  // === TrayListener 回调 ===

  @override
  void onTrayIconMouseDown() {
    // 单击托盘图标 - 显示窗口
    showWindow();
  }

  @override
  void onTrayIconMouseUp() {
    // 鼠标释放（Windows 不需要处理）
  }

  @override
  void onTrayIconRightMouseDown() {
    // 右键点击 - 显示菜单（macOS/Windows 自动处理）
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayIconRightMouseUp() {
    // 右键释放（Windows 不需要处理）
  }

  @override
  Future<void> onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'show_window':
        await showWindow();
        break;
      case 'exit':
        // 清理锁文件
        try {
          final lockFile = File(
            '${Platform.environment['TEMP'] ?? '/tmp'}/pfm_running.lock',
          );
          if (lockFile.existsSync()) {
            lockFile.deleteSync();
          }
        } catch (_) {}
        await destroy();
        exit(0);
    }
  }
}
