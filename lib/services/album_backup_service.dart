import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pfm/api/api.dart';
import 'package:pfm/models/models.dart';
import 'package:pfm_proto/native/enum.pb.dart' hide BackupFileStatus;
import 'package:pfm_proto/native/file.pb.dart' show PhotoDateConfig;
import 'package:pfm/services/services.dart';
import 'package:pfm/utils/platform.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:talker_flutter/talker_flutter.dart';
import 'package:uuid/uuid.dart';

/// 相册自动备份配置
class AlbumBackupConfig {
  final bool enabled; // 是否开启自动备份
  final bool wifiOnly; // 仅 WiFi 备份
  final List<String> backupAlbumIds; // 备份的相册 ID 列表
  final bool backupVideos; // 是否备份视频
  final String targetParentId; // 服务器目标文件夹 ID
  final String targetFolderName; // 目标文件夹名称（显示用）

  const AlbumBackupConfig({
    this.enabled = false,
    this.wifiOnly = true,
    this.backupAlbumIds = const [],
    this.backupVideos = false,
    this.targetParentId = '',
    this.targetFolderName = '',
  });

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'wifiOnly': wifiOnly,
    'backupAlbumIds': backupAlbumIds,
    'backupVideos': backupVideos,
    'targetParentId': targetParentId,
    'targetFolderName': targetFolderName,
  };

  factory AlbumBackupConfig.fromJson(Map<String, dynamic> json) {
    return AlbumBackupConfig(
      enabled: json['enabled'] ?? false,
      wifiOnly: json['wifiOnly'] ?? true,
      backupAlbumIds: List<String>.from(json['backupAlbumIds'] ?? []),
      backupVideos: json['backupVideos'] ?? false,
      targetParentId: json['targetParentId'] ?? '',
      targetFolderName: json['targetFolderName'] ?? '',
    );
  }

  AlbumBackupConfig copyWith({
    bool? enabled,
    bool? wifiOnly,
    List<String>? backupAlbumIds,
    bool? backupVideos,
    String? targetParentId,
    String? targetFolderName,
  }) {
    return AlbumBackupConfig(
      enabled: enabled ?? this.enabled,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      backupAlbumIds: backupAlbumIds ?? this.backupAlbumIds,
      backupVideos: backupVideos ?? this.backupVideos,
      targetParentId: targetParentId ?? this.targetParentId,
      targetFolderName: targetFolderName ?? this.targetFolderName,
    );
  }
}

/// 相册备份状态
enum AlbumBackupStatus {
  idle, // 空闲
  scanning, // 扫描相册中
  uploading, // 上传中
  completed, // 完成
  error, // 错误
  noPermission, // 无权限
  noNetwork, // 无网络
  waitingForWifi, // 等待 WiFi
}

/// 相册备份结果
class AlbumBackupResult {
  final AlbumBackupStatus status;
  final int totalPhotos; // 总照片数
  final int newPhotos; // 新照片数
  final int uploadedPhotos; // 已上传数
  final int failedPhotos; // 失败数
  final String? errorMessage;
  final DateTime? lastBackupTime;

  const AlbumBackupResult({
    this.status = AlbumBackupStatus.idle,
    this.totalPhotos = 0,
    this.newPhotos = 0,
    this.uploadedPhotos = 0,
    this.failedPhotos = 0,
    this.errorMessage,
    this.lastBackupTime,
  });
}

/// 判定「自动触发」是否具备条件：返回 null 表示可以触发，否则返回跳过原因。
///
/// 注意：[AlbumBackupConfig.backupAlbumIds] 为空**不是**「未配置」——设置页把
/// 「全选相册」归一化为空列表，`_getPhotosToBackup` 也把空列表当作「备份全部相册」。
/// 因此空列表必须允许自动触发（判据只认 enabled 与目标文件夹）。
String? autoBackupSkipReason(
  AlbumBackupConfig config, {
  required bool isBackingUp,
}) {
  if (isBackingUp) return '备份正在进行中';
  if (!config.enabled) return '自动备份未启用';
  if (config.targetParentId.isEmpty) return '未选择目标文件夹';
  return null;
}

/// 相册自动备份服务
///
/// 功能：
/// - 扫描设备相册，获取所有照片/视频
/// - 对比本地记录，找出新增文件
/// - 根据网络状态决定是否上传
/// - 记录已备份文件，支持增量同步
class AlbumBackupService {
  static AlbumBackupService? _instance;

