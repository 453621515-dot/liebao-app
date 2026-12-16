import 'dart:convert';

import 'package:cheetah/models/storage_item.dart';
import 'package:cheetah/pages/image_preview_page.dart';
import 'package:cheetah/services/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('缩小可低于 100%，单指不再缩放，自动播放循环切换', (tester) async {
    tester.view.physicalSize = const Size(800, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsStore.load();
    final imageBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScL9WQAAAABJRU5ErkJggg==',
    );
    final items = [
      _item('1', 'first.png', imageBytes.length),
      _item('2', 'second.png', imageBytes.length),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ImagePreviewPage(
          items: items,
          initialIndex: 0,
          settings: settings,
          onChanged: () {},
          imageLoader: (_) async => imageBytes,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('100%'), findsOneWidget);

    await tester.drag(
      find.byType(InteractiveViewer).first,
      const Offset(0, -120),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('100%'), findsOneWidget);

    await tester.tap(find.text('缩小'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('80%'), findsOneWidget);

    await tester.tap(find.text('缩小'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('64%'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('second.png'), findsOneWidget);

    await tester.tap(find.text('自动播放'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('first.png'), findsOneWidget);
    expect(find.text('停止播放'), findsOneWidget);

    await tester.tap(find.text('停止播放'));
    await tester.pump();
    expect(find.text('自动播放'), findsOneWidget);
  });
}

StorageItem _item(String id, String name, int bytes) {
  return StorageItem(
    id: id,
    name: name,
    displayPath: '/virtual/$name',
    bytes: bytes,
    modified: DateTime(2026),
    category: FileCategory.image,
    filePath: '/virtual/$name',
  );
}
