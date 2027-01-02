import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/adapters.dart';
import 'package:pfm_proto/native/file.pb.dart' show PhotoDateConfig;
import 'package:pfm/services/album_backup_service.dart';
import 'package:pfm/services/app_theme.dart';
import 'package:pfm/services/logger.dart';
import 'package:pfm/services/secure_storage.dart';

import '../models/models.dart';

class LocalStorage {
  LocalStorage._();

  static Future<LocalStorage> instance() async {
    final inst = LocalStorage._();
    await inst._init();
    return inst;
  }

  // 存储加密数据
  static const String _boxname = 'box.db';
  // 存储设置数据
  static const String _settingsBoxname = 'settings.db';

  // 存储本地加密密钥的键
  static const String _localEncryptionKeyKey = "localencryptkey";
  // 主题语言配置键
  static const String _themeLanguageKey = 'themelanguage';
  // 用户登录信息键
  static const String _userKey = 'user';
  // 登录令牌键
  static const String _tokenKey = 'token';
  // 服务器 URL 键
  static const String _fileServerKey = 'serverurl';
  // 已同意的隐私政策版本键
  static const String _privacyPolicyVersionKey = 'privacy_policy_version';
  // 当前隐私政策版本；政策变更时递增以重新征求同意
  static const int privacyPolicyVersion = 1;
  // 传输服务 URL 键
  static const String _transferUrlKey = 'transfer_url';
  // 照片日期解析配置缓存键（相册备份年/月归档规则，服务端下发的 JSON）
  static const String _photoDateConfigKey = 'photo_date_config';

  late final Box _box;
  late final Box _settingsBox;

  String _currentThemeName = '';

  String get currentThemeName => _currentThemeName;

  Box get settingsBox => _settingsBox;

  // 检查文件服务器是否已配置（登录入口可用）
  bool get fileServerConfigured => fileServer != null && fileServer!.isNotEmpty;

  // 兼容旧调用：文件服务器已配置即可视为"已配置"
  bool get isConfigured => fileServerConfigured;

  /// 用户是否已同意当前版本的隐私政策。
  bool get hasAcceptedPrivacyPolicy {
    final value = _settingsBox.get(_privacyPolicyVersionKey);
    return value is int && value >= privacyPolicyVersion;
  }

  /// 记录用户已同意当前版本的隐私政策。
  Future<void> acceptPrivacyPolicy() async {
    await _settingsBox.put(_privacyPolicyVersionKey, privacyPolicyVersion);
  }

  /// 检查用户是否已登录
  bool get isLoggedIn => user != null && token != null;

  Future<void> _init() async {
    const secureStorage = AppSecureStorage();

    final encryptionKeyUint8List = await _loadEncryptionKey(secureStorage);

    _box = await _openBoxResilient(
      _boxname,
      encryptionCipher: HiveAesCipher(encryptionKeyUint8List),
    );
    _settingsBox = await _openBoxResilient(_settingsBoxname);
  }

  /// 取本地 AES 密钥；安全存储里没有或内容损坏时生成新密钥并写回。
  ///
  /// 密钥文件的位置由安全存储插件决定（Windows 上是
  /// `%APPDATA%\<公司>\<产品>\`，产品名取自 exe 的版本信息），所以应用改名 /
  /// 换用户后可能读不到旧密钥；此时只能生成新的，旧 box 由
  /// [_openBoxResilient] 重置。
  Future<List<int>> _loadEncryptionKey(AppSecureStorage secureStorage) async {
    final stored = await secureStorage.read(key: _localEncryptionKeyKey);
    if (stored != null) {
      try {
        final key = base64Url.decode(stored);
        // HiveAesCipher 只接受 32 字节密钥
        if (key.length == 32) return key;
      } catch (_) {
        // 内容不是合法 base64Url：按「没有密钥」处理
      }
    }

    final key = Hive.generateSecureKey();
    await secureStorage.write(
      key: _localEncryptionKeyKey,
      value: base64UrlEncode(key),
    );
    return key;
  }

