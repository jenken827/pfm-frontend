import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_ce/hive.dart';
import 'package:pfm/models/models.dart';
import 'package:pfm/services/transfer_storage.dart';
import 'package:pfm_proto/native/enum.pb.dart';
import 'package:talker_flutter/talker_flutter.dart';

class _Scope {
  String? value;
}

void main() {
  late Directory dir;
  late Box<Map> uploadBox;
  late Box<Map> downloadBox;
  late _Scope scope;
  late TransferStorage storage;

  setUp(() async {
    // 去重跳过的日志会从 GetIt 取 Talker
    if (!GetIt.I.isRegistered<Talker>()) {
      GetIt.I.registerSingleton<Talker>(Talker());
    }
    dir = await Directory.systemTemp.createTemp('pfm_transfer_scope');
    Hive.init(dir.path);
    uploadBox = await Hive.openBox<Map>('upload_tasks');
    downloadBox = await Hive.openBox<Map>('download_tasks');
    scope = _Scope();
    storage = TransferStorage.openForTesting(
      uploadBox: uploadBox,
      downloadBox: downloadBox,
      currentScope: () => scope.value,
    );
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  UploadTaskRecord upload(String id) => UploadTaskRecord(
    id: id,
    filepath: '/tmp/$id.bin',
    filename: '$id.bin',
    fileSize: 10,
    parentId: 'folder-1',
  );

  DownloadTaskRecord download(String id, String fileId) => DownloadTaskRecord(
    id: id,
    fileId: fileId,
    filename: '$id.bin',
    fileSize: 10,
    savePath: '/tmp/$id.bin',
  );

  test('上传任务按账号作用域隔离，切换账号后看不到旧任务', () async {
    scope.value = 'server-a|user-1';
    await storage.addUploadTask(upload('a-1'));

    expect((await storage.getAllUploadTasksAsync()).map((t) => t.id), ['a-1']);
    expect((await storage.countAllUploadTasks())['pending'], 1);

    scope.value = 'server-a|user-2';
    expect(await storage.getAllUploadTasksAsync(), isEmpty);
    expect(await storage.getUploadTaskAsync('a-1'), isNull);
    expect((await storage.countAllUploadTasks())['pending'], 0);
    expect(await storage.getNextPendingUploadTaskAsync(), isNull);

    // 另一账号不能通过旧 id 更新、删除或恢复它。
    await storage.updateUploadTask('a-1', status: UploadStatus.COMPLETED);
    await storage.deleteUploadTask('a-1');
    expect(await storage.resumeUploadTasks('a-1'), isEmpty);

    scope.value = 'server-a|user-1';
    final restored = await storage.getUploadTaskAsync('a-1');
    expect(restored, isNotNull);
    expect(restored!.status, UploadStatus.PENDING);
  });

  test('批量新增上传任务也写入当前账号作用域', () async {
    scope.value = 'server-a|user-1';
    await storage.addUploadTasksBatch([upload('a-1'), upload('a-2')]);

    expect((await storage.getAllUploadTasksAsync()).length, 2);

    scope.value = 'server-a|user-2';
    await storage.addUploadTasksBatch([upload('b-1')]);
    expect((await storage.getAllUploadTasksAsync()).map((t) => t.id), ['b-1']);
  });

  test('清理与重试只影响当前账号的任务', () async {
    scope.value = 'server-a|user-1';
    await storage.addUploadTask(upload('a-failed'));
    await storage.updateUploadTask('a-failed', status: UploadStatus.FAILED);

    scope.value = 'server-a|user-2';
    await storage.addUploadTask(upload('b-failed'));
    await storage.updateUploadTask('b-failed', status: UploadStatus.FAILED);

    final retried = await storage.retryFailedUploadTasks();
    expect(retried, ['b-failed']);
    expect(
      (await storage.getUploadTaskAsync('b-failed'))!.status,
      UploadStatus.PENDING,
    );

    await storage.clearUploadCompleted();
    await storage.deleteUploadTask(null);
    expect(await storage.getAllUploadTasksAsync(), isEmpty);

    scope.value = 'server-a|user-1';
    final untouched = await storage.getUploadTaskAsync('a-failed');
    expect(untouched, isNotNull);
    expect(untouched!.status, UploadStatus.FAILED);
  });

  test('下载任务同样按账号作用域隔离', () async {
    scope.value = 'server-a|user-1';
    await storage.addDownloadTask(download('a-1', 'file-a'));
    expect((await storage.getAllDownloadTasksAsync()).map((t) => t.id), [
      'a-1',
    ]);

    scope.value = 'server-a|user-2';
    expect(await storage.getAllDownloadTasksAsync(), isEmpty);
    expect(await storage.getDownloadTaskAsync('a-1'), isNull);
    expect(await storage.countDownloadTasksByStatus(DownloadStatus.pending), 0);

    await storage.addDownloadTask(download('a-2', 'file-b'));
    expect((await storage.getAllDownloadTasksAsync()).map((t) => t.id), [
      'a-2',
    ]);

    scope.value = 'server-a|user-1';
    expect((await storage.getAllDownloadTasksAsync()).map((t) => t.id), [
      'a-1',
    ]);
  });

  test('目录下载允许为同一文件新建重复下载任务', () async {
    scope.value = 'server-a|user-1';
    await storage.addDownloadTask(download('a-1', 'same-file'));

    // 默认行为仍然按 fileId 去重
    await storage.addDownloadTask(download('a-2', 'same-file'));
    expect((await storage.getAllDownloadTasksAsync()).map((t) => t.id), [
      'a-1',
    ]);

    await storage.addDownloadTask(
      download('a-3', 'same-file'),
      allowDuplicate: true,
    );
    expect(
      (await storage.getAllDownloadTasksAsync()).map((t) => t.id).toSet(),
      {'a-1', 'a-3'},
    );
  });

  test('升级前没有作用域字段的旧任务不会显示给任何账号', () async {
    await uploadBox.put('legacy', upload('legacy').toJson());

    scope.value = 'server-a|user-1';
    expect(await storage.getAllUploadTasksAsync(), isEmpty);
    expect(await storage.getUploadTaskAsync('legacy'), isNull);
  });
}
