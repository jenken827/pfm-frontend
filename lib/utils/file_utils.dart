import 'dart:io';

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
      return File(path).exists();
    }

    // 如果文件不存在且未被预留，直接返回原路径
    if (!await isTaken(basePath)) {
      return basePath;
    }

    // 分离文件名和扩展名
    final lastSeparator = basePath.lastIndexOf(Platform.pathSeparator);
    final dir = basePath.substring(0, lastSeparator);
    final fileName = basePath.substring(lastSeparator + 1);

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
      final newPath = '$dir${Platform.pathSeparator}$newName';

      if (!await isTaken(newPath)) {
        return newPath;
      }

      counter++;

      // 防止无限循环
      if (counter > 10000) {
        // 使用时间戳作为后备方案
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        return '$dir${Platform.pathSeparator}${baseName}_$timestamp$extension';
      }
    }
  }
}
