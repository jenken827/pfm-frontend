import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// 启动失败时的兜底界面。
///
/// 启动流程里的任何异常都会被 `main()` 捕获并渲染成这一屏，保证窗口能画出
/// 第一帧（桌面端窗口要等第一帧才显示），用户看到的是可读的错误信息而不是
/// 一个永远的白窗口。
class StartupFailureApp extends StatefulWidget {
  const StartupFailureApp({super.key, required this.error, this.stack});

  final Object error;
  final StackTrace? stack;

  @override
  State<StartupFailureApp> createState() => _StartupFailureAppState();
}

class _StartupFailureAppState extends State<StartupFailureApp> {
  String? _logDir;

  @override
  void initState() {
    super.initState();
    _resolveLogDir();
  }

  Future<void> _resolveLogDir() async {
    try {
      final support = await getApplicationSupportDirectory();
      if (!mounted) return;
      setState(() => _logDir = '${support.path}/logs');
    } catch (_) {
      // 连目录都取不到时就不显示日志路径
    }
  }

  String get _details => '${widget.error}\n\n${widget.stack ?? ''}';

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _details));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('错误信息已复制到剪贴板')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '启动失败',
      theme: ThemeData(colorSchemeSeed: Colors.red, useMaterial3: true),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.error_outline, color: theme.colorScheme.error),
                    const SizedBox(width: 8),
                    Text('启动失败', style: theme.textTheme.headlineSmall),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '应用没有完成启动，初始化过程中出错了。本地登录状态、'
                  '服务器地址等数据可能已被重置，重新登录即可恢复使用。',
                  style: theme.textTheme.bodyMedium,
                ),
                if (_logDir != null) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    '日志目录：$_logDir',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        _details,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _copy,
                      icon: const Icon(Icons.copy),
                      label: const Text('复制错误信息'),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '重开应用仍失败时，请把这一屏或日志提供出来。',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
