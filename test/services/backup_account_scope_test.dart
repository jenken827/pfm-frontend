import 'package:flutter_test/flutter_test.dart';
import 'package:pfm/services/local_storage.dart';

/// 备份配置与本地记录必须按「服务器 + 账号」隔离。
///
/// 回归背景：原先备份配置放在全局 settings box、相册/录音记录共用固定
/// config_id，第二账号会继承第一账号的目标目录和「已备份」记录，导致照片
/// 不再自动备份，甚至在错误目录下新建子目录并上传成功。
void main() {
  group('备份账号作用域', () {
    test('同一服务器的不同账号得到不同作用域', () {
      final first = LocalStorage.backupScopeIdFor(
        userId: 'user-a',
        serverUrl: 'https://files.example',
      );
      final second = LocalStorage.backupScopeIdFor(
        userId: 'user-b',
        serverUrl: 'https://files.example',
      );

      expect(first, isNot(second));
    });

    test('同一账号在不同服务器得到不同作用域', () {
      final first = LocalStorage.backupScopeIdFor(
        userId: 'user-a',
        serverUrl: 'https://one.example',
      );
      final second = LocalStorage.backupScopeIdFor(
        userId: 'user-a',
        serverUrl: 'https://two.example',
      );

      expect(first, isNot(second));
    });

    test('相同输入作用域稳定，且不会包含原始分隔符', () {
      final a = LocalStorage.backupScopeIdFor(
        userId: 'user-a',
        serverUrl: 'https://files.example',
      );
      final b = LocalStorage.backupScopeIdFor(
        userId: 'user-a',
        serverUrl: 'https://files.example',
      );

      expect(a, b);
      expect(a, isNotEmpty);
      expect(a.contains('|'), isFalse);
    });

    test('配置键与记录 ID 都带账号作用域前缀', () {
      final first = LocalStorage.backupScopedValueFor(
        'scope-a',
        'album_backup',
      );
      final second = LocalStorage.backupScopedValueFor(
        'scope-b',
        'album_backup',
      );

      expect(first, isNot(second));
      expect(first, 'backup:scope-a:album_backup');
      expect(second, 'backup:scope-b:album_backup');
    });

    test('未登录时使用独立命名空间，不读写全局备份键', () {
      expect(
        LocalStorage.backupScopedValueFor(null, 'albumBackupConfig'),
        'backup:signed_out:albumBackupConfig',
      );
    });
  });
}
