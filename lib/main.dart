import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'pages/home_shell.dart';
import 'services/device_service.dart';
import 'services/media_library.dart';
import 'services/settings_store.dart';
import 'services/update_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsStore.load();
  await MediaLibrary.instance.initialize();
  // 每次启动都拉取官网最新版本号，发现新版本时设置页红点亮起
  unawaited(UpdateService.instance.check());
  // 首次启动登记设备，已登记过则直接跳过，不再请求后台
  unawaited(DeviceService.instance.registerIfNeeded());
  runApp(CheetahApp(settings: settings));
}

class CheetahApp extends StatelessWidget {
  const CheetahApp({super.key, required this.settings});
  final SettingsStore settings;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '猎豹管家',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      themeMode: ThemeMode.light,
      home: HomeShell(settings: settings),
    );
  }
}