  /// 打开 Hive box，并把「本地数据读不出来」的两种已知故障降级成「重置该 box」：
  ///
  /// 1. `unknown typeId`：旧版本（GenerateAdapters 迁移前/适配器集合变更期间）
  ///    写入的帧 typeId 已不在当前适配器表；
  /// 2. `Could not read the box`：box 用 AES 加密，但安全存储里的密钥变了
  ///    （Windows 上密钥目录跟随 exe 的 ProductName，应用改名 / 换用户 / 重装
  ///    都会生成新密钥），旧数据永远解不开。
  ///
  /// 两者都只涉及本地登录态 / 服务器地址这类可重建数据，重置后重新登录即可。
  /// 绝不能让它冒泡到启动流程——那会让应用停在白窗口。
  Future<Box> _openBoxResilient(
    String name, {
    HiveAesCipher? encryptionCipher,
  }) async {
    try {
      return await Hive.openBox(name, encryptionCipher: encryptionCipher);
    } on HiveError catch (e) {
      final message = e.message;
      final unknownTypeId = message.contains('unknown typeId');
      final unreadable = message.contains('Could not read the box');
      if (!unknownTypeId && !unreadable) rethrow;

      getLogger().error(
        'Hive box $name 无法读取（$message），重置该 box'
        '（本地登录态/服务器配置将清除，需重新登录）',
      );
      await Hive.deleteBoxFromDisk(name);
      return Hive.openBox(name, encryptionCipher: encryptionCipher);
    }
  }

  ThemeLanguage get themeLanguage {
    final tl = _settingsBox.get(_themeLanguageKey);
    if (tl != null) {
      if (_currentThemeName.isNotEmpty) {
        return tl;
      }
      if (tl.themeName == 'random') {
        _currentThemeName = AppTheme
            .colorSchemes[Random().nextInt(AppTheme.colorSchemes.length)]
            .name;
      } else {
        _currentThemeName = tl.themeName;
      }

      return tl;
    }
    //没有记录配置，初始化
    if (_currentThemeName.isEmpty) {
      _currentThemeName = AppTheme.defaultScheme.name;
    }
    return ThemeLanguage(
      themeMode: ThemeMode.light,
      themeName: _currentThemeName,
      locale: 'zh',
    );
  }

  Future<void> saveThemeLanguage(ThemeLanguage tl) async {
    if (tl.themeName != 'random') {
      _currentThemeName = tl.themeName;
    }
    await _settingsBox.put(_themeLanguageKey, tl);
  }

  /// 获取已登录的用户
  User? get user => _box.get(_userKey);

  /// 保存用户
  Future<void> saveUser(User user) async {
    await _box.put(_userKey, user);
  }

  /// 当前账号的备份作用域：服务器 + 用户。
  ///
  /// 备份配置与本地记录都按这个作用域落盘，切换账号后互不可见。
  /// 拼接服务器是因为不同服务器上的用户 ID 可能相同。
  String? get backupScopeId {
    final current = user;
    if (current == null) return null;
    return backupScopeIdFor(userId: current.id, serverUrl: fileServer);
  }

  /// 本地传输队列等通用缓存的账号作用域（与备份共用同一套「服务器 + 用户」）。
  String? get accountScopeId => backupScopeId;

  /// 纯函数版本，便于单测钉住「不同账号/服务器必须得到不同作用域」。
  static String backupScopeIdFor({required String userId, String? serverUrl}) {
    final raw = '${serverUrl ?? ''}|$userId';
    return base64Url.encode(utf8.encode(raw)).replaceAll('=', '');
  }

  /// 给备份配置键/配置 ID 加上账号作用域前缀。
  String _backupScopedValue(String value) {
    return backupScopedValueFor(backupScopeId, value);
  }

  /// 纯函数版本：未登录时写入独立的 signed_out 命名空间，绝不落到全局键。
  static String backupScopedValueFor(String? scopeId, String value) {
    return 'backup:${scopeId ?? 'signed_out'}:$value';
  }

  /// 备份配置在设置 box 中的实际键（按当前账号隔离）。
  String backupStorageKey(String key) => _backupScopedValue(key);

  /// 备份记录在 SQLite 中使用的 config_id（按当前账号隔离）。
  ///
  /// 相册备份、通话录音备份使用固定配置 ID，必须带上账号作用域，
  /// 否则第二账号会命中第一账号的「已备份」记录而跳过。
  String backupConfigId(String baseId) => _backupScopedValue(baseId);

  /// 读取按账号隔离的备份配置项。
  Object? getBackupSetting(String key) {
    return _settingsBox.get(backupStorageKey(key));
  }

  /// 写入按账号隔离的备份配置项。
  Future<void> saveBackupSetting(String key, Object value) async {
    await _settingsBox.put(backupStorageKey(key), value);
  }

