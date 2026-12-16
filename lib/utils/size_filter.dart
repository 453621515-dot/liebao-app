import 'package:flutter/foundation.dart';

enum SizeUnit {
  kb('KB', 1 << 10),
  mb('MB', 1 << 20),
  gb('GB', 1 << 30);

  const SizeUnit(this.label, this.factor);
  final String label;
  final int factor;
}

class SizeFilter extends ChangeNotifier {
  factory SizeFilter({int? presetBytes}) => SizeFilter._(presetBytes);
  SizeFilter._(this._presetBytes);

  int? _presetBytes;
  int _sliderIndex = 0;
  String _customText = '';
  SizeUnit _unit = SizeUnit.mb;

  int? get presetBytes => _presetBytes;
  int get sliderIndex => _sliderIndex;
  String get customText => _customText;
  SizeUnit get unit => _unit;

  int? get customBytes {
    final value = double.tryParse(_customText.trim());
    if (value == null || !value.isFinite || value <= 0) return null;
    final bytes = value * _unit.factor;
    if (!bytes.isFinite || bytes <= 0 || bytes > 9007199254740991) return null;
    return bytes.round();
  }

  bool get hasCustom => customBytes != null;

  void selectPreset(int? value) {
    _presetBytes = value;
    if (value != null) _customText = '';
    notifyListeners();
  }

  void selectSlider(int value) {
    _sliderIndex = value;
    _presetBytes = null;
    _customText = '';
    notifyListeners();
  }

  void setCustomText(String value) {
    _customText = value;
    if (hasCustom) {
      _presetBytes = null;
      _sliderIndex = 0;
    }
    notifyListeners();
  }

  void selectUnit(SizeUnit value) {
    _unit = value;
    if (hasCustom) {
      _presetBytes = null;
      _sliderIndex = 0;
    }
    notifyListeners();
  }

  int effectiveBytes(List<int> steps) =>
      customBytes ?? _presetBytes ?? steps[_sliderIndex];
}
