import 'package:cheetah/utils/size_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('预设与自定义阈值二选一互相清空', () {
    final filter = SizeFilter(presetBytes: 1 << 20);

    filter.setCustomText('2.5');
    expect(filter.hasCustom, isTrue);
    expect(filter.presetBytes, isNull);
    expect(filter.customBytes, (2.5 * (1 << 20)).round());

    filter.selectPreset(50 << 20);
    expect(filter.customText, isEmpty);
    expect(filter.customBytes, isNull);
    expect(filter.effectiveBytes([0]), 50 << 20);
  });

  test('自定义与滑块互斥且双方保持可用', () {
    final steps = [1024, 2048, 4096];
    final filter = SizeFilter(presetBytes: steps.first);

    filter.selectSlider(2);
    expect(filter.effectiveBytes(steps), 4096);
    filter.setCustomText('3');
    filter.selectUnit(SizeUnit.kb);
    expect(filter.sliderIndex, 0);
    expect(filter.effectiveBytes(steps), 3072);

    filter.selectSlider(1);
    expect(filter.customText, isEmpty);
    expect(filter.effectiveBytes(steps), 2048);
  });
}