  final Sqlite3Storage _storage;
  final Connectivity _connectivity = Connectivity();
  late final Talker _logger;

  // 备份配置
  AlbumBackupConfig _config = const AlbumBackupConfig();
  String? _configScope;

  // 照片日期解析配置（服务端 GetPhotoDateConfig 下发；缓存缺失回退内置默认）
  PhotoDateConfig _photoDateConfig = PhotoDateResolver.defaultConfig();

  // 备份状态
  final AlbumBackupStatus _status = AlbumBackupStatus.idle;
  AlbumBackupResult _result = const AlbumBackupResult();

  // 状态控制器
  final _statusController = StreamController<AlbumBackupResult>.broadcast();
  Stream<AlbumBackupResult> get statusStream => _statusController.stream;

  // 是否正在备份
  bool _isBackingUp = false;

  AlbumBackupService._(this._storage) : _logger = getLogger();

  /// 获取单例实例
  ///
  /// 必须缓存 Future 而不是实例：初始化中间有 await，启动（延迟触发）、
  /// 回到前台（resumed）、登录成功三个入口可能同时进来，只判 `_instance != null`
  /// 会各自建一个实例，各自的 `_isBackingUp` 互不可见 → 两次扫描并发跑 →
  /// 同一张照片各建一条上传任务 → 并发上传同一文件。
  static Future<AlbumBackupService>? _initFuture;

  static Future<AlbumBackupService> instance() async {
    final ready = _instance;
    if (ready != null) {
      await ready._ensureCurrentAccount();
      return ready;
    }
    return _initFuture ??= _create();
  }

  static Future<AlbumBackupService> _create() async {
    final storage = await Sqlite3Storage.instance();
    final service = AlbumBackupService._(storage);
    await service._loadConfig();
    _instance = service;
    return service;
  }

  /// 加载备份配置
  Future<void> _loadConfig() async {
    final ls = GetIt.I.get<LocalStorage>();
    _configScope = ls.backupScopeId;
    _config = ls.albumBackupConfig ?? const AlbumBackupConfig();
    // 加载缓存的服务端照片日期规则（无缓存保持内置默认）
    final cached = ls.photoDateConfigJson;
    if (cached != null && cached.isNotEmpty) {
      try {
        _photoDateConfig = PhotoDateConfig.fromJson(cached);
      } catch (e) {
        _logger.warning('解析缓存的照片日期配置失败，使用内置默认: $e');
      }
    }
  }

  /// 拉取服务端照片日期解析配置（相册备份前调用一次）
  /// 失败静默：继续用本地缓存或内置默认，不影响备份主流程
  Future<void> _refreshPhotoDateConfig() async {
    try {
      final result = await FmRepository().fetchPhotoDateConfig();
      if (result.success && result.data != null) {
        _photoDateConfig = result.data!;
        _logger.info('照片日期解析规则已更新: ${_photoDateConfig.filenameRules.length} 条');
      }
    } catch (e) {
      _logger.warning('拉取照片日期解析规则失败（非致命），使用缓存/默认: $e');
    }
  }

  /// 当前账号变化后重新加载配置与结果归零，避免沿用上一账号的目标目录。
  Future<void> _ensureCurrentAccount() async {
    final scope = GetIt.I.get<LocalStorage>().backupScopeId;
    if (scope == _configScope) return;
    await _loadConfig();
    _result = const AlbumBackupResult();
    _statusController.add(_result);
  }

  /// 保存备份配置
  Future<void> saveConfig(AlbumBackupConfig config) async {
    _config = config;
    final ls = GetIt.I.get<LocalStorage>();
    await ls.saveAlbumBackupConfig(config);
  }

  /// 获取当前配置
  AlbumBackupConfig get config => _config;

  /// 获取当前状态
  AlbumBackupStatus get status => _status;

  /// 获取当前结果
  AlbumBackupResult get result => _result;

  /// 相册备份只读不写：HarmonyOS 默认选项会同时申请 READ/WRITE_IMAGEVIDEO，
  /// 这里只申请 READ，避免多余授权弹窗与写权限受限。
  static const _permissionRequestOption = PermissionRequestOption(
    ohosPermissions: ['ohos.permission.READ_IMAGEVIDEO'],
  );

