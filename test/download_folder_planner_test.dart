import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pfm/api/fm_repository.dart';
import 'package:pfm/services/download_folder_planner.dart';
import 'package:pfm_proto/native/enum.pbenum.dart' as pbenum;
import 'package:pfm_proto/native/file.pb.dart' as proto;

proto.File _folder(String id, String name) =>
    proto.File(id: id, name: name, type: pbenum.FileType.FOLDER);

proto.File _file(String id, String name) =>
    proto.File(id: id, name: name, type: pbenum.FileType.DOCUMENT);

void main() {
  group('DownloadFolderPlanner', () {
    late Directory tempDir;
    late String downloadDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pfm_folder_plan_');
      downloadDir = p.join(tempDir.path, 'Downloads');
      await Directory(downloadDir).create();
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('递归展开文件夹并保留目录结构，同时处理空文件夹', () async {
      final tree = <String, List<proto.File>>{
        'dir-photos': [_folder('dir-2024', '2024'), _file('file-a', 'a.jpg')],
        'dir-2024': [_file('file-b', 'b.jpg')],
        'dir-empty': [],
      };

      final plan = await DownloadFolderPlanner.plan(
        selected: [
          _folder('dir-photos', 'Photos'),
          _file('file-top', 'notes.txt'),
          _folder('dir-empty', 'Empty'),
        ],
        downloadDir: downloadDir,
        loadChildren: (id) async => tree[id] ?? const [],
      );

      expect(plan.directories, [
        p.join(downloadDir, 'Photos'),
        p.join(downloadDir, 'Empty'),
        p.join(downloadDir, 'Photos', '2024'),
      ]);
      expect(plan.entries.map((e) => e.file.id), [
        'file-top',
        'file-a',
        'file-b',
      ]);

      final topEntry = plan.entries.firstWhere((e) => e.file.id == 'file-top');
      expect(topEntry.savePath, p.join(downloadDir, 'notes.txt'));
      expect(topEntry.allowDuplicate, isFalse);

      final nestedEntry = plan.entries.firstWhere((e) => e.file.id == 'file-b');
      expect(
        nestedEntry.savePath,
        p.join(downloadDir, 'Photos', '2024', 'b.jpg'),
      );
      expect(nestedEntry.allowDuplicate, isTrue);
    });

    test('已存在的同名目录按目录合并，内部重名文件追加序号', () async {
      final existingDir = Directory(p.join(downloadDir, 'Photos'));
      await existingDir.create();
      await File(p.join(existingDir.path, 'a.jpg')).writeAsString('old');

      final plan = await DownloadFolderPlanner.plan(
        selected: [_folder('dir-photos', 'Photos')],
        downloadDir: downloadDir,
        loadChildren: (id) async => [_file('file-a', 'a.jpg')],
      );

      expect(plan.directories, [existingDir.path]);
      expect(
        plan.entries.single.savePath,
        p.join(existingDir.path, 'a (1).jpg'),
      );
      expect(plan.entries.single.allowDuplicate, isTrue);
    });

    test('同名位置是文件时目录追加序号，同批重复的目录名也会错开', () async {
      await File(p.join(downloadDir, 'Photos')).writeAsString('occupied');

      final plan = await DownloadFolderPlanner.plan(
        selected: [_folder('dir-1', 'Photos'), _folder('dir-2', 'Photos')],
        downloadDir: downloadDir,
        loadChildren: (id) async => const [],
      );

      expect(plan.directories, [
        p.join(downloadDir, 'Photos (1)'),
        p.join(downloadDir, 'Photos (2)'),
      ]);
    });

    test('loadAllChildren 自动翻页并返回全部子项', () async {
      final offsets = <int>[];
      final children = await DownloadFolderPlanner.loadAllChildren(
        folderId: 'dir',
        fetchPage:
            ({required parentId, required offset, required pageSize}) async {
              offsets.add(offset);
              expect(parentId, 'dir');
              expect(pageSize, 500);
              if (offset == 0) {
                return ApiResult(
                  success: true,
                  data: proto.FileListRespData(
                    files: [_file('f-1', 'a'), _file('f-2', 'b')],
                    total: 3,
                    hasMore: true,
                  ),
                );
              }
              return ApiResult(
                success: true,
                data: proto.FileListRespData(
                  files: [_file('f-3', 'c')],
                  total: 3,
                  hasMore: false,
                ),
              );
            },
      );

      expect(offsets, [0, 2]);
      expect(children.map((f) => f.id), ['f-1', 'f-2', 'f-3']);
    });

    test('loadAllChildren 遇到接口失败时抛出异常', () async {
      expect(
        () => DownloadFolderPlanner.loadAllChildren(
          folderId: 'dir',
          fetchPage: ({
            required parentId,
            required offset,
            required pageSize,
          }) async => ApiResult(success: false, message: '没有权限'),
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
