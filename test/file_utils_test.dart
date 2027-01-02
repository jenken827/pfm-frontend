import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pfm/utils/file_utils.dart';

void main() {
  group('FileUtils.getUniqueFilePath', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pfm_file_utils_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('已存在的文件自动追加序号', () async {
      final basePath = '${tempDir.path}/photo.jpg';
      await File(basePath).writeAsString('existing');

      expect(
        await FileUtils.getUniqueFilePath(basePath),
        '${tempDir.path}/photo (1).jpg',
      );
    });

    test('批量下载时预留尚未落盘的路径', () async {
      final basePath = '${tempDir.path}/photo.jpg';
      final reservedPaths = <String>{basePath};

      final first = await FileUtils.getUniqueFilePath(
        basePath,
        reservedPaths: reservedPaths,
      );
      reservedPaths.add(first);
      final second = await FileUtils.getUniqueFilePath(
        basePath,
        reservedPaths: reservedPaths,
      );

      expect(first, '${tempDir.path}/photo (1).jpg');
      expect(second, '${tempDir.path}/photo (2).jpg');
    });

    test('原始文件已存在且同批还有同名冲突文件时仍能错开', () async {
      final basePath = '${tempDir.path}/photo.jpg';
      await File(basePath).writeAsString('existing');
      final reservedPaths = <String>{};

      final first = await FileUtils.getUniqueFilePath(
        basePath,
        reservedPaths: reservedPaths,
      );
      reservedPaths.add(first);
      final second = await FileUtils.getUniqueFilePath(
        '${tempDir.path}/photo (1).jpg',
        reservedPaths: reservedPaths,
      );

      expect(first, '${tempDir.path}/photo (1).jpg');
      expect(second, '${tempDir.path}/photo (1) (1).jpg');
    });
  });
}