  /// 检查并请求相册权限
  ///
  /// [silent] 为 true 时只查询当前授权状态，**不弹**系统授权框（自动触发用，
  /// 避免冷启动就弹窗）；iOS「有限访问」也算有权限（能读到用户选中的资产）。
  /// 鸿蒙没有 getPermissionState，退化为 requestPermissionExtend；权限未授予时
  /// 仍可能弹窗，但只在自动备份已开启的情况下触发。
  Future<bool> requestPermission({bool silent = false}) async {
    // OHOS 的 photo_manager 没有实现 getPermissionState；只有在非鸿蒙上
    // 才能静默查询。鸿蒙改走 requestPermissionExtend：已授权时不会弹窗，
    // 权限被拒绝/收回时可能会重新询问（自动备份开启后才会走到这里）。
    final permission = silent && !isOhos()
        ? await PhotoManager.getPermissionState(
            requestOption: _permissionRequestOption,
          )
        : await PhotoManager.requestPermissionExtend(
            requestOption: _permissionRequestOption,
          );
    if (permission.hasAccess) {
      return true;
    }

    _updateStatus(
      status: AlbumBackupStatus.noPermission,
      errorMessage: '需要相册访问权限才能备份照片',
    );
    return false;
  }

  /// 获取所有相册列表
  Future<List<AssetPathEntity>> getAlbums() async {
    final hasPermission = await requestPermission();
    if (!hasPermission) return [];

    return await PhotoManager.getAssetPathList(
      type: RequestType.image,
      hasAll: true,
      // 与 _getPhotosToBackup 一致：显式排序，避免 Android 上
      // getAssetListRange 生成 "ORDER BY LIMIT" 坏 SQL
      filterOption: FilterOptionGroup(
        orders: const [OrderOption(type: OrderOptionType.createDate)],
      ),
    );
  }

  /// 检查网络状态
  Future<bool> _checkNetwork(AlbumBackupConfig config) async {
    // connectivity_plus 目前没有 HarmonyOS 平台实现；跳过 WiFi/无网判定，
    // 由系统网络管理兜底（备份任务自身会处理请求失败）。
    if (isOhos()) return true;
    final connectivityResult = await _connectivity.checkConnectivity();

    if (connectivityResult.contains(ConnectivityResult.none)) {
      _updateStatus(status: AlbumBackupStatus.noNetwork, errorMessage: '无网络连接');
      return false;
    }

    if (config.wifiOnly &&
        !connectivityResult.contains(ConnectivityResult.wifi)) {
      _updateStatus(
        status: AlbumBackupStatus.waitingForWifi,
        errorMessage: '等待 WiFi 连接',
      );
      return false;
    }

    return true;
  }

  /// 自动触发备份（app 启动、登录成功、回到前台时调用）
  /// 检查配置条件后自动执行，不重复触发；**不弹**系统权限框
  Future<void> autoTrigger() async {
    await _ensureCurrentAccount();
    final skipReason = autoBackupSkipReason(_config, isBackingUp: _isBackingUp);
    if (skipReason != null) {
      _logger.info('Album auto-trigger skipped: $skipReason');
      // 已开启自动备份却因配置缺失跑不起来：把原因显示到设置页状态卡，
      // 而不是静默什么都不做（否则表现为「开了自动备份但从不自动备份」）
      if (_config.enabled && !_isBackingUp) {
        _updateStatus(
          status: AlbumBackupStatus.error,
          errorMessage: skipReason,
        );
      }
      return;
    }

    // 已经在 startBackup 里请求过一次权限，这里只做静默确认：
    // 未授权则明确置状态，不打扰用户（设置页加载相册时已请求过权限）
    final allowed = await requestPermission(silent: true);
    if (!allowed) {
      _logger.info('Album auto-trigger skipped: 相册权限未授予');
      return;
    }

    _logger.info('Album backup auto-triggered');
    await startBackup();
  }

