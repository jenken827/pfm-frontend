import 'package:path/path.dart' as p;
import 'package:pfm/api/fm_repository.dart';
import 'package:pfm/utils/file_utils.dart';
import 'package:pfm_proto/native/enum.pbenum.dart' as pbenum;
import 'package:pfm_proto/native/file.pb.dart' as proto;

/// 分页请求一个目录的子项；由 UI 侧包装 FmRepository.getFileList 提供。
typedef DownloadFolderPageFetcher =
    Future<ApiResult<proto.FileListRespData>> Function({
      required String parentId,
      required int offset,
      required int pageSize,
    });

/// 拉取一个目录的全部子项（自动翻页）。
typedef DownloadFolderChildrenLoader = Future<List<proto.File>> Function(
  String folderId,
);

/// 一个待加入下载队列的文件及其本地目标路径。
class DownloadPlanEntry {
  const DownloadPlanEntry({
    required this.file,
    required this.fileName,
    required this.savePath,
    required this.allowDuplicate,
  });

  final proto.File file;
  final String fileName;
  final String savePath;

  /// 目录内递归出来的文件允许与历史任务重复（下载到新的目录位置），
  /// 顶层直接选中的文件沿用原来的去重行为。
  final bool allowDuplicate;
}

/// 一次批量/文件夹下载的本地计划。
class DownloadPlan {
  const DownloadPlan({required this.directories, required this.entries});

  /// 需要在本地下载目录中创建的目录路径（包含空目录）。
  final List<String> directories;

  final List<DownloadPlanEntry> entries;
}

/// 把选中的文件/文件夹展开成可下载的本地文件与目录。
class DownloadFolderPlanner {
  DownloadFolderPlanner._();

  static const int _pageSize = 500;

  /// 拉取目录的全部子项；[fetchPage] 返回失败时抛出异常。
  static Future<List<proto.File>> loadAllChildren({
    required String folderId,
    required DownloadFolderPageFetcher fetchPage,
  }) async {
    final children = <proto.File>[];
    var offset = 0;
    while (true) {
      final resp = await fetchPage(
        parentId: folderId,
        offset: offset,
        pageSize: _pageSize,
      );
      if (!resp.success) {
        throw Exception(resp.message ?? 'Failed to list folder');
      }
      final page = resp.data?.files.toList() ?? const <proto.File>[];
      children.addAll(page);
      offset += page.length;

      final hasMore = resp.data?.hasMore ?? false;
      final total = resp.data?.total ?? 0;
      if (!hasMore || page.isEmpty || (total > 0 && offset >= total)) {
        break;
      }
    }
    return children;
  }

  /// 展开选中的文件与文件夹。
  ///
  /// 目录按同名合并：本地已有同名目录时直接复用，里面的重名文件通过
  /// `FileUtils.getUniqueFilePath` 追加序号；同名位置是文件（或同批多个同名
  /// 文件夹）时，目录本身追加序号。文件夹内的文件标记 `allowDuplicate`，
  /// 避免被历史的已完成任务按 fileId 跳过而导致目录下载缺文件。
  static Future<DownloadPlan> plan({
    required List<proto.File> selected,
    required String downloadDir,
    required DownloadFolderChildrenLoader loadChildren,
  }) async {
    final directories = <String>[];
    final entries = <DownloadPlanEntry>[];
    final reservedPaths = <String>{};
    final pendingFolders = <({proto.File folder, String targetDir})>[];
    final visitedFolderIds = <String>{};

    for (final item in selected) {
      final name = _nameOf(item);
      if (item.type == pbenum.FileType.FOLDER) {
        final targetDir = await FileUtils.getUniqueDirectoryPath(
          p.join(downloadDir, name),
          reservedPaths: reservedPaths,
        );
        reservedPaths.add(targetDir);
        directories.add(targetDir);
        pendingFolders.add((folder: item, targetDir: targetDir));
        continue;
      }

      final savePath = await FileUtils.getUniqueFilePath(
        p.join(downloadDir, name),
        reservedPaths: reservedPaths,
      );
      reservedPaths.add(savePath);
      entries.add(
        DownloadPlanEntry(
          file: item,
          fileName: name,
          savePath: savePath,
          allowDuplicate: false,
        ),
      );
    }

    var index = 0;
    while (index < pendingFolders.length) {
      final current = pendingFolders[index++];
      // 服务端目录树理论上不会有环；这里仍按文件夹 id 去重，防异常数据死循环。
      if (!visitedFolderIds.add(current.folder.id)) continue;

      final children = await loadChildren(current.folder.id);
      for (final child in children) {
        final childName = _nameOf(child);
        if (child.type == pbenum.FileType.FOLDER) {
          final targetDir = await FileUtils.getUniqueDirectoryPath(
            p.join(current.targetDir, childName),
            reservedPaths: reservedPaths,
          );
          reservedPaths.add(targetDir);
          directories.add(targetDir);
          pendingFolders.add((folder: child, targetDir: targetDir));
        } else {
          final savePath = await FileUtils.getUniqueFilePath(
            p.join(current.targetDir, childName),
            reservedPaths: reservedPaths,
          );
          reservedPaths.add(savePath);
          entries.add(
            DownloadPlanEntry(
              file: child,
              fileName: childName,
              savePath: savePath,
              allowDuplicate: true,
            ),
          );
        }
      }
    }

    return DownloadPlan(directories: directories, entries: entries);
  }

  static String _nameOf(proto.File file) =>
      file.name.isNotEmpty ? file.name : 'unnamed';
}
