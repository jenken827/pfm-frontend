import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';
import 'package:pfm/design/design_tokens.dart';

/// PFM 应用主题。
///
/// 主题色方案来自 [FlexScheme]（用户可以在主题设置里切换），浅色 / 深色
/// 两套主题都从同一个方案生成：由 `FlexThemeData` 派生 ColorScheme 的角色色，
/// 再用 PFM 的中性色 token 覆盖表面 / 文字 / 边框，保持 Clean Minimal 的
/// 中性底色，同时让主色、选中态、强调色随主题色变化。
final class AppTheme {
  AppTheme({required this.themeName});

  final String themeName;

  /// 主题设置页展示的色板：与 Homekeeper 一致，使用 FlexScheme 全量方案。
  ///
  /// `custom` 需要外部提供完整颜色表，不能作为可直接选用的预设，因此排除。
  static final List<FlexScheme> colorSchemes = List<FlexScheme>.unmodifiable(
    FlexScheme.values.where((scheme) => scheme != FlexScheme.custom),
  );

  static const FlexScheme defaultScheme = FlexScheme.material;

  /// 色板名称转成可读标签（`blueM3` → `Blue M3`）。
  static String schemeDisplayName(FlexScheme scheme) {
    final name = scheme.name;
    final buffer = StringBuffer();
    for (var i = 0; i < name.length; i++) {
      final char = name[i];
      final code = char.codeUnitAt(0);
      if (i > 0 && code >= 65 && code <= 90) {
        buffer.write(' ');
      }
      buffer.write(char);
    }
    final label = buffer.toString();
    return label[0].toUpperCase() + label.substring(1);
  }

  /// 把本地保存的主题名解析成当前色板列表中的 FlexScheme。
  ///
  /// 未知名称或已排除的方案一律回退默认方案，避免界面显示的色板与
  /// 实际主题不一致。
  FlexScheme get scheme {
    for (final candidate in colorSchemes) {
      if (candidate.name == themeName) return candidate;
    }
    return defaultScheme;
  }

  ThemeData light() => _build(Brightness.light);

  ThemeData dark() => _build(Brightness.dark);

  ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final baseScheme = isDark
        ? FlexThemeData.dark(scheme: scheme).colorScheme
        : FlexThemeData.light(scheme: scheme).colorScheme;

    final background = isDark
        ? PfmColors.darkBackground
        : PfmColors.lightBackground;
    final surface = isDark ? PfmColors.darkSurface : PfmColors.lightSurface;
    final surfaceHover = isDark
        ? PfmColors.darkSurfaceHover
        : PfmColors.lightSurfaceHover;
    final border = isDark ? PfmColors.darkBorder : PfmColors.lightBorder;
    final textPrimary = isDark
        ? PfmColors.darkTextPrimary
        : PfmColors.lightTextPrimary;
    final textSecondary = isDark
        ? PfmColors.darkTextSecondary
        : PfmColors.lightTextSecondary;

    final colorScheme = baseScheme.copyWith(
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      outline: border,
      outlineVariant: border.withValues(alpha: 0.5),
      surfaceDim: background,
      surfaceBright: surface,
      surfaceContainerLowest: background,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHover,
      surfaceContainerHighest: surfaceHover,
      error: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
      onError: isDark ? const Color(0xFF450A0A) : Colors.white,
      errorContainer: isDark
          ? const Color(0xFF7F1D1D)
          : const Color(0xFFFEE2E2),
      onErrorContainer: isDark
          ? const Color(0xFFFEE2E2)
          : const Color(0xFF7F1D1D),
    );

    final textTheme = _textTheme(textPrimary);

    return ThemeData(
      useMaterial3: true,
      fontFamily: PfmTypography.fontFamily,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      textTheme: textTheme,
      iconTheme: IconThemeData(color: textSecondary, size: 24),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PfmRadius.lg),
          side: BorderSide(color: border),
        ),
        margin: EdgeInsets.zero,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleTextStyle: PfmTypography.titleLarge.copyWith(color: textPrimary),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: colorScheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return PfmTypography.labelMedium.copyWith(
              color: colorScheme.primary,
            );
          }
          return PfmTypography.labelMedium.copyWith(color: textSecondary);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: colorScheme.primary, size: 24);
          }
          return IconThemeData(color: textSecondary, size: 24);
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: colorScheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: colorScheme.primary, size: 24),
        unselectedIconTheme: IconThemeData(color: textSecondary, size: 24),
        selectedLabelTextStyle: PfmTypography.labelMedium.copyWith(
          color: colorScheme.primary,
        ),
        unselectedLabelTextStyle: PfmTypography.labelMedium.copyWith(
          color: textSecondary,
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: PfmSpacing.lg,
          vertical: PfmSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PfmRadius.md),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PfmRadius.md),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PfmRadius.md),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PfmRadius.md),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        hintStyle: PfmTypography.bodyMedium.copyWith(
          color: isDark ? PfmColors.darkTextMuted : PfmColors.lightTextMuted,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: PfmSpacing.lg,
            vertical: PfmSpacing.md,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PfmRadius.md),
          ),
          textStyle: PfmTypography.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: BorderSide(color: border),
          padding: const EdgeInsets.symmetric(
            horizontal: PfmSpacing.lg,
            vertical: PfmSpacing.md,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PfmRadius.md),
          ),
          textStyle: PfmTypography.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: textSecondary,
          padding: const EdgeInsets.symmetric(
            horizontal: PfmSpacing.md,
            vertical: PfmSpacing.sm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PfmRadius.sm),
          ),
          textStyle: PfmTypography.labelLarge,
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: PfmSpacing.lg,
          vertical: PfmSpacing.xs,
        ),
        titleTextStyle: PfmTypography.bodyLarge.copyWith(color: textPrimary),
        subtitleTextStyle: PfmTypography.bodyMedium.copyWith(
          color: textSecondary,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PfmRadius.xl),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? surface : textPrimary,
        contentTextStyle: PfmTypography.bodyMedium.copyWith(
          color: isDark ? textPrimary : Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PfmRadius.md),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceHover,
        selectedColor: colorScheme.primaryContainer,
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PfmRadius.full),
        ),
        labelStyle: PfmTypography.labelMedium.copyWith(color: textPrimary),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(PfmRadius.xl),
          ),
        ),
      ),
    );
  }

  TextTheme _textTheme(Color primary) {
    TextStyle colorize(TextStyle style) => style.copyWith(color: primary);
    return TextTheme(
      displayLarge: colorize(PfmTypography.displayLarge),
      displayMedium: colorize(PfmTypography.displayMedium),
      displaySmall: colorize(PfmTypography.titleLarge),
      headlineLarge: colorize(PfmTypography.displayMedium),
      headlineMedium: colorize(PfmTypography.titleLarge),
      headlineSmall: colorize(PfmTypography.titleMedium),
      titleLarge: colorize(PfmTypography.titleLarge),
      titleMedium: colorize(PfmTypography.titleMedium),
      titleSmall: colorize(PfmTypography.titleSmall),
      bodyLarge: colorize(PfmTypography.bodyLarge),
      bodyMedium: colorize(PfmTypography.bodyMedium),
      bodySmall: colorize(PfmTypography.bodySmall),
      labelLarge: colorize(PfmTypography.labelLarge),
      labelMedium: colorize(PfmTypography.labelMedium),
      labelSmall: colorize(PfmTypography.labelSmall),
    );
  }
}