  /// 执行备份
  /// [force] 为 true 时跳过已备份检查，强制重新备份所有照片
  Future<AlbumBackupResult> startBackup({bool force = false}) async {
    if (_isBackingUp) {
      _logger.info('Backup already in progress');
      return _result;
    }

    _isBackingUp = true;
    String? runScope;

    try {
      await _ensureCurrentAccount();
      // 备份期间锁定开始时的账号配置；中途切换账号也不能把 A 的照片传到 B 的目录。
      final config = _config;
      runScope = _configScope;
      final albumConfigId = GetIt.I<LocalStorage>().backupConfigId(
        Sqlite3Storage.albumBackupConfigId,
      );
      // 检查配置
      if (!config.enabled) {
        _updateStatus(status: AlbumBackupStatus.idle, errorMessage: '自动备份未启用');
        return _result;
      }

      // 目标目录只存 ID：目录被删除/移入回收站/换了账号时，等到上传阶段
      // 才报错会让人白等一次扫描。开始前先确认它仍存在且可写。
      final targetProblem = await validateBackupTargetFolder(
        config.targetParentId,
      );
      if (targetProblem != null) {
        _updateStatus(
          status: AlbumBackupStatus.error,
          errorMessage: targetProblem,
        );
        return _result;
      }

      // 检查权限
      final hasPermission = await requestPermission();
      if (!hasPermission) return _result;

      // 检查网络
      final hasNetwork = await _checkNetwork(config);
      if (!hasNetwork) return _result;

      // 拉取服务端照片日期解析规则（失败静默用缓存/默认）
      await _refreshPhotoDateConfig();

      // 开始扫描
      _updateStatus(status: AlbumBackupStatus.scanning);

      // 获取要备份的照片
      final photos = await _getPhotosToBackup(force: force, config: config);
      _logger.info('Found ${photos.length} photos to backup');

      if (photos.isEmpty) {
        _updateStatus(
          status: AlbumBackupStatus.completed,
          totalPhotos: 0,
          newPhotos: 0,
        );
        return _result;
      }

      // 开始上传
      _updateStatus(
        status: AlbumBackupStatus.uploading,
        totalPhotos: photos.length,
        newPhotos: photos.length,
      );

      // 边写边传：每攒够一批就写库并调度上传，不等全部扫描完
      final bgService = GetIt.I.get<BackgroundService>();
      const batchSize = 50;
      var batch = <UploadTaskRecord>[];

      // 获取有空位的子目录 ID
      String targetFolderId = config.targetParentId;
      try {
        final repo = FmRepository();
        final result = await repo.getOrCreateSubfolder(
          parentId: config.targetParentId,
        );
        if (result.success && result.data != null) {
          targetFolderId = result.data!;
          _logger.info('Using subfolder: $targetFolderId');
        } else {
          _logger.warning(
            'Failed to get subfolder, using root: ${result.message}',
          );
        }
      } catch (e) {
        _logger.warning('Failed to get subfolder, using root: $e');
      }
      var backupRecords = <Map<String, dynamic>>[];
      int failed = 0;
      int created = 0;
      bool uploadStarted = false;

      // "年/月"目录 ID 缓存（一次备份内不重复请求后端）
      final monthFolderCache = <String, String>{};

      for (int i = 0; i < photos.length; i++) {
        final photo = photos[i];
        try {
          // 鸿蒙 photo_manager 的 originFile 返回媒体 URI（file://media/...），
          // Dart 无法直接读；而且标题/相对路径也都是该 URI。改走 originBytes
          // 把图片字节落到应用缓存，得到可读路径。首版鸿蒙只备份图片。
          String? ohosFileName;
          String filePath;
          int fileSize;

          if (isOhos()) {
            ohosFileName = _ohosAssetFileName(photo);
            final tempFile = await _writeOhosPhotoToCache(photo, ohosFileName);
            if (tempFile == null) {
              _logger.warning('Cannot get bytes for photo: ${photo.id}');
              failed++;
              continue;
            }
            filePath = tempFile.path;
            fileSize = await tempFile.length();
          } else if (photo.relativePath != null && photo.title != null) {
            // 优先用 relativePath + title 构造路径（避免慢速 originFile 调用）
            filePath = '${photo.relativePath}${photo.title}';
            // 尝试用 File 获取大小，失败则用 originFile
            try {
              fileSize = await File(filePath).length();
            } catch (_) {
              final file = await photo.originFile;
              if (file == null) {
                _logger.warning('Cannot get file for photo: ${photo.id}');
                failed++;
                continue;
              }
              filePath = file.path;
              fileSize = await file.length();
            }
          } else {
            final file = await photo.originFile;
            if (file == null) {
              _logger.warning('Cannot get file for photo: ${photo.id}');
              failed++;
              continue;
            }
            filePath = file.path;
            fileSize = await file.length();
          }

          final fileName = ohosFileName ?? photo.title ?? p.basename(filePath);
          final now = DateTime.now();

          // 解析拍摄时间，按"年/月"目录归档：
          // EXIF DateTimeOriginal → 文件名规则 → 媒体库时间 →
          // 文件系统 mtime / ctime（全部失配才回退编号子目录）
          // 规则表来自服务端 GetPhotoDateConfig（缓存/内置默认兜底），
          // 与后端 config.photo_date 保持一致
          var taskParentId = targetFolderId;
          final taken = await PhotoDateResolver.resolveFromFile(
            filePath,
            mediaDate: photo.createDateTime,
            config: _photoDateConfig,
          );
          if (taken != null) {
            final ym =
                '${taken.year.toString().padLeft(4, '0')}/'
                '${taken.month.toString().padLeft(2, '0')}';
            final folderId = await _ensureMonthFolder(
              config.targetParentId,
              ym,
              monthFolderCache,
            );
            if (folderId != null) {
              taskParentId = folderId;
            }
          }

          batch.add(
            UploadTaskRecord(
              id: const Uuid().v4(),
              filename: fileName,
              filepath: filePath,
              fileSize: fileSize,
              parentId: taskParentId,
              status: UploadStatus.PENDING,
              tags: '$albumConfigId|${photo.id}', // configId|资产 ID
              createdAt: now,
            ),
          );

          // 同步写 backup_file_records（用 asset ID 作为 relative_path）
          backupRecords.add({
            'id': const Uuid().v4(),
            'config_id': albumConfigId,
            'relative_path': photo.id,
            'file_size': fileSize,
            'modified_at': photo.createDateTime.millisecondsSinceEpoch,
            'status': BackupFileStatus.pending.index,
            'created_at': now.toIso8601String(),
          });

          // 每 batchSize 个写一次库并调度上传
          if (batch.length >= batchSize) {
            await bgService.addUploadTasksBatch(batch);
            for (final record in backupRecords) {
              await _storage.addBackupFileRecord(record);
            }
            created += batch.length;
            _logger.info('Batch wrote ${batch.length} tasks (total: $created)');
            if (!uploadStarted) {
              await bgService.scheduleFirstPendingUpload();
              uploadStarted = true;
              _logger.info('Upload started after first batch');
            }
            _updateStatus(uploadedPhotos: created);
            batch = [];
            backupRecords = [];
            await Future.delayed(Duration.zero); // 让出主线程
          }
        } catch (e) {
          _logger.error('Failed to create task for photo: ${photo.id}', e);
          failed++;
        }
      }

      // 写入剩余的
      if (batch.isNotEmpty) {
        await bgService.addUploadTasksBatch(batch);
        for (final record in backupRecords) {
          await _storage.addBackupFileRecord(record);
        }
        created += batch.length;
        _logger.info(
          'Final batch wrote ${batch.length} tasks (total: $created)',
        );
      }

      // 确保上传已启动
      if (!uploadStarted && created > 0) {
        await bgService.scheduleFirstPendingUpload();
      }

      _updateStatus(uploadedPhotos: created);

      // 完成
      _updateStatus(
        status: AlbumBackupStatus.completed,
        uploadedPhotos: created,
        failedPhotos: failed,
        lastBackupTime: DateTime.now(),
      );

      return _result;
    } catch (e) {
      _logger.error('Backup failed', e);
      _updateStatus(
        status: AlbumBackupStatus.error,
        errorMessage: e.toString(),
      );
      return _result;
    } finally {
      _isBackingUp = false;
      // 备份期间若已切换账号，放弃这次旧账号的收尾并重新评估当前账号的自动备份。
      if (runScope != GetIt.I<LocalStorage>().backupScopeId) {
        await _ensureCurrentAccount();
        unawaited(autoTrigger());
      }
    }
  }

