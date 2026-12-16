import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/duplicate_group.dart';
import '../models/storage_item.dart';
import '../services/duplicate_finder.dart';
import '../services/media_library.dart';
import '../theme/app_theme.dart';
import '../utils/size_filter.dart';
import '../widgets/common_widgets.dart';
import '../widgets/storage_item_tile.dart';
import '../widgets/threshold_field.dart';

class DuplicatesPage extends StatefulWidget {
  const DuplicatesPage({super.key});

  static const presets = [
    ThresholdOption('≥ 1 MB', 1 << 20),
    ThresholdOption('≥ 10 MB', 10 << 20),
    ThresholdOption('≥ 50 MB', 50 << 20),
    ThresholdOption('≥ 100 MB', 100 << 20),
    ThresholdOption('≥ 1 GB', 1 << 30),
  ];

  @override
  State<DuplicatesPage> createState() => _DuplicatesPageState();
}

class _DuplicatesPageState extends State<DuplicatesPage> {
  final MediaLibrary _library = MediaLibrary.instance;
  late final SizeFilter _filter = SizeFilter(
    presetBytes: DuplicatesPage.presets.first.bytes,
  );
  final List<DuplicateGroup> _groups = [];
  String _scope = Platform.isAndroid ? 'storage' : 'media';
  bool _includeHidden = false;
  bool _scanning = false;
  bool _completed = false;
  bool _cancelRequested = false;
  int _generation = 0;
  String _status = '选择扫描范围，点击「开始扫描」查找重复文件';
  String _currentPath = '';

  String get _summary {
    if (!_completed) return '';
    if (_groups.isEmpty) return '未发现重复文件';
    final count = _groups.fold<int>(0, (sum, group) => sum + group.count);
    final wasted = _groups.fold<int>(
      0,
      (sum, group) => sum + group.wastedBytes,
    );
    return '发现 ${_groups.length} 组重复文件（$count 个），全部清理可释放 ${formatBytes(wasted)}';
  }

  Future<void> _startScan() async {
    final generation = ++_generation;
    setState(() {
      _scanning = true;
      _completed = false;
      _cancelRequested = false;
      _groups.clear();
      _status = '正在请求存储权限…';
      _currentPath = '';
    });

    final granted = _scope == 'storage'
        ? await _library.requestFullStorageAccess()
        : await _library.requestMediaAccess(includeAudio: true);
    if (!mounted || generation != _generation) return;
    if (!granted) {
      setState(() {
        _scanning = false;
        _status = '未获得存储权限，无法扫描';
      });
      await _showPermissionDialog();
      return;
    }

    try {
      final minBytes = _filter.effectiveBytes([0]);
      final files = <StorageItem>[];
      var cancelled = false;
      if (_scope == 'storage') {
        final result = await _library.scanFileSystem(
          minBytes: minBytes,
          categories: Set.of(FileCategory.values),
          includeHidden: _includeHidden,
          isCancelled: () => _cancelRequested,
          onProgress: _onProgress,
        );
        files.addAll(result.items);
        cancelled = result.cancelled;
      } else {
        for (final type in [
          RequestType.common,
          if (!Platform.isIOS) RequestType.audio,
        ]) {
          final result = await _library.scanMedia(
            type: type,
            minBytes: minBytes,
            includeHidden: _includeHidden,
            isCancelled: () => _cancelRequested,
            onProgress: _onProgress,
          );
          files.addAll(result.items);
          cancelled = result.cancelled;
          if (cancelled) break;
        }
      }
      if (_cancelRequested || cancelled) throw const DuplicateScanCancelled();
      if (!mounted || generation != _generation) return;
      setState(() => _status = '扫描完成，共 ${files.length} 个候选文件，正在按文件大小分组…');

      final groups = await DuplicateFinder.find(
        files,
        isCancelled: () => _cancelRequested,
        onStatus: (status) {
          if (!mounted || generation != _generation || _cancelRequested) return;
          setState(() {
            _status = status;
            _currentPath = '';
          });
        },
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _groups
          ..clear()
          ..addAll(groups);
        _scanning = false;
        _completed = true;
        _status = '扫描完成';
      });
    } on DuplicateScanCancelled {
      if (!mounted || generation != _generation) return;
      setState(() {
        _scanning = false;
        _groups.clear();
        _status = '已取消扫描';
        _currentPath = '';
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _scanning = false;
        _status = '扫描失败：$error';
        _currentPath = '';
      });
    }
  }

  void _onProgress(ScanProgressInfo progress) {
    if (!mounted) return;
    setState(() {
      _status = '正在扫描：已检查 ${progress.checked} 个文件，候选 ${progress.found} 个';
      _currentPath = progress.currentPath;
    });
  }

  Future<void> _showPermissionDialog() async {
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('需要存储权限'),
        content: Text(
          _scope == 'storage'
              ? '请在系统设置中允许“所有文件访问”，或改用相册扫描。'
              : '请允许访问设备中的照片、视频和音频。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('打开设置'),
          ),
        ],
      ),
    );
    if (open == true) await openAppSettings();
  }

  void _deleteFromGroup(DuplicateGroup group, StorageItem item) {
    setState(() {
      group.files.removeWhere((file) => file.id == item.id);
      if (group.count < 2) _groups.remove(group);
      _status = '已删除：${item.name}';
    });
  }

  void _cancel() {
    _cancelRequested = true;
    setState(() => _status = '正在取消，等待当前比对完成…');
  }

  @override
  void dispose() {
    _generation++;
    _cancelRequested = true;
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 0),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              const PageHeader(
                title: '重复文件',
                subtitle: '先比对文件大小，再做头部快速哈希与全量 MD5 校验，结果准确可靠',
              ),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel(text: '扫描范围'),
                    DropdownButtonFormField<String>(
                      key: ValueKey(_scope),
                      initialValue: _scope,
                      decoration: const InputDecoration(),
                      items: [
                        if (Platform.isAndroid)
                          const DropdownMenuItem(
                            value: 'storage',
                            child: Text('全部存储'),
                          ),
                        const DropdownMenuItem(
                          value: 'media',
                          child: Text('系统相册与媒体库'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _scope = value);
                      },
                    ),
                    const SizedBox(height: 14),
                    ThresholdField(
                      filter: _filter,
                      presets: DuplicatesPage.presets,
                    ),
                    CheckboxListTile(
                      value: _includeHidden,
                      onChanged: (value) =>
                          setState(() => _includeHidden = value ?? false),
                      title: const Text(
                        '包含隐藏文件/目录',
                        style: TextStyle(fontSize: 13),
                      ),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                    ),
                    const SizedBox(height: 8),
                    ScanButtons(
                      scanning: _scanning,
                      onScan: _startScan,
                      onCancel: _cancel,
                      scanLabel: '开始扫描',
                    ),
                  ],
                ),
              ),
              ScanStatus(
                text: _status,
                currentPath: _currentPath,
                scanning: _scanning,
              ),
              if (!_scanning || _groups.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _summary,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
              if (_groups.isEmpty && !_scanning)
                const EmptyState(
                  icon: Icons.copy_all_outlined,
                  text: '相同内容的文件将按组显示',
                ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final group = _groups[index];
              return Container(
                key: ValueKey('${group.hash}-${group.count}'),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                  childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  title: Text(
                    group.header,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      group.files.first.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  children: [
                    for (final item in group.files)
                      StorageItemTile(
                        key: ValueKey(item.id),
                        item: item,
                        onDeleted: (deleted) =>
                            _deleteFromGroup(group, deleted),
                      ),
                  ],
                ),
              );
            }, childCount: _groups.length),
          ),
        ),
      ],
    );
  }
}
