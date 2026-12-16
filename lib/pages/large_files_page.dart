import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/storage_item.dart';
import '../services/media_library.dart';
import '../theme/app_theme.dart';
import '../utils/size_filter.dart';
import '../widgets/common_widgets.dart';
import '../widgets/storage_item_tile.dart';
import '../widgets/threshold_field.dart';

class LargeFilesPage extends StatefulWidget {
  const LargeFilesPage({super.key});

  static const presets = [
    ThresholdOption('≥ 1 MB', 1 << 20),
    ThresholdOption('≥ 50 MB', 50 << 20),
    ThresholdOption('≥ 100 MB', 100 << 20),
    ThresholdOption('≥ 500 MB', 500 << 20),
    ThresholdOption('≥ 1 GB', 1 << 30),
    ThresholdOption('≥ 5 GB', 5 << 30),
  ];

  @override
  State<LargeFilesPage> createState() => _LargeFilesPageState();
}

class _LargeFilesPageState extends State<LargeFilesPage> {
  final MediaLibrary _library = MediaLibrary.instance;
  late final SizeFilter _filter = SizeFilter(
    presetBytes: LargeFilesPage.presets.first.bytes,
  );
  final Set<FileCategory> _categories = Set.of(FileCategory.values);
  final List<StorageItem> _results = [];
  List<AssetPathEntity> _albums = [];

  String _scope = Platform.isAndroid ? 'storage' : 'media';
  String? _albumId;
  bool _includeHidden = false;
  bool _scanning = false;
  bool _cancelRequested = false;
  int _generation = 0;
  String _status = '选择扫描范围和大小阈值，点击「开始扫描」';
  String _currentPath = '';

