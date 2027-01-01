import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pfm/design/design_tokens.dart';
import 'package:pfm/design/file_type_style.dart';
import 'package:pfm/services/app_theme.dart';
import 'package:pfm_proto/native/enum.pbenum.dart';

void main() {
  group('AppTheme', () {
    test('主题名称决定 ColorScheme 主色', () {
      final material = AppTheme(themeName: FlexScheme.material.name).light();
      final blue = AppTheme(themeName: FlexScheme.blueM3.name).light();

      expect(blue.colorScheme.primary, isNot(material.colorScheme.primary));
      expect(
        blue.colorScheme.primaryContainer,
        isNot(material.colorScheme.primaryContainer),
      );
    });

    test('未知或不在展示列表里的主题名回退默认方案', () {
      final unknown = AppTheme(themeName: 'not-a-scheme');
      final legacy = AppTheme(themeName: FlexScheme.materialHc.name);
      final defaultTheme = AppTheme(themeName: AppTheme.defaultScheme.name);

      expect(unknown.scheme, AppTheme.defaultScheme);
      expect(legacy.scheme, AppTheme.defaultScheme);
      expect(
        unknown.light().colorScheme.primary,
        defaultTheme.light().colorScheme.primary,
      );
      expect(
        legacy.light().colorScheme.primary,
        defaultTheme.light().colorScheme.primary,
      );
    });

    test('浅色与深色保留中性底色并统一字体', () {
      final light = AppTheme(themeName: FlexScheme.blueM3.name).light();
      final dark = AppTheme(themeName: FlexScheme.blueM3.name).dark();

      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(light.scaffoldBackgroundColor, PfmColors.lightBackground);
      expect(dark.scaffoldBackgroundColor, PfmColors.darkBackground);
      expect(light.colorScheme.surface, PfmColors.lightSurface);
      expect(dark.colorScheme.surface, PfmColors.darkSurface);
      expect(light.textTheme.bodyMedium?.fontFamily, PfmTypography.fontFamily);
      expect(dark.textTheme.bodyMedium?.fontFamily, PfmTypography.fontFamily);
    });
  });

  testWidgets('语义色与文件类型样式跟随当前亮度', (tester) async {
    late PfmPalette lightPalette;
    late PfmFileTypeStyle lightImage;
    late PfmPalette darkPalette;
    late PfmFileTypeStyle darkImage;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme(themeName: FlexScheme.blueM3.name).light(),
        darkTheme: AppTheme(themeName: FlexScheme.blueM3.name).dark(),
        themeMode: ThemeMode.light,
        home: Builder(
          builder: (context) {
            lightPalette = PfmColors.of(context);
            lightImage = PfmFileTypeStyles.of(context, FileType.IMAGE);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme(themeName: FlexScheme.blueM3.name).light(),
        darkTheme: AppTheme(themeName: FlexScheme.blueM3.name).dark(),
        themeMode: ThemeMode.dark,
        home: Builder(
          builder: (context) {
            darkPalette = PfmColors.of(context);
            darkImage = PfmFileTypeStyles.of(context, FileType.IMAGE);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(lightPalette.isDark, isFalse);
    expect(darkPalette.isDark, isTrue);
    expect(lightImage.foreground, lightPalette.image);
    expect(darkImage.foreground, darkPalette.image);
    expect(lightImage.foreground, isNot(darkImage.foreground));
    expect(lightImage.background, Colors.transparent);
    expect(darkImage.background, Colors.transparent);
    expect(darkImage.icon, Icons.image);
  });
}