  /// 获取"年/月"目录 ID（如 2026/07）
  /// 优先走内存缓存，未命中时调后端 ensure-dir-path 自动创建（并发安全）；
  /// 失败返回 null，调用方回退到编号子目录，不影响上传
  Future<String?> _ensureMonthFolder(
    String parentId,
    String ym,
    Map<String, String> cache,
  ) async {
    final cached = cache[ym];
    if (cached != null) return cached;

    try {
      final result = await FmRepository().ensureDirPath(
        parentId: parentId,
        path: ym,
      );
      if (result.success && result.data != null) {
        cache[ym] = result.data!;
        _logger.info('年月目录就绪: $ym -> ${result.data}');
        return result.data!;
      }
      _logger.warning('创建年月目录失败: $ym, ${result.message}');
    } catch (e) {
      _logger.warning('创建年月目录异常: $ym, $e');
    }
    return null;
  }

  /// 鸿蒙缓存目录名（上传成功后清理用，见 BackgroundService）。
  static const ohosCacheDirName = 'pfm_album_backup';

  /// 从鸿蒙媒体 URI 解析上传文件名。
  String _ohosAssetFileName(AssetEntity photo) {
    final raw = photo.title ?? photo.relativePath;
    if (raw != null && raw.isNotEmpty) {
      try {
        final segments = Uri.parse(raw).pathSegments;
        for (var i = segments.length - 1; i >= 0; i--) {
          if (segments[i].isNotEmpty) return segments[i];
        }
      } catch (_) {}
      final base = p.basename(raw);
      if (base.isNotEmpty && base != raw) return base;
    }
    final safeId = photo.id.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (safeId.isNotEmpty) return safeId;
    return '${photo.createDateTime.millisecondsSinceEpoch}.jpg';
  }

