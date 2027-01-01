import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:pfm/api/api.dart';
import 'package:pfm/l10n/app_localizations.dart';
import 'package:pfm/pages/legal/legal_document_page.dart';
import 'package:pfm/utils/legal_links.dart';
import 'package:pfm/widgets/privacy_consent_dialog.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/models.dart';
import '../../router/router.dart';
import '../../services/services.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _isLoading = false;
  bool _authLoaded = false;
  bool _oidcEnabled = false;
  bool _localLoginEnabled = true;
  bool _privacyAccepted = false;
  bool _privacyDialogShowing = false;
  int _oidcPollGeneration = 0;
  final _ls = GetIt.I.get<LocalStorage>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _privacyAccepted = _ls.hasAcceptedPrivacyPolicy;
    if (_privacyAccepted) {
      _loadAuthConfig();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_requestPrivacyConsent());
      });
    }
  }

  /// 首次启动或尚未同意时弹出隐私政策与用户协议。
  Future<void> _requestPrivacyConsent() async {
    if (_privacyAccepted || _privacyDialogShowing) return;
    _privacyDialogShowing = true;
    bool accepted = false;
    try {
      accepted = await showPrivacyConsentDialog(context);
    } finally {
      _privacyDialogShowing = false;
    }
    if (!mounted) return;
    if (!accepted) {
      // 用户暂不同意：仍展示登录页，但禁用登录入口并保留提示。
      setState(() => _authLoaded = true);
      return;
    }

    try {
      await _ls.acceptPrivacyPolicy();
    } catch (_) {
      if (!mounted) return;
      final al = AppLocalizations.of(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(al.privacy_saveFailed)));
      return;
    }
    if (!mounted) return;
    setState(() => _privacyAccepted = true);
    await _loadAuthConfig();
  }

  Future<void> _loadAuthConfig() async {
    if (!_ls.fileServerConfigured) {
      if (mounted) setState(() => _authLoaded = true);
      return;
    }
    final result = await FmRepository().authConfig();
    if (!mounted) return;
    setState(() {
      _authLoaded = true;
      if (result.success && result.data != null) {
        _oidcEnabled = result.data!['oidc_enabled'] == true;
        _localLoginEnabled = result.data!['local_login_enabled'] != false;
      } else {
        _localLoginEnabled = true;
      }
    });
  }

  @override
  void dispose() {
    _oidcPollGeneration++;
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleOidcLogin() async {
    if (!_privacyAccepted) {
      unawaited(_requestPrivacyConsent());
      return;
    }
    if (_isLoading) return;
    final al = AppLocalizations.of(context);
    setState(() => _isLoading = true);
    final generation = ++_oidcPollGeneration;
    try {
      final repo = FmRepository();
      final start = await repo.oidcStart();
      if (!mounted || generation != _oidcPollGeneration) return;
      if (!start.success || start.data == null) {
        _showError(start.message ?? al.login_failed_generic);
        return;
      }
      final authUrl = start.data!['auth_url']?.toString() ?? '';
      final loginId = start.data!['login_id']?.toString() ?? '';
      if (authUrl.isEmpty || loginId.isEmpty) {
        _showError(al.login_failed_generic);
        return;
      }
      final launched = await launchUrl(
        Uri.parse(authUrl),
        mode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (!mounted || generation != _oidcPollGeneration) return;
      if (!launched) {
        _showError(al.login_oidc_browser_failed);
        return;
      }
      final deadline = DateTime.now().add(const Duration(minutes: 5));
      Map<String, dynamic>? result;
      while (mounted &&
          generation == _oidcPollGeneration &&
          DateTime.now().isBefore(deadline)) {
        await Future.delayed(const Duration(seconds: 1));
        if (!mounted || generation != _oidcPollGeneration) return;
        final poll = await repo.oidcPoll(loginId);
        if (!mounted || generation != _oidcPollGeneration) return;
        if (!poll.success) {
          _showError(poll.message ?? al.login_failed_generic);
          return;
        }
        final status = poll.data?['status']?.toString() ?? '';
        if (status == 'pending') continue;
        if (status == 'ok') {
          result = poll.data;
          break;
        }
        if (status == 'not_found') {
          _showError(al.login_oidc_timeout);
          return;
        }
        _showError(poll.data?['error']?.toString() ?? al.login_failed_generic);
        return;
      }
      if (result == null) {
        _showError(al.login_oidc_timeout);
        return;
      }
      final tokenValue = result['token']?.toString() ?? '';
      final user = User(
        id: result['user_id']?.toString() ?? '',
        name: result['name']?.toString() ?? '',
        email: (result['email']?.toString() ?? '').isEmpty
            ? null
            : result['email']?.toString(),
        roles: result['is_admin'] == true ? ['pfm_admin'] : ['pfm_user'],
      );
      if (tokenValue.isEmpty || user.id.isEmpty) {
        _showError(al.login_failed_generic);
        return;
      }
      final token = AuthToken()..accessToken = tokenValue;
      await _ls.saveToken(token);
      await _ls.saveUser(user);
      FmRepository().fetchTransferConfig();
      triggerAlbumAutoBackup();
      if (mounted) _navigateToHome();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    final al = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message.isEmpty ? al.login_failed_generic : message),
      ),
    );
  }

  /// 本地认证登录（账号密码 → 服务端签发 JWT）
  Future<void> _handleLocalLogin() async {
    if (!_privacyAccepted) {
      unawaited(_requestPrivacyConsent());
      return;
    }
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty || _isLoading) return;

    final al = AppLocalizations.of(context);
    setState(() => _isLoading = true);
    try {
      final result = await FmRepository().loginWithPassword(
        username: username,
        password: password,
      );
      if (!result.success || result.data == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(result.message ?? al.login_failed_generic)),
          );
        }
        return;
      }

      final login = result.data!;
      // 保存 token 与用户信息
      final token = AuthToken()..accessToken = login.token;
      await _ls.saveToken(token);
      final user = User(
        id: login.userId,
        name: login.name,
        email: login.email.isEmpty ? null : login.email,
        roles: login.isAdmin ? ['pfm_admin'] : ['pfm_user'],
      );
      await _ls.saveUser(user);
      // 异步获取传输服务配置（非阻塞）
      FmRepository().fetchTransferConfig();

      // 登录成功后补一次相册自动备份（登录前冷启动不触发，仅移动端生效）
      triggerAlbumAutoBackup();

      if (mounted) {
        _navigateToHome();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(al.login_failed('$e'))));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _navigateToHome() {
    const HomeRoute().go(context);
  }

  /// 显示设置文件服务器对话框
  Future<void> _showServerConfigDialog() async {
    final controller = TextEditingController(text: _ls.fileServer ?? '');
    final al = AppLocalizations.of(context);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(al.login_setServer),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: al.login_serverHint,
            prefixIcon: Icon(Icons.link),
          ),
          autofocus: true,
          keyboardType: TextInputType.url,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(al.common_cancel),
          ),
          FilledButton(
            onPressed: () async {
              final url = controller.text.trim();
              if (url.isNotEmpty) {
                await _ls.saveFileServer(url);
                if (ctx.mounted && mounted) {
                  context.read<FmRepository>().setBaseUrl(url);
                  Navigator.pop(ctx);
                  if (_privacyAccepted) unawaited(_loadAuthConfig());
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(al.login_serverSaved)));
                  setState(() {}); // 刷新界面显示新地址
                }
              }
            },
            child: Text(al.common_save),
          ),
        ],
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final al = AppLocalizations.of(context);
    final screenSize = MediaQuery.of(context).size;
    final isWideScreen = screenSize.width > 600;

    // 登录入口可用性：已配置文件服务器即可登录
    final canLogin = _ls.fileServerConfigured;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isWideScreen ? 400 : double.infinity,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Logo
                Image.asset(
                  'assets/images/logo-mark.png',
                  width: 80,
                  height: 80,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 24),

                // Title
                Text(
                  al.app_name,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),

                // Subtitle
                Text(
                  al.login_subtitle,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 48),

                if (!_authLoaded) ...[
                  const Center(child: CircularProgressIndicator()),
                ] else ...[
                  if (_oidcEnabled) ...[
                    FilledButton.icon(
                      onPressed: canLogin && !_isLoading && _privacyAccepted
                          ? _handleOidcLogin
                          : null,
                      icon: _isLoading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.verified_user_outlined),
                      label: Text(
                        _isLoading
                            ? al.login_oidc_waiting
                            : al.login_oidc_button,
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                    if (_localLoginEnabled) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(al.login_or),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ],
                  if (_localLoginEnabled) ...[
                    TextField(
                      controller: _usernameController,
                      enabled: !_isLoading && _privacyAccepted,
                      decoration: InputDecoration(
                        labelText: al.login_username,
                        prefixIcon: const Icon(Icons.person_outline),
                        border: const OutlineInputBorder(),
                      ),
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.username],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _passwordController,
                      enabled: !_isLoading && _privacyAccepted,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: al.login_password,
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                      ),
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _handleLocalLogin(),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: canLogin && !_isLoading && _privacyAccepted
                          ? _handleLocalLogin
                          : null,
                      icon: _isLoading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.login),
                      label: Text(
                        _isLoading ? al.login_signingIn : al.login_signIn,
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      al.login_localHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ] else if (!_oidcEnabled) ...[
                    Text(
                      al.login_local_disabled,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
                const SizedBox(height: 16),
                if (!_privacyAccepted) ...[
                  _PrivacyRequiredCard(
                    onReview: () => unawaited(_requestPrivacyConsent()),
                  ),
                  const SizedBox(height: 12),
                ],
                const _PrivacyNotice(),
                const SizedBox(height: 16),

                // Server Config Button (Tonal)
                OutlinedButton.icon(
                  onPressed: _isLoading ? null : _showServerConfigDialog,
                  icon: const Icon(Icons.dns),
                  label: Text(
                    al.login_fileServer(_ls.fileServer ?? al.login_notSet),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),

                if (!_ls.fileServerConfigured) ...[
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 20,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            al.login_serverRequired,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PrivacyRequiredCard extends StatelessWidget {
  const _PrivacyRequiredCard({required this.onReview});

  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            AppLocalizations.of(context).privacy_requiredHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onErrorContainer,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: colorScheme.onErrorContainer,
            ),
            onPressed: onReview,
            child: Text(AppLocalizations.of(context).privacy_reviewAction),
          ),
        ],
      ),
    );
  }
}

class _PrivacyNotice extends StatelessWidget {
  const _PrivacyNotice();

  @override
  Widget build(BuildContext context) {
    final al = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final style = theme.textTheme.bodySmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    return Column(
      children: [
        Text(
          al.privacy_noticePrefix,
          style: style,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _LegalLinkButton(
              label: al.privacy_userAgreement,
              assetPath: LegalLinks.userAgreementAsset,
            ),
            Text(al.privacy_and, style: style),
            _LegalLinkButton(
              label: al.privacy_policy,
              assetPath: LegalLinks.privacyPolicyAsset,
            ),
          ],
        ),
      ],
    );
  }
}

class _LegalLinkButton extends StatelessWidget {
  const _LegalLinkButton({required this.label, required this.assetPath});

  final String label;
  final String assetPath;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: theme.textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: () =>
          openLegalDocument(context, title: label, assetPath: assetPath),
      child: Text(label),
    );
  }
}
