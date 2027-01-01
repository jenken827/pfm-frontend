import 'package:flutter/material.dart';
import 'package:pfm/design/design_tokens.dart';
import 'package:pfm_proto/native/enum.pbenum.dart';

/// 单个文件类型的统一视觉样式：图标 + 前景色 + 图标底色。
///
/// 文件列表、分类页、分享页、首页分类入口都必须走这里，避免各页面各自
/// 维护一套图标与颜色（同一个类型在不同页面颜色不一致）。
@immutable
class PfmFileTypeStyle {
  const PfmFileTypeStyle({
    required this.icon,
    required this.foreground,
    required this.background,
  });

  final IconData icon;
  final Color foreground;
  final Color background;
}

class PfmFileTypeStyles {
  PfmFileTypeStyles._();

  static PfmFileTypeStyle of(BuildContext context, FileType type) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette = PfmColors.of(context);
    final foreground = switch (type) {
      FileType.FOLDER => colorScheme.primary,
      FileType.IMAGE => palette.image,
      FileType.VIDEO => palette.video,
      FileType.AUDIO => palette.audio,
      FileType.DOCUMENT => palette.document,
      FileType.ARCHIVE => palette.archive,
      FileType.FONT => palette.font,
      FileType.APPLICATION => palette.application,
      _ => colorScheme.onSurfaceVariant,
    };
    return PfmFileTypeStyle(
      icon: iconFor(type),
      foreground: foreground,
      // 图标不再铺彩色底块：列表 / 分类里的底色块像补丁，且大色块会压过
      // 文件内容本身。需要容器时由页面使用主题里的轻量中性 surface。
      background: Colors.transparent,
    );
  }

  /// 枚举编号版本（后端返回 int 的页面用）。
  static PfmFileTypeStyle ofValue(BuildContext context, int value) {
    return of(context, FileType.valueOf(value) ?? FileType.FILE_TYPE_UNKNOWN);
  }

  static IconData iconFor(FileType type) {
    return switch (type) {
      FileType.FOLDER => Icons.folder,
      FileType.IMAGE => Icons.image,
      FileType.VIDEO => Icons.video_file,
      FileType.AUDIO => Icons.audio_file,
      FileType.DOCUMENT => Icons.description,
      FileType.ARCHIVE => Icons.archive,
      FileType.FONT => Icons.font_download,
      FileType.APPLICATION => Icons.apps,
      _ => Icons.insert_drive_file,
    };
  }
}
