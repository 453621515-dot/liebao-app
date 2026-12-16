import 'package:cheetah/services/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('自动播放秒数默认 3 秒并可持久化', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsStore.load();
    expect(settings.autoPlaySeconds, 3);

    await settings.setAutoPlaySeconds(5);
    expect(settings.autoPlaySeconds, 5);

    final reloaded = await SettingsStore.load();
    expect(reloaded.autoPlaySeconds, 5);
  });

  test('自动播放秒数限制在 1 到 60 之间', () async {
    SharedPreferences.setMockInitialValues({'image_autoplay_seconds': 0});
    final settings = await SettingsStore.load();
    expect(settings.autoPlaySeconds, 1);

    await settings.setAutoPlaySeconds(999);
    expect(settings.autoPlaySeconds, 60);
  });
}