  Future<void> _startScan() async {
    if (_categories.isEmpty) {
      setState(() => _status = '请至少勾选一种文件类型');
      return;
    }
    final generation = ++_generation;
    setState(() {
      _scanning = true;
      _cancelRequested = false;
      _results.clear();
      _currentPath = '';
      _status = '正在请求存储权限…';
    });

    final granted = _scope == 'storage'
        ? await _library.requestFullStorageAccess()
        : await _library.requestMediaAccess(
            includeAudio: _categories.contains(FileCategory.audio),
          );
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
      bool cancelled = false;
      if (_scope == 'storage') {
        final result = await _library.scanFileSystem(
          minBytes: _filter.effectiveBytes([0]),
          categories: _categories,
          includeHidden: _includeHidden,
          isCancelled: () => _cancelRequested,
          onProgress: (progress) => _onProgress(progress, generation, '大文件'),
        );
        cancelled = result.cancelled;
        _results.addAll(result.items);
      } else {
        if (_albums.isEmpty) {
          _albums = await _library.loadAlbums(RequestType.common);
        }
        final mediaCategories = _categories
            .where(
              (category) =>
                  category != FileCategory.document &&
                  category != FileCategory.other,
            )
            .toSet();
        if (mediaCategories.any(
          (category) =>
              category == FileCategory.image || category == FileCategory.video,
        )) {
          final result = await _library.scanMedia(
            type: RequestType.common,
            minBytes: _filter.effectiveBytes([0]),
            albumId: _albumId,
            categories: mediaCategories,
            includeHidden: _includeHidden,
            isCancelled: () => _cancelRequested,
            onProgress: (progress) => _onProgress(progress, generation, '大文件'),
          );
          cancelled = result.cancelled;
          _results.addAll(result.items);
        }
        if (!Platform.isIOS &&
            !cancelled &&
            mediaCategories.contains(FileCategory.audio)) {
          final result = await _library.scanMedia(
            type: RequestType.audio,
            minBytes: _filter.effectiveBytes([0]),
            categories: const {FileCategory.audio},
            includeHidden: _includeHidden,
            isCancelled: () => _cancelRequested,
            onProgress: (progress) => _onProgress(progress, generation, '大文件'),
          );
          cancelled = result.cancelled;
          _results.addAll(result.items);
        }
      }
      if (!mounted || generation != _generation) return;
      _results.sort((a, b) => b.bytes.compareTo(a.bytes));
      setState(() {
        _scanning = false;
        _currentPath = '';
        _status = _buildFinalStatus(cancelled);
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _scanning = false;
        _currentPath = '';
        _status = '扫描失败：$error';
      });
    }
  }

  void _onProgress(ScanProgressInfo progress, int generation, noun) {
    if (!mounted || generation != _generation) return;
    setState(() {
      _status = '正在扫描：已检查 ${progress.checked} 个文件，发现 ${progress.found} 个$noun';
      _currentPath = progress.currentPath;
    });
  }

  String _buildFinalStatus(bool cancelled) {
    if (_results.isEmpty) {
      final scopeHint = _scope == 'media' ? '；相册模式不包含办公文档和其他文件' : '';
      return '${cancelled ? '已取消扫描' : '扫描结束'}，未发现符合条件的大文件$scopeHint';
    }
    final total = _results.fold<int>(0, (sum, item) => sum + item.bytes);
    return '${cancelled ? '已取消，保留当前结果' : '扫描完成'}：发现 ${_results.length} 个大文件，共 ${formatBytes(total)}，已按大小降序排列';
  }

  Future<void> _showPermissionDialog() async {
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('需要存储权限'),
        content: Text(
          _scope == 'storage'
              ? '请在系统设置中允许“所有文件访问”，用于扫描办公文档和其他文件。也可以改用相册扫描。'
              : '请允许访问设备中的照片、视频和音频。iOS“受限访问”仅扫描你选中的项目。',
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

  void _cancel() {
    _cancelRequested = true;
    setState(() => _status = '正在取消，等待当前文件处理完成…');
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
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              const PageHeader(
                title: '大文件扫描',
                subtitle: '快速找出占用设备空间的大文件，支持类别筛选、打开、查询与安全删除',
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
                            child: Text('全部存储（含文档与其他文件）'),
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
                    if (_scope == 'media') ...[
                      const SizedBox(height: 12),
                      const FieldLabel(text: '相册'),
                      DropdownButtonFormField<String?>(
                        key: ValueKey(_albumId),
                        initialValue: _albumId,
                        hint: const Text('全部相册'),
                        decoration: const InputDecoration(),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('全部相册'),
                          ),
                          for (final album in _albums.where(
                            (album) => !album.isAll,
                          ))
                            DropdownMenuItem<String?>(
                              value: album.id,
                              child: Text(album.name),
                            ),
                        ],
                        onChanged: (value) => setState(() => _albumId = value),
                      ),
                    ],
                    const SizedBox(height: 14),
                    ThresholdField(
                      filter: _filter,
                      presets: LargeFilesPage.presets,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final category in FileCategory.values)
                          FilterChip(
                            label: Text(category.label),
                            selected: _categories.contains(category),
                            onSelected: (selected) => setState(() {
                              selected
                                  ? _categories.add(category)
                                  : _categories.remove(category);
                            }),
                          ),
                      ],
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
                    if (_scope == 'media')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          Platform.isIOS
                              ? 'iOS 相册模式包含图片和视频；办公文档、音频与其他文件不开放全盘扫描。'
                              : '相册模式包含图片、视频和音频；办公文档与其他文件请使用 Android 全部存储。',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ),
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
              if (_results.isEmpty && !_scanning)
                const EmptyState(
                  icon: Icons.folder_open,
                  text: '扫描结果将在这里按文件大小显示',
                ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final item = _results[index];
              return StorageItemTile(
                key: ValueKey(item.id),
                item: item,
                onDeleted: (deleted) => setState(() {
                  _results.removeWhere((entry) => entry.id == deleted.id);
                  _status = '已删除：${deleted.name}（剩余 ${_results.length} 个）';
                }),
              );
            }, childCount: _results.length),
          ),
        ),
      ],
    );
  }
}
