import 'package:flutter_test/flutter_test.dart';
import 'package:pfm/services/backup_target_validator.dart';
import 'package:pfm_proto/native/enum.pb.dart';
import 'package:pfm_proto/native/file.pb.dart';

void main() {
  GetFileInfoRespData folder() => GetFileInfoRespData()..type = FileType.FOLDER;

  group('备份目标目录预检', () {
    test('未选择目标目录时直接拒绝', () {
      expect(
        backupTargetProblem(folderId: '', success: false, info: null),
        '请先选择备份目标文件夹',
      );
      expect(
        backupTargetProblem(folderId: '  ', success: false, info: null),
        '请先选择备份目标文件夹',
      );
    });

    test('目录存在且是文件夹时通过', () {
      expect(
        backupTargetProblem(
          folderId: 'folder-1',
          success: true,
          info: folder(),
        ),
        isNull,
      );
    });

    test('接口失败（目录被删或无权访问）时提前拒绝', () {
      expect(
        backupTargetProblem(folderId: 'folder-1', success: false, info: null),
        '备份目标文件夹不存在或无权访问，请重新选择',
      );
    });

    test('目标记录不是文件夹时拒绝', () {
      final file = GetFileInfoRespData()..type = FileType.IMAGE;
      expect(
        backupTargetProblem(folderId: 'file-1', success: true, info: file),
        '备份目标路径不是文件夹，请重新选择',
      );
    });
  });
}
