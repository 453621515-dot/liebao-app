import 'package:cheetah/main.dart';
import 'package:cheetah/services/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('应用包含五个模块并默认启用完整图片手势', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsStore.load();
    await tester.pumpWidget(CheetahApp(settings: settings));

    expect(find.text('猎豹管家'), findsOneWidget);
    expect(find.text('大文件扫描'), findsOneWidget);
    expect(find.text('大文件'), findsOneWidget);
    expect(find.text('重复'), findsOneWidget);
    expect(find.text('图片'), findsWidgets);
    expect(find.text('视频'), findsWidgets);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/images/banner_liebao.png',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('设置').last);
    await tester.pump();
    expect(find.text('图片查看 · 手势操作'), findsOneWidget);
    expect(find.text('左右翻页与图片缩放'), findsOneWidget);
    expect(find.text('平移图片'), findsNothing);
    expect(settings.gestureMode, ImageGestureMode.swipeNavigate);
  });
}
