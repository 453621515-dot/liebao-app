import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ImageGestureMode { swipeNavigate, panImage }

class SettingsStore extends ChangeNotifier {
  SettingsStore._(this._preferences)
    : _gestureMode =
          ImageGestureMode.values[_preferences.getInt(_gestureModeKey) ?? 0],
      _autoPlaySeconds =
          (_preferences.getInt(_autoPlaySecondsKey) ?? defaultAutoPlaySeconds)
              .clamp(1, 60);

  static const String _gestureModeKey = 'image_gesture_mode';
  static const String _autoPlaySecondsKey = 'image_autoplay_seconds';
  static const int defaultAutoPlaySeconds = 3;
  final SharedPreferences _preferences;
  ImageGestureMode _gestureMode;
  int _autoPlaySeconds;

  ImageGestureMode get gestureMode => _gestureMode;

  int get autoPlaySeconds => _autoPlaySeconds;

  static Future<SettingsStore> load() async {
    return SettingsStore._(await SharedPreferences.getInstance());
  }

  Future<void> setGestureMode(ImageGestureMode value) async {
    if (_gestureMode == value) return;
    _gestureMode = value;
    notifyListeners();
    await _preferences.setInt(_gestureModeKey, value.index);
  }

  Future<void> setAutoPlaySeconds(int value) async {
    final seconds = value.clamp(1, 60);
    if (_autoPlaySeconds == seconds) return;
    _autoPlaySeconds = seconds;
    notifyListeners();
    await _preferences.setInt(_autoPlaySecondsKey, seconds);
  }
}
