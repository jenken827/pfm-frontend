import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pfm/l10n/app_localizations.dart';
import 'package:pfm/design/design_tokens.dart';
import 'package:pfm/pages/legal/legal_document_page.dart';
import 'package:pfm/utils/legal_links.dart';
import 'package:url_launcher/url_launcher.dart';

/// 关于页面
class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

/// 构建标识（`<构建日期>-<短 commit>`），构建期由 `--dart-define=PFM_BUILD=...` 注入。
///
/// 不直接用 PackageInfo.buildNumber：--split-per-abi 会把它改写成
/// `abiIndex*1000+base`，日期语义丢失；源码里也不放占位符，没注入就整段不显示。
const _buildId = String.fromEnvironment('PFM_BUILD');

/// 项目主仓库；客户端源码仓库可从其 README 进入。
const _sourceCodeGitHubUrl = 'https://github.com/jenken827/pfm';
const _sourceCodeGitHubLabel = 'github.com/jenken827/pfm';
const _sourceCodeGitCodeUrl = 'https://gitcode.com/jenken827/pfm';
const _sourceCodeGitCodeLabel = 'gitcode.com/jenken827/pfm';

class _AboutPageState extends State<AboutPage> {
  PackageInfo? _packageInfo;

  /// 版本号；有构建标识时拼在后面，一处就能看出装的是哪次构建。
  String _versionLabel(AppLocalizations al) {
    final version = _packageInfo?.version ?? al.common_loading;
    return _buildId.isEmpty ? version : '$version ($_buildId)';
  }

  @override
  void initState() {
    super.initState();
    _loadPackageInfo();
  }

  Future<void> _loadPackageInfo() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _packageInfo = info;
      });
    }
  }

  Future<void> _openSourceCode(String url) async {
    final al = AppLocalizations.of(context);
    try {
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (launched) return;
    } catch (_) {
      // 统一按打开失败提示，避免把平台异常直接暴露给用户。
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(al.about_openSourceFailed)));
  }

  Future<void> _openLegalDocument({
    required String title,
    required String assetPath,
  }) async {
    await openLegalDocument(context, title: title, assetPath: assetPath);
  }

  @override
  Widget build(BuildContext context) {
    final al = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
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
                  al.about_title,
                  style: PfmTypography.titleLarge.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: PfmSpacing.xxxl),

            // 应用图标和名称
            _buildAppHeader(),
            const SizedBox(height: PfmSpacing.xxxl),

            // 应用介绍
            _buildIntroCard(al),
            const SizedBox(height: PfmSpacing.xxxl),

            // 版本与源码
            Card(
              child: Column(
                children: [
                  _buildInfoTile(
                    icon: Icons.info_outline,
                    iconBackground: PfmColors.primarySurface,
                    iconColor: PfmColors.primary,
                    title: al.about_version,
                    subtitle: _versionLabel(al),
                  ),
                  const Divider(height: 1, indent: 56),
                  _buildInfoTile(
                    icon: Icons.code,
                    iconBackground: PfmColors.primarySurface,
                    iconColor: PfmColors.primary,
                    title: al.about_sourceGithub,
                    subtitle: _sourceCodeGitHubLabel,
                    onTap: () => _openSourceCode(_sourceCodeGitHubUrl),
                  ),
                  const Divider(height: 1, indent: 56),
                  _buildInfoTile(
                    icon: Icons.code,
                    iconBackground: PfmColors.primarySurface,
                    iconColor: PfmColors.primary,
                    title: al.about_sourceGitcode,
                    subtitle: _sourceCodeGitCodeLabel,
                    onTap: () => _openSourceCode(_sourceCodeGitCodeUrl),
                  ),
                  const Divider(height: 1, indent: 56),
                  _buildInfoTile(
                    icon: Icons.description_outlined,
                    iconBackground: PfmColors.primarySurface,
                    iconColor: PfmColors.primary,
                    title: al.privacy_userAgreement,
                    subtitle: al.privacy_viewDocument,
                    onTap: () => _openLegalDocument(
                      title: al.privacy_userAgreement,
                      assetPath: LegalLinks.userAgreementAsset,
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                  _buildInfoTile(
                    icon: Icons.privacy_tip_outlined,
                    iconBackground: PfmColors.primarySurface,
                    iconColor: PfmColors.primary,
                    title: al.privacy_policy,
                    subtitle: al.privacy_viewDocument,
                    onTap: () => _openLegalDocument(
                      title: al.privacy_policy,
                      assetPath: LegalLinks.privacyPolicyAsset,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: PfmSpacing.xxxxl),

            // 版权信息
            _buildCopyright(al),
          ],
        ),
      ),
    );
  }

  Widget _buildAppHeader() {
    final al = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        children: [
          Image.asset(
            'assets/images/logo-mark.png',
            width: 80,
            height: 80,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: PfmSpacing.lg),
          Text(
            _packageInfo?.appName ?? al.app_name,
            style: PfmTypography.displayMedium.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: PfmSpacing.xs),
          Text(
            al.about_appTitle,
            style: PfmTypography.bodyMedium.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntroCard(AppLocalizations al) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PfmSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 20,
                  color: PfmColors.primary,
                ),
                const SizedBox(width: PfmSpacing.sm),
                Text(
                  al.about_descriptionTitle,
                  style: PfmTypography.titleMedium.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: PfmSpacing.md),
            Text(
              al.about_description,
              style: PfmTypography.bodyMedium.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.7,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoTile({
    required IconData icon,
    required String title,
    required String subtitle,
    Color? iconColor,
    Color? iconBackground,
    VoidCallback? onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PfmSpacing.lg,
        vertical: PfmSpacing.md,
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBackground ?? colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(PfmRadius.sm),
            ),
            child: Icon(
              icon,
              color: iconColor ?? colorScheme.onSurfaceVariant,
              size: 18,
            ),
          ),
          const SizedBox(width: PfmSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: PfmTypography.bodyLarge.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: PfmSpacing.xs),
                Text(
                  subtitle,
                  style: PfmTypography.labelSmall.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: PfmSpacing.sm),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }

  Widget _buildCopyright(AppLocalizations al) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Text(
        '© 2026 ${al.app_name}',
        style: PfmTypography.labelSmall.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
