import 'package:pfm/api/api.dart';
import 'package:pfm/services/logger.dart';
import 'package:pfm_proto/native/enum.pb.dart';
import 'package:pfm_proto/native/file.pb.dart';

/// 备份目标目录校验结果。为空表示校验通过。
///
/// 备份配置只保存目标目录 ID；目录之后被删除、移入回收站或换了账号时，
/// 仅凭 ID 无法判断，失败会被推迟到后台上传阶段。开始备份前先调用
/// [validateBackupTargetFolder] 提前拦截。
String? backupTargetProblem({
  required String folderId,
  required bool success,
  required GetFileInfoRespData? info,
}) {
  if (folderId.trim().isEmpty) return '请先选择备份目标文件夹';
  if (!success || info == null) return '备份目标文件夹不存在或无权访问，请重新选择';
  if (!info.hasType() || info.type != FileType.FOLDER) {
    return '备份目标路径不是文件夹，请重新选择';
  }
  return null;
}

/// 校验备份目标目录仍存在、仍是文件夹且属于当前账号。
///
/// 返回 `null` 表示通过，否则返回可直接展示给用户的错误文案。
Future<String?> validateBackupTargetFolder(
  String folderId, {
  FmRepository? repository,
}) async {
  final trimmed = folderId.trim();
  if (trimmed.isEmpty) {
    return backupTargetProblem(folderId: trimmed, success: false, info: null);
  }

  try {
    final result = await (repository ?? FmRepository()).getFileInfo(trimmed);
    final problem = backupTargetProblem(
      folderId: trimmed,
      success: result.success,
      info: result.data,
    );
    if (problem != null) {
      getLogger().warning(
        'Backup target check failed: folderId=$trimmed, message=${result.message}',
      );
    }
    return problem;
  } catch (e) {
    getLogger().warning(
      'Backup target check failed: folderId=$trimmed, error=$e',
    );
    return '无法检查备份目标文件夹，请稍后重试';
  }
}

/// 备份在启动前发现目标目录无效时抛出。
class BackupTargetException implements Exception {
  final String message;

  const BackupTargetException(this.message);

  @override
  String toString() => message;
}
