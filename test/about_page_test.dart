import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pfm/l10n/app_localizations.dart';
import 'package:pfm/pages/settings/about_page.dart';

void main() {
  testWidgets('关于页展示版本、源码与法律文档入口', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: '云坞',
      packageName: 'com.shifangyuan.pfm',
      version: '1.5.1',
      buildNumber: '1',
      buildSignature: '',
    );

    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AboutPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('云坞是什么？'), findsOneWidget);
    expect(find.textContaining('个人文件管理器'), findsWidgets);
    expect(find.text('1.5.1'), findsOneWidget);
    expect(find.text('GitHub 源码'), findsOneWidget);
    expect(find.text('GitCode 源码'), findsOneWidget);
    expect(find.text('github.com/jenken827/pfm'), findsOneWidget);
    expect(find.text('gitcode.com/jenken827/pfm'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('《隐私政策》'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('《用户协议》'), findsOneWidget);
    expect(find.text('《隐私政策》'), findsOneWidget);

    expect(find.text('包名'), findsNothing);
    expect(find.text('技术栈'), findsNothing);
    expect(find.text('Flutter'), findsNothing);
    expect(find.text('Go'), findsNothing);
  });
}
