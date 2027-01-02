import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pfm/utils/download_dir.dart';

void main() {
  group('DownloadDir.relativePublishDirFor', () {
    final writeDir = p.join('/tmp', 'pfm-downloads');

    test('嵌套文件返回相对子目录', () {
      final localPath = p.join(writeDir, 'Photos', '2024', 'a.jpg');
      expect(
        DownloadDir.relativePublishDirFor(
          localPath: localPath,
          writeDir: '$writeDir${p.separator}',
        ),
        p.join('Photos', '2024'),
      );
    });

    test('下载根目录下的文件返回空串', () {
      final localPath = p.join(writeDir, 'a.jpg');
      expect(
        DownloadDir.relativePublishDirFor(
          localPath: localPath,
          writeDir: writeDir,
        ),
        '',
      );
    });

    test('下载目录之外的路径返回空串', () {
      final localPath = p.join('/tmp', 'elsewhere', 'a.jpg');
      expect(
        DownloadDir.relativePublishDirFor(
          localPath: localPath,
          writeDir: writeDir,
        ),
        '',
      );
    });
  });
}