  /// 获取登录令牌
  AuthToken? get token => _box.get(_tokenKey);

  /// 保存登录令牌
  Future<void> saveToken(AuthToken token) async {
    await _box.put(_tokenKey, token);
  }

  /// 获取服务器 URL
  String? get fileServer {
    final url = _box.get(_fileServerKey);
    return url;
  }

  /// 保存服务器 URL
  Future<void> saveFileServer(String url) async {
    await _box.put(_fileServerKey, url);
  }

  /// 获取传输服务 URL（高带宽上传下载地址）
  String? get transferUrl {
    final url = _box.get(_transferUrlKey);
    return (url != null && url.isNotEmpty) ? url : null;
  }

  /// 保存传输服务 URL
  Future<void> saveTransferUrl(String url) async {
    await _box.put(_transferUrlKey, url);
  }

  /// 获取下载/预览用的 base URL（优先传输服务地址）
  String get downloadBaseUrl => transferUrl ?? fileServer ?? '';

  /// 获取缓存的照片日期解析配置（服务端下发；无缓存返回 null 由调用方回退内置默认）
  String? get photoDateConfigJson => _box.get(_photoDateConfigKey) as String?;

  /// 保存照片日期解析配置（序列化为 JSON 字符串缓存）
  Future<void> savePhotoDateConfigJson(PhotoDateConfig config) async {
    await _box.put(_photoDateConfigKey, config.writeToJson());
  }

  /// 获取相册备份配置
  AlbumBackupConfig? get albumBackupConfig {
    final configJson = _settingsBox.get(backupStorageKey('albumBackupConfig'));
    if (configJson != null) {
      return AlbumBackupConfig.fromJson(Map<String, dynamic>.from(configJson));
    }
    return null;
  }

  /// 保存相册备份配置
  Future<void> saveAlbumBackupConfig(AlbumBackupConfig config) async {
    await _settingsBox.put(
      backupStorageKey('albumBackupConfig'),
      config.toJson(),
    );
  }

  /// 清除登录信息（退出登录）
  Future<void> clearLoginInfo() async {
    await _box.delete(_userKey);
    await _box.delete(_tokenKey);
  }

  /// 获取通讯录备份配置
  ContactBackupConfig? get contactBackupConfig {
    final configJson = _settingsBox.get(
      backupStorageKey('contactBackupConfig'),
    );
    if (configJson != null) {
      return ContactBackupConfig.fromJson(
        Map<String, dynamic>.from(configJson),
      );
    }
    return null;
  }

  /// 保存通讯录备份配置
  Future<void> saveContactBackupConfig(ContactBackupConfig config) async {
    await _settingsBox.put(
      backupStorageKey('contactBackupConfig'),
      config.toJson(),
    );
  }

  /// 上传分片大小（字节），默认 2MB
  int get uploadChunkSize {
    return _settingsBox.get('uploadChunkSize', defaultValue: 2 * 1024 * 1024);
  }

  /// 保存上传分片大小
  Future<void> saveUploadChunkSize(int size) async {
    await _settingsBox.put('uploadChunkSize', size);
  }

  /// 小文件上传阈值（字节），默认 5MB
  int get smallFileThreshold {
    return _settingsBox.get(
      'smallFileThreshold',
      defaultValue: 5 * 1024 * 1024,
    );
  }

  /// 保存小文件上传阈值
  Future<void> saveSmallFileThreshold(int size) async {
    await _settingsBox.put('smallFileThreshold', size);
  }

  /// 上传并发数，默认 3
  int get uploadConcurrency {
    return _settingsBox.get('uploadConcurrency', defaultValue: 3);
  }

  /// 保存上传并发数
  Future<void> saveUploadConcurrency(int count) async {
    await _settingsBox.put('uploadConcurrency', count);
  }

  /// 下载并发数，默认 3
  int get downloadConcurrency {
    return _settingsBox.get('downloadConcurrency', defaultValue: 3);
  }

  /// 保存下载并发数
  Future<void> saveDownloadConcurrency(int count) async {
    await _settingsBox.put('downloadConcurrency', count);
  }

  /// 日志等级（talker LogLevel.name 的字符串，如 'debug'/'info'），
  /// 未配置时返回 null，由 logger 按构建模式取默认值
  String? get logLevel {
    return _settingsBox.get('logLevel') as String?;
  }

  /// 保存日志等级
  Future<void> saveLogLevel(String level) async {
    await _settingsBox.put('logLevel', level);
  }
}
