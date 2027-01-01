import 'package:flutter/material.dart';

/// PFM 设计系统 - Design Tokens
/// 基于 Clean Minimal 设计方案
/// 所有设计相关的常量都集中管理

// ============================================
// 颜色系统
// ============================================

/// 品牌色
class PfmColors {
  PfmColors._();

  // 中性色 - 浅色模式（由 AppTheme 用于 surface / 文字 / 边框）
  static const Color lightBackground = Color(0xFFFAFAFA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceHover = Color(0xFFF5F5F5);
  static const Color lightBorder = Color(0xFFE8E8E8);
  static const Color lightTextPrimary = Color(0xFF1A1A1A);
  static const Color lightTextSecondary = Color(0xFF666666);
  static const Color lightTextMuted = Color(0xFF999999);

  // 中性色 - 深色模式
  static const Color darkBackground = Color(0xFF0F0F0F);
  static const Color darkSurface = Color(0xFF1A1A1A);
  static const Color darkSurfaceHover = Color(0xFF2A2A2A);
  static const Color darkBorder = Color(0xFF2A2A2A);
  static const Color darkTextPrimary = Color(0xFFE8E8E8);
  static const Color darkTextSecondary = Color(0xFFA0A0A0);
  static const Color darkTextMuted = Color(0xFF666666);

  /// 按当前上下文的主题亮度取扩展语义色。
  static PfmPalette of(BuildContext context) => PfmPalette.of(context);
}

/// 跟随当前主题亮度的语义色 / 文件类型色。
///
/// 品牌主色由 `ColorScheme` 提供（随主题色方案变化）；这里只收口
/// ColorScheme 没有的角色（成功 / 警告 / 信息 / 各文件类型）。所有页面
/// 必须通过 `PfmColors.of(context)` 取色，不能在页面里写死浅色或深色。
@immutable
class PfmPalette {
  const PfmPalette(this.brightness);

  final Brightness brightness;

  bool get isDark => brightness == Brightness.dark;

  // 状态色
  Color get success =>
      isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
  Color get successSurface =>
      isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
  Color get warning =>
      isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  Color get warningSurface =>
      isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7);
  Color get info => isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
  Color get infoSurface =>
      isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE);

  // 文件类型图标色（只保留克制的前景色，图标本身不再铺彩色底块）
  Color get image => isDark ? const Color(0xFFD0A0B4) : const Color(0xFFB05A78);
  Color get video => isDark ? const Color(0xFFB6A5DE) : const Color(0xFF7A63B3);
  Color get audio => isDark ? const Color(0xFF8BC0C9) : const Color(0xFF3D8290);
  Color get document =>
      isDark ? const Color(0xFF8CC1A8) : const Color(0xFF4B8169);
  Color get archive =>
      isDark ? const Color(0xFFD0B487) : const Color(0xFF947445);
  Color get font => isDark ? const Color(0xFFA6A3D8) : const Color(0xFF645FAD);
  Color get application =>
      isDark ? const Color(0xFFA3B0C2) : const Color(0xFF68778D);

  /// 按当前上下文的主题亮度取语义色。
  static PfmPalette of(BuildContext context) {
    return PfmPalette(Theme.of(context).brightness);
  }
}

// ============================================
// 间距系统
// ============================================

class PfmSpacing {
  PfmSpacing._();

  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
  static const double xxxl = 32.0;
  static const double xxxxl = 40.0;

  /// 同一 Scaffold 内有右下角 FAB 的滚动列表底部留白。
  ///
  /// FAB 高 56 + 底部默认间距 16，再留余量；保证最后一行能滚到 FAB 上方，
  /// 行尾菜单 / 复选框不会被遮挡。ListView / GridView 都要带这个底部 padding。
  static const double fabClearance = 96.0;
}

// ============================================
// 圆角系统
// ============================================

class PfmRadius {
  PfmRadius._();

  static const double xs = 4.0;
  static const double sm = 6.0;
  static const double md = 8.0;
  static const double lg = 12.0;
  static const double xl = 16.0;
  static const double full = 999.0;
}

// ============================================
// 阴影系统
// ============================================

class PfmShadows {
  PfmShadows._();

  static const List<BoxShadow> sm = [
    BoxShadow(color: Color(0x0A000000), blurRadius: 2, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> md = [
    BoxShadow(color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, 4)),
  ];

  static const List<BoxShadow> lg = [
    BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 8)),
  ];
}

// ============================================
// 排版系统
// ============================================

class PfmTypography {
  PfmTypography._();

  // 全局字体：Noto Sans SC（OFL 开源，中英文统一字形）。
  // 避免 Windows 默认字体（Segoe UI + 系统中文回退）导致的中文粗细/颜色深浅不一致，
  // 打包进安装包，桌面端与移动端渲染一致。
  static const String fontFamily = 'NotoSansSC';

  // 大标题
  static const TextStyle displayLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    height: 1.2,
  );

  // 页面标题
  static const TextStyle displayMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    height: 1.3,
  );

  // 区域标题
  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    height: 1.4,
  );

  // 卡片标题
  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  // 小标题
  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  // 正文
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  // 正文小
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  // 正文更小
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  // 标签
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

  // 小标签
  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

  // 辅助文字
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.4,
  );

  // 统计数字
  static const TextStyle statValue = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    height: 1.2,
  );

  // 统计标签
  static const TextStyle statLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.3,
    height: 1.4,
  );
}

// ============================================
// 动画时长
// ============================================

class PfmDuration {
  PfmDuration._();

  static const Duration fast = Duration(milliseconds: 100);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);
}

// ============================================
// 尺寸约束
// ============================================

class PfmConstraints {
  PfmConstraints._();

  // 导航栏
  static const double navRailWidth = 220.0;
  static const double navRailWidthCompact = 72.0;
  static const double bottomNavHeight = 64.0;

  // 卡片
  static const double cardMinWidth = 180.0;
  static const double statCardMinWidth = 160.0;

  // 文件网格
  static const double fileGridMinWidth = 160.0;
  static const double fileGridMaxWidth = 220.0;

  // 响应式断点
  static const double mobileBreakpoint = 600.0;
  static const double tabletBreakpoint = 1024.0;
  static const double desktopBreakpoint = 1440.0;
}