  /// 鸿蒙 originFile 只有媒体 URI，用 originBytes 落到缓存换取可读路径。
  ///
  /// 图片可能较大，事件循环里逐张处理；临时文件上传完成后由
  /// BackgroundService 删除。
  Future<File?> _writeOhosPhotoToCache(
    AssetEntity photo,
    String fileName,
  ) async {
    try {
      final bytes = await photo.getOriginBytes();
      if (bytes == null) return null;
      final root = await getTemporaryDirectory();
      final dir = Directory('${root.path}/$ohosCacheDirName');
      await dir.create(recursive: true);
      final safeName = p.basename(fileName);
      final file = File(
        '${dir.path}/${const Uuid().v4()}_${safeName.isEmpty ? 'photo.jpg' : safeName}',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (e) {
      _logger.warning('Failed to cache OHOS photo: $e');
      return null;
    }
  }

  /// 获取需要备份的照片列表
  /// [force] 为 true 时跳过已备份检查，返回所有照片
  Future<List<AssetEntity>> _getPhotosToBackup({
    bool force = false,
    required AlbumBackupConfig config,
  }) async {
    // 显式指定排序：photo_manager 3.x 在 Android 上若不传 orders，
    // getAssetListRange 生成的 sortOrder 为 "LIMIT x OFFSET y"，
    // MediaProvider 拼接后产生 "ORDER BY LIMIT" 坏 SQL（SQLITE_ERROR）。
    final filterOption = FilterOptionGroup(
      orders: const [OrderOption(type: OrderOptionType.createDate)],
    );

    // 确定要查询的相册
    List<AssetPathEntity> albums;
    if (config.backupAlbumIds.isEmpty) {
      // 备份所有相册：用 onlyAll（等价于「全部照片」）而不是 hasAll。
      // hasAll 返回的是 [All, …各相册]，逐个相册取一次会把同一张照片重复收集
      // （All 一次 + 它所属相册一次），同一文件被建两条任务后并发上传，
      // 服务端会撞同名唯一索引/互删临时文件。
      albums = await PhotoManager.getAssetPathList(
        type: (config.backupVideos && !isOhos())
            ? RequestType.common
            : RequestType.image,
        onlyAll: true,
        filterOption: filterOption,
      );
    } else {
      // 备份指定相册
      albums = [];
      for (final albumId in config.backupAlbumIds) {
        final allAlbums = await PhotoManager.getAssetPathList(
          type: RequestType.image,
          hasAll: true,
          filterOption: filterOption,
        );
        final album = allAlbums.where((a) => a.id == albumId).firstOrNull;
        if (album != null) {
          albums.add(album);
        }
      }
    }

    if (albums.isEmpty) return [];

    // 获取所有照片
    // 同一张照片可能同时属于多个选中相册，按 asset id 去重，
    // 避免为同一文件建多条上传任务（并发上传同一目标文件）。
    final allPhotos = <AssetEntity>[];
    final seenAssetIds = <String>{};
    for (final album in albums) {
      final photos = await _getAlbumAssets(album);
      for (final photo in photos) {
        if (seenAssetIds.add(photo.id)) {
          allPhotos.add(photo);
        }
      }
    }

    // 从 backup_file_records 表获取已备份的 asset ID（不受 upload_tasks 清理影响）
    // force 模式下跳过检查，强制重新备份所有照片
    if (force) {
      _logger.info(
        'Force mode: skipping backup check, will re-backup all ${allPhotos.length} photos',
      );
      return allPhotos;
    }

    final backedUpAssetIds = await _storage.getCompletedAlbumBackupAssetIds();
    // 仍在队列里（上次会话没传完）的照片不再重复建任务：BackgroundService
    // 启动时会把 PENDING 任务接着传完，重复建任务只会让同一张照片上传多次
    final queuedAssetIds = await _storage.getQueuedAlbumBackupAssetIds();
    if (queuedAssetIds.isNotEmpty) {
      _logger.info('跳过 ${queuedAssetIds.length} 个仍在队列中的相册备份任务');
    }

    final photosToBackup = allPhotos
        .where(
          (photo) =>
              !backedUpAssetIds.contains(photo.id) &&
              !queuedAssetIds.contains(photo.id),
        )
        .toList();

    return photosToBackup;
  }

  /// 取一个相册里可读取的照片。
  ///
  /// 鸿蒙媒体库的相册计数可能包含当前应用无权读取的资源（例如未授予
  /// READ_CLOUD_IMAGEVIDEO 时的纯云端照片），photo_manager 的 OHOS 实现又用
  /// 这个计数逐条 getObjectByPosition，越界后整批失败（14000011）。
  /// 能读到的资源仍是从 0 开始的一段前缀，所以失败后用二分查找确定可读范围，
  /// 避免按单张逐个请求。正常设备走上面的整批查询，不进入这条路径。
  Future<List<AssetEntity>> _getAlbumAssets(AssetPathEntity album) async {
    final count = await album.assetCountAsync;
    if (count <= 0) return const [];

    try {
      return await album.getAssetListRange(start: 0, end: count);
    } on PlatformException catch (e) {
      if (!isOhos() || e.code != '14000011') rethrow;
      _logger.warning(
        'Album reports $count asset(s), but the OHOS media library '
        'cannot read the whole range: $e',
      );
    }

    var low = 0;
    var high = count;
    while (high - low > 1) {
      final mid = (low + high) ~/ 2;
      try {
        await album.getAssetListRange(start: 0, end: mid);
        low = mid;
      } on PlatformException catch (e) {
        if (e.code != '14000011') rethrow;
        high = mid;
      }
    }

    if (low == 0) {
      _logger.warning(
        'Album reports $count asset(s), but none are readable; skipping',
      );
      return const [];
    }
    _logger.info('OHOS album readable range: 0-$low of reported $count');
    return await album.getAssetListRange(start: 0, end: low);
  }

  /// 更新状态
  void _updateStatus({
    AlbumBackupStatus? status,
    int? totalPhotos,
    int? newPhotos,
    int? uploadedPhotos,
    int? failedPhotos,
    String? errorMessage,
    DateTime? lastBackupTime,
  }) {
    _result = AlbumBackupResult(
      status: status ?? _result.status,
      totalPhotos: totalPhotos ?? _result.totalPhotos,
      newPhotos: newPhotos ?? _result.newPhotos,
      uploadedPhotos: uploadedPhotos ?? _result.uploadedPhotos,
      failedPhotos: failedPhotos ?? _result.failedPhotos,
      errorMessage: errorMessage ?? _result.errorMessage,
      lastBackupTime: lastBackupTime ?? _result.lastBackupTime,
    );
    _statusController.add(_result);
  }

  /// 清理资源
  void dispose() {
    _statusController.close();
  }
}

/// 相册自动备份的统一触发入口：App 启动（登录后）、登录成功、回到前台。
///
/// 只在 Android / iOS 生效（桌面端没有相册备份页）；已经授权检测做到静默，
/// 任何异常只写日志，绝不打断调用方流程。
Future<void> triggerAlbumAutoBackup({Duration delay = Duration.zero}) async {
  if (!isMobile()) return;
  if (delay > Duration.zero) {
    await Future.delayed(delay);
  }
  try {
    final albumBackup = await AlbumBackupService.instance();
    await albumBackup.autoTrigger();
  } catch (e) {
    getLogger().warning('Album auto-trigger failed: $e');
  }
}
