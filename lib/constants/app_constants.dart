import 'dart:io';

abstract final class AppConstants {
  static const String appName = '猎豹管家';
  static const String version = 'v1.3.4';

  /// 当前打包版本号，与官网版本接口返回值比较，官网更高时提示自动更新
  static const String versionNumber = '1.3.4';
  static const String author = '作者：王波';
  static const String cooperation = '商务合作：微信 xfdyhh';
  static const String email = '电子邮件：1352335798@qq.com';
  static const String deleteWarning = '猎豹管家分析仅供参考，请确定无误后删除：';
  static const String siteUrl = 'https://liebao.fit';

  /// 官网横幅接口：后台换图后客户端无需重新打包即可更新
  static const String bannerApiUrl = 'https://liebao.fit/api/public/banner';

  /// 官网版本接口：每次启动拉取最新版本号（按当前平台查询）
  static String get versionApiUrl {
    final platform = Platform.isIOS ? 'IOS' : 'ANDROID';
    return 'https://liebao.fit/api/public/version?platform=$platform';
  }
}
