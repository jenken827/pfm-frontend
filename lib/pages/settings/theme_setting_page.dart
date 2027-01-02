import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:pfm/l10n/app_localizations.dart';

import '../../services/services.dart';

import 'package:pfm/design/design_tokens.dart';

/// 主题设置页面
class ThemeSettingPage extends StatelessWidget {
  const ThemeSettingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final al = AppLocalizations.of(context);
    final ls = GetIt.I.get<LocalStorage>();
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobileScreen = screenWidth < PfmConstraints.mobileBreakpoint;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: isMobileScreen ? PfmSpacing.lg : PfmSpacing.xxxxl,
            vertical: PfmSpacing.xxl,
          ),
          children: [
            // 返回按钮 + 标题
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: PfmSpacing.sm),
                Text(
                  al.theme_title,
                  style: PfmTypography.titleLarge.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: PfmSpacing.xxxl),

            // 主题模式
            Text(
              al.theme_mode,
              style: PfmTypography.titleSmall.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: PfmSpacing.md),
            Card(
              child: RadioGroup<ThemeMode>(
                groupValue: ls.themeLanguage.themeMode,
                onChanged: (ThemeMode? value) async {
                  if (value != null) {
                    final tl = ls.themeLanguage.copyWith(themeMode: value);
                    await ls.saveThemeLanguage(tl);
                  }
                },
                child: Column(
                  children: [
                    RadioListTile<ThemeMode>(
                      title: Text(
                        al.theme_light,
                        style: TextStyle(color: colorScheme.onSurface),
                      ),
                      subtitle: Text(
                        al.theme_lightDesc,
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                      value: ThemeMode.light,
                    ),
                    RadioListTile<ThemeMode>(
                      title: Text(
                        al.theme_dark,
                        style: TextStyle(color: colorScheme.onSurface),
                      ),
                      subtitle: Text(
                        al.theme_darkDesc,
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                      value: ThemeMode.dark,
                    ),
                    RadioListTile<ThemeMode>(
                      title: Text(
                        al.theme_system,
                        style: TextStyle(color: colorScheme.onSurface),
                      ),
                      subtitle: Text(
                        al.theme_systemDesc,
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                      value: ThemeMode.system,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: PfmSpacing.xxxl),

            // 主题颜色
            _ThemeColorSection(currentColor: ls.currentThemeName),
          ],
        ),
      ),
    );
  }
}

/// 主题颜色区域：标题、随机开关、色板网格。
class _ThemeColorSection extends StatefulWidget {
  const _ThemeColorSection({required this.currentColor});

  final String currentColor;

  @override
  State<_ThemeColorSection> createState() => _ThemeColorSectionState();
}

class _ThemeColorSectionState extends State<_ThemeColorSection> {
  final _ls = GetIt.I<LocalStorage>();
  late bool _isRandom;

  @override
  void initState() {
    super.initState();
    _isRandom = _ls.themeLanguage.themeName == 'random';
  }

  @override
  Widget build(BuildContext context) {
    final al = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              al.theme_color,
              style: PfmTypography.titleSmall.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Text(
              al.theme_random,
              style: PfmTypography.bodyMedium.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            Checkbox(
              value: _isRandom,
              onChanged: (bool? value) async {
                if (value == null) return;
                await _ls.saveThemeLanguage(
                  _ls.themeLanguage.copyWith(
                    themeName: value ? 'random' : _ls.currentThemeName,
                  ),
                );
                if (!mounted) return;
                setState(() => _isRandom = value);
              },
            ),
          ],
        ),
        const SizedBox(height: PfmSpacing.md),
        if (_isRandom)
          Text(
            al.theme_randomDesc,
            style: PfmTypography.bodyMedium.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          )
        else
          _ThemeColorGrid(currentColor: widget.currentColor),
      ],
    );
  }
}

/// 主题颜色选择网格。
class _ThemeColorGrid extends StatelessWidget {
  const _ThemeColorGrid({required this.currentColor});

  final String currentColor;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 120,
        mainAxisExtent: 82,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: AppTheme.colorSchemes.length,
      itemBuilder: (context, index) {
        final scheme = AppTheme.colorSchemes[index];
        return _ColorSchemeCard(
          scheme: scheme,
          isSelected: scheme.name == currentColor,
          onTap: () async {
            final ls = GetIt.I.get<LocalStorage>();
            await ls.saveThemeLanguage(
              ls.themeLanguage.copyWith(themeName: scheme.name),
            );
          },
        );
      },
    );
  }
}

class _ColorSchemeCard extends StatelessWidget {
  const _ColorSchemeCard({
    required this.scheme,
    required this.isSelected,
    required this.onTap,
  });

  final FlexScheme scheme;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final schemeColor = FlexColor.schemes[scheme]?.light;
    if (schemeColor == null) {
      return const SizedBox();
    }
    final theme = Theme.of(context);
    final primaryColor = schemeColor.primary;
    final secondaryColor = schemeColor.secondary;
    final tertiaryColor = schemeColor.tertiary;

    return Card(
      margin: EdgeInsets.zero,
      elevation: isSelected ? 4 : 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PfmRadius.md),
        side: isSelected
            ? BorderSide(color: theme.colorScheme.primary, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(PfmRadius.md),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: primaryColor,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(PfmRadius.sm),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(color: secondaryColor),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: tertiaryColor,
                        borderRadius: const BorderRadius.only(
                          topRight: Radius.circular(PfmRadius.sm),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PfmSpacing.sm,
                vertical: PfmSpacing.xs,
              ),
              child: Text(
                AppTheme.schemeDisplayName(scheme),
                style: PfmTypography.bodySmall.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                ),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
