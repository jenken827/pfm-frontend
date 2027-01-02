import 'dart:io';

import 'package:path/path.dart' as p;

/// 文件工具类
class FileUtils {
  /// 生成唯一的文件路径
  ///
  /// 如果文件已存在，自动添加数字后缀
  /// 例如：file.txt → file (1).txt → file (2).txt
  ///
  /// 批量下载时，多个目标会在任务真正落盘前先一起取路径；传 [reservedPaths]
  /// 可把已分配给同批其它文件的路径也视为占用，避免它们被解析成同一个文件。
  static Future<String> getUniqueFilePath(
    String basePath, {
    Set<String>? reservedPaths,
  }) async {
    Future<bool> isTaken(String path) async {
      if (reservedPaths?.contains(path) ?? false) return true;
      // 同名目录也占用了这个文件路径，不能直接写进去。
      return await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.notFound;
    }

    // 如果文件不存在且未被预留，直接返回原路径
    if (!await isTaken(basePath)) {
      return basePath;
    }

    // 分离文件名和扩展名
    final dir = p.dirname(basePath);
    final fileName = p.basename(basePath);

    final lastDotIndex = fileName.lastIndexOf('.');
    String baseName;
    String extension = '';

    if (lastDotIndex > 0) {
      baseName = fileName.substring(0, lastDotIndex);
      extension = fileName.substring(lastDotIndex); // 包含点号
    } else {
      baseName = fileName;
    }

    // 尝试添加数字后缀
    int counter = 1;
    while (true) {
      final newName = '$baseName ($counter)$extension';
      final newPath = p.join(dir, newName);

      if (!await isTaken(newPath)) {
        return newPath;
      }

      counter++;

      // 防止无限循环
      if (counter > 10000) {
        // 使用时间戳作为后备方案
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        return p.join(dir, '${baseName}_$timestamp$extension');
      }
    }
  }

  /// 生成唯一的目录路径。
  ///
  /// 与文件不同：已存在的同名目录可以复用（按目录合并下载），但当同名位置
  /// 是文件、符号链接，或已被同批其它目标预留时，追加 ` (1)`、` (2)` 后缀。
  /// 目录名里的点号不当作扩展名处理，例如 `v1.2` → `v1.2 (1)`。
  static Future<String> getUniqueDirectoryPath(
    String basePath, {
    Set<String>? reservedPaths,
  }) async {
    Future<bool> isTaken(String path) async {
      if (reservedPaths?.contains(path) ?? false) return true;
      final type = await FileSystemEntity.type(path, followLinks: false);
      return type != FileSystemEntityType.notFound &&
          type != FileSystemEntityType.directory;
    }

    if (!await isTaken(basePath)) {
      return basePath;
    }

    final dir = p.dirname(basePath);
    final name = p.basename(basePath);
    int counter = 1;
    while (true) {
      final newPath = p.join(dir, '$name ($counter)');
      if (!await isTaken(newPath)) {
        return newPath;
      }

      counter++;

      if (counter > 10000) {
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        return p.join(dir, '${name}_$timestamp');
      }
    }
  }
}
