import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';

/// 官网返回的更新信息
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.fileUrl,
    required this.fileSize,
    this.storeUrl = '',
  });

  final String version;
  final String fileUrl;
  final int fileSize;

  /// 苹果端跳转 App Store 的地址，安卓端为空
  final String storeUrl;
}

/// 自动更新：启动时拉取官网最新版本号，高于当前打包版本时设置页红点亮起，
/// 点击「自动更新」下载 APK 并拉起系统安装。
class UpdateService extends ChangeNotifier {
  UpdateService._();

  static final UpdateService instance = UpdateService._();

  AppUpdateInfo? _latest;
  AppUpdateInfo? get latest => _latest;

  bool get hasUpdate => _latest != null;

  bool _checking = false;
  bool get checking => _checking;

  bool _downloading = false;
  bool get downloading => _downloading;

  String _status = '正在检查更新…';
  String get status => _status;

  String get currentVersionText => '当前版本 v${AppConstants.versionNumber}';

  /// 拉取官网版本号并与当前版本比较
  Future<void> check() async {
    if (_checking || _downloading) {
      return;
    }
    _checking = true;
    _status = '正在检查更新…';
    notifyListeners();

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(Uri.parse(AppConstants.versionApiUrl));
      final response = await request.close();
      if (response.statusCode != 200) {
        _latest = null;
        _status = '已是最新版本 v${AppConstants.versionNumber}';
        return;
      }
      final body = await response.transform(utf8.decoder).join();
      final data = jsonDecode(body);
      if (data is! Map) {
        _latest = null;
        _status = '已是最新版本 v${AppConstants.versionNumber}';
        return;
      }
      final version = (data['version'] ?? '').toString().trim();
      final fileUrl = (data['fileUrl'] ?? '').toString().trim();
      final fileSize = int.tryParse('${data['fileSize'] ?? 0}') ?? 0;
      final storeUrl = (data['iosStoreUrl'] ?? '').toString().trim();

      final isNewer = version.isNotEmpty &&
          compareVersions(version, AppConstants.versionNumber) > 0;
      // 苹果端走 App Store，必须有商店链接才算可更新
      final available = Platform.isIOS ? storeUrl.isNotEmpty : fileUrl.isNotEmpty;
      if (!isNewer || !available) {
        _latest = null;
        _status = '已是最新版本 v${AppConstants.versionNumber}';
      } else {
        _latest = AppUpdateInfo(
          version: version,
          fileUrl: fileUrl,
          fileSize: fileSize,
          storeUrl: storeUrl,
        );
        _status = '发现新版本 v$version';
      }
    } catch (_) {
      _latest = null;
      _status = '检查更新失败，请检查网络';
    } finally {
      client.close(force: true);
      _checking = false;
      notifyListeners();
    }
  }

  /// 下载最新 APK 并拉起安装；成功返回 null，失败返回错误提示
  Future<String?> downloadAndInstall() async {
    final info = _latest;
    if (info == null) {
      await check();
      return _latest == null ? null : '已发现新版本，请再次点击「自动更新」';
    }
    if (_downloading) {
      return null;
    }

    // 苹果不允许 App 自行安装，跳转 App Store 由用户手动更新
    if (Platform.isIOS) {
      final opened = await launchUrl(
        Uri.parse(info.storeUrl),
        mode: LaunchMode.externalApplication,
      );
      return opened ? null : '无法打开 App Store，请手动搜索「猎豹管家」更新';
    }

    _downloading = true;
    _status = '正在下载 v${info.version}…';
    notifyListeners();

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(info.fileUrl));
      final response = await request.close();
      if (response.statusCode != 200) {
        return '下载失败（HTTP ${response.statusCode}）';
      }

      final total = response.contentLength > 0 ? response.contentLength : info.fileSize;
      final dir = await getTemporaryDirectory();
      final file = File(p.join(dir.path, 'Cheetah-${info.version}.apk'));
      final sink = file.openWrite();

      var received = 0;
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          _status = '正在下载 ${(received * 100 ~/ total)}%';
          notifyListeners();
        }
      }
      await sink.flush();
      await sink.close();

      _status = '下载完成，正在打开安装程序…';
      notifyListeners();

      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) {
        return '安装包已下载，但无法自动打开：${result.message}';
      }
      _status = '发现新版本 v${info.version}';
      return null;
    } catch (error) {
      return '下载失败：$error';
    } finally {
      client.close(force: true);
      _downloading = false;
      notifyListeners();
    }
  }

  /// 按数字段比较版本号，1.3 与 1.3.0 视为相同
  static int compareVersions(String left, String right) {
    final a = _parse(left);
    final b = _parse(right);
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) {
        return x < y ? -1 : 1;
      }
    }
    return 0;
  }

  static List<int> _parse(String version) {
    final cleaned = version.trim().replaceFirst(RegExp(r'^[vV]'), '');
    return cleaned
        .split('.')
        .where((part) => part.isNotEmpty)
        .map((part) {
          final digits = RegExp(r'^\d+').stringMatch(part);
          return int.tryParse(digits ?? '') ?? 0;
        })
        .toList();
  }
}
