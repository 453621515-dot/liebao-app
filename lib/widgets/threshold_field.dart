import 'package:material_ui/material_ui.dart';

import '../models/storage_item.dart';
import '../theme/app_theme.dart';
import '../utils/size_filter.dart';
import 'common_widgets.dart';

class ThresholdOption {
  const ThresholdOption(this.label, this.bytes);
  final String label;
  final int bytes;
}

class ThresholdField extends StatefulWidget {
  const ThresholdField({
    super.key,
    required this.filter,
    this.presets,
    this.steps,
    this.sliderLabel,
  }) : assert(presets != null || steps != null);

  final SizeFilter filter;
  final List<ThresholdOption>? presets;
  final List<int>? steps;
  final String? sliderLabel;

  @override
  State<ThresholdField> createState() => _ThresholdFieldState();
}

class _ThresholdFieldState extends State<ThresholdField> {
  late final TextEditingController _customController;

  @override
  void initState() {
    super.initState();
    _customController = TextEditingController(text: widget.filter.customText);
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.filter,
      builder: (context, _) {
        final filter = widget.filter;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.presets case final presets?) ...[
              const FieldLabel(text: '大小阈值'),
              DropdownButtonFormField<int>(
                key: ValueKey(filter.presetBytes),
                initialValue: filter.presetBytes,
                hint: const Text('自定义阈值'),
                decoration: const InputDecoration(),
                items: [
                  for (final option in presets)
                    DropdownMenuItem(
                      value: option.bytes,
                      child: Text(option.label),
                    ),
                ],
                onChanged: (value) {
                  _customController.clear();
                  filter.selectPreset(value);
                },
              ),
            ],
            if (widget.steps case final steps?) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.sliderLabel ?? '最小文件大小',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.secondaryText,
                      ),
                    ),
                  ),
                  Text(
                    formatBytes(filter.effectiveBytes(steps)),
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Slider(
                value: filter.sliderIndex.toDouble().clamp(0, steps.length - 1),
                min: 0,
                max: (steps.length - 1).toDouble(),
                divisions: steps.length - 1,
                label: formatBytes(steps[filter.sliderIndex]),
                onChanged: (value) {
                  _customController.clear();
                  filter.selectSlider(value.round());
                },
              ),
            ],
            const SizedBox(height: 12),
            const FieldLabel(text: '自定义大小（≥，与软件阈值二选一）'),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _customController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(hintText: '输入数值'),
                    onChanged: widget.filter.setCustomText,
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 92,
                  child: DropdownButtonFormField<SizeUnit>(
                    initialValue: widget.filter.unit,
                    decoration: const InputDecoration(),
                    items: [
                      for (final unit in SizeUnit.values)
                        DropdownMenuItem(value: unit, child: Text(unit.label)),
                    ],
                    onChanged: (value) {
                      if (value != null) widget.filter.selectUnit(value);
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
