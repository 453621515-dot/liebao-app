import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';

/// 首次启动登记设备：安卓用 Android ID、苹果用 identifierForVendor，
/// 均不需要用户授权；登记成功后在本地打标，之后启动不再请求。
class DeviceService {
  DeviceService._();

  static final DeviceService instance = DeviceService._();

  static const String _registeredKey = 'device_registered';
  static const String _registerApi =
      'https://liebao.fit/api/public/device/register';

  Future<void> registerIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_registeredKey) ?? false) {
        return;
      }

      final info = await _deviceInfo();
      if (info == null || info.deviceId.trim().isEmpty) {
        return;
      }

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      try {
        final request = await client.postUrl(Uri.parse(_registerApi));
        request.headers.contentType = ContentType.json;
        request.write(
          jsonEncode({
            'deviceId': info.deviceId,
            'platform': info.platform,
            'name': info.name,
            'version': AppConstants.versionNumber,
          }),
        );
        final response = await request.close();
        await response.drain<void>();
        if (response.statusCode >= 200 && response.statusCode < 300) {
          await prefs.setBool(_registeredKey, true);
        }
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      // 网络或系统异常时不打标，下次启动重试
    }
  }

  Future<_DeviceInfo?> _deviceInfo() async {
    final plugin = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final android = await plugin.androidInfo;
      return _DeviceInfo(
        deviceId: android.id,
        platform: 'ANDROID',
        name: '${android.manufacturer} ${android.model}'.trim(),
      );
    }
    if (Platform.isIOS) {
      final ios = await plugin.iosInfo;
      return _DeviceInfo(
        deviceId: ios.identifierForVendor ?? ios.utsname.machine,
        platform: 'IOS',
        name: ios.utsname.machine,
      );
    }
    return null;
  }
}

class _DeviceInfo {
  const _DeviceInfo({
    required this.deviceId,
    required this.platform,
    required this.name,
  });

  final String deviceId;
  final String platform;
  final String name;
}
