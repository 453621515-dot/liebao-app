import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/storage_item.dart';
import '../services/file_actions.dart';
import '../services/media_library.dart';
import '../services/settings_store.dart';
import '../theme/app_theme.dart';
import '../utils/size_filter.dart';
import '../widgets/common_widgets.dart';
import '../widgets/media_thumbnail.dart';
import '../widgets/threshold_field.dart';
import 'image_preview_page.dart';
import 'video_player_page.dart';

enum MediaSort { size, sizeAscending, name, modified }

class MediaGalleryPage extends StatefulWidget {
  const MediaGalleryPage({
    super.key,
    required this.isVideo,
    required this.settings,
  });

  final bool isVideo;
  final SettingsStore settings;

  static const imageSteps = [
    1 << 10,
    10 << 10,
    50 << 10,
    100 << 10,
    200 << 10,
    500 << 10,
    1 << 20,
    2 << 20,
    5 << 20,
    10 << 20,
  ];
  static const videoSteps = [
    1 << 20,
    5 << 20,
    10 << 20,
    50 << 20,
    100 << 20,
    500 << 20,
    1 << 30,
    2 << 30,
    5 << 30,
    10 << 30,
  ];

  @override
  State<MediaGalleryPage> createState() => _MediaGalleryPageState();
}

class _MediaGalleryPageState extends State<MediaGalleryPage> {
  static const int _pageSize = 60;
  final MediaLibrary _library = MediaLibrary.instance;
  late final List<int> _steps = widget.isVideo
      ? MediaGalleryPage.videoSteps
      : MediaGalleryPage.imageSteps;
  late final SizeFilter _filter = SizeFilter(presetBytes: _steps.first);
  final List<StorageItem> _items = [];
  List<AssetPathEntity> _albums = [];
  String? _albumId;
  MediaSort _sort = MediaSort.size;
  int _loaded = 0;
  bool _scanning = false;
  bool _cancelRequested = false;
  int _generation = 0;
  late String _status =
      '拖动滑块设置最小${widget.isVideo ? '视频' : '图片'}大小，点击「扫描全部${widget.isVideo ? '视频' : '图片'}」';
  String _currentPath = '';

  String get _noun => widget.isVideo ? '视频' : '图片';
  RequestType get _type =>
      widget.isVideo ? RequestType.video : RequestType.image;

  Future<void> _startScan() async {
    final generation = ++_generation;
    setState(() {
      _scanning = true;
      _cancelRequested = false;
      _items.clear();
      _loaded = 0;
      _currentPath = '';
      _status = '正在请求相册权限…';
    });
    final granted = await _library.requestMediaAccess();
    if (!mounted || generation != _generation) return;
    if (!granted) {
      setState(() {
        _scanning = false;
        _status = '未获得相册权限，无法扫描$_noun';
      });
      await _showPermissionDialog();
      return;
    }

    try {
      _albums = await _library.loadAlbums(_type);
      final result = await _library.scanMedia(
        type: _type,
        minBytes: _filter.effectiveBytes(_steps),
        albumId: _albumId,
        categories: {widget.isVideo ? FileCategory.video : FileCategory.image},
        isCancelled: () => _cancelRequested,
        onProgress: (progress) {
          if (!mounted || generation != _generation) return;
          setState(() {
            _status =
                '正在扫描：已检查 ${progress.checked} 个文件，发现 ${progress.found} 个$_noun';
            _currentPath = progress.currentPath;
          });
        },
      );
      if (!mounted || generation != _generation) return;
      _items.addAll(result.items);
      _sortItems(resetPage: true);
      setState(() {
        _scanning = false;
        _currentPath = '';
        _status = _summary(result.cancelled ? '已取消，保留当前结果' : '扫描结束');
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

  String _summary(String prefix) {
    if (_items.isEmpty) return '$prefix：未发现符合条件的$_noun';
    final total = _items.fold<int>(0, (sum, item) => sum + item.bytes);
    return '$prefix：共 ${_items.length} 个$_noun，总计 ${formatBytes(total)}';
  }

  void _sortItems({bool resetPage = false}) {
    switch (_sort) {
      case MediaSort.size:
        _items.sort((a, b) => b.bytes.compareTo(a.bytes));
        break;
      case MediaSort.sizeAscending:
        _items.sort((a, b) => a.bytes.compareTo(b.bytes));
        break;
      case MediaSort.name:
        _items.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        break;
      case MediaSort.modified:
        _items.sort((a, b) => b.modified.compareTo(a.modified));
        break;
    }
    if (resetPage) {
      _loaded = _items.length < _pageSize ? _items.length : _pageSize;
    }
  }

  void _loadMore() {
    setState(() => _loaded = (_loaded + _pageSize).clamp(0, _items.length));
  }

  void _loadAll() => setState(() => _loaded = _items.length);

  void _refreshAfterPreview() {
    if (!mounted) return;
    setState(() {
      _loaded = _loaded.clamp(0, _items.length);
      _status = _summary('已更新');
    });
  }

  Future<void> _delete(StorageItem item) async {
    final result = await FileActions.deleteWithConfirmation(context, item);
    if (result?.success != true || !mounted) return;
    setState(() {
      final index = _items.indexWhere((entry) => entry.id == item.id);
      if (index >= 0) {
        _items.removeAt(index);
        if (index < _loaded) _loaded--;
      }
      _loaded = _loaded.clamp(0, _items.length);
      _status = _summary('已删除 1 个文件，剩余');
    });
  }

  void _open(int index) {
    if (widget.isVideo) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VideoPlayerPage(
            item: _items[index],
            onDeleted: () {
              _items.removeAt(index);
              _refreshAfterPreview();
            },
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ImagePreviewPage(
          items: _items,
          initialIndex: index,
          settings: widget.settings,
          onChanged: _refreshAfterPreview,
        ),
      ),
    );
  }

  Future<void> _showPermissionDialog() async {
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('需要相册权限'),
        content: Text('请允许访问设备中的$_noun。系统“受限访问”模式下仅显示你选中的项目。'),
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
    setState(() => _status = '正在取消，等待当前资源处理完成…');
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
    final columns = (MediaQuery.sizeOf(context).width / 182).floor().clamp(
      2,
      4,
    );
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 0),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              PageHeader(
                title: widget.isVideo ? '视频查看器' : '图片管理器',
                subtitle: widget.isVideo
                    ? '扫描设备视频，缩略图浏览，点击播放，支持定位与删除'
                    : '扫描设备图片，虚拟化缩略图网格，点击预览、缩放、旋转与无损保存',
              ),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel(text: '扫描相册'),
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
                    const SizedBox(height: 12),
                    ThresholdField(
                      filter: _filter,
                      steps: _steps,
                      sliderLabel:
                          '最小$_noun大小（${formatBytes(_steps.first)} - ${formatBytes(_steps.last)}）',
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<MediaSort>(
                            initialValue: _sort,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.sort, size: 19),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: MediaSort.size,
                                child: Text('按大小降序'),
                              ),
                              DropdownMenuItem(
                                value: MediaSort.sizeAscending,
                                child: Text('按大小升序'),
                              ),
                              DropdownMenuItem(
                                value: MediaSort.name,
                                child: Text('按名称排序'),
                              ),
                              DropdownMenuItem(
                                value: MediaSort.modified,
                                child: Text('按修改时间'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value == null) return;
                              setState(() {
                                _sort = value;
                                _sortItems(resetPage: true);
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ScanButtons(
                      scanning: _scanning,
                      onScan: _startScan,
                      onCancel: _cancel,
                      scanLabel: '扫描全部$_noun',
                    ),
                  ],
                ),
              ),
              ScanStatus(
                text: _status,
                currentPath: _currentPath,
                scanning: _scanning,
              ),
              if (_items.isEmpty && !_scanning)
                EmptyState(
                  icon: widget.isVideo
                      ? Icons.video_library_outlined
                      : Icons.photo_library_outlined,
                  text: '$_noun缩略图将在这里显示',
                ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.73,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _MediaCard(
                item: _items[index],
                isVideo: widget.isVideo,
                onOpen: () => _open(index),
                onDelete: () => _delete(_items[index]),
              ),
              childCount: _loaded,
            ),
          ),
        ),
        if (_loaded < _items.length)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: _loadMore,
                    child: Text('加载更多（$_loaded/${_items.length}）'),
                  ),
                  const SizedBox(width: 12),
                  TextButton(onPressed: _loadAll, child: const Text('全部加载')),
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }
}

class _MediaCard extends StatelessWidget {
  const _MediaCard({
    required this.item,
    required this.isVideo,
    required this.onOpen,
    required this.onDelete,
  });

  final StorageItem item;
  final bool isVideo;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: SizedBox(
                width: double.infinity,
                child: MediaThumbnail(
                  asset: item.asset!,
                  video: isVideo,
                  refreshKey:
                      '${item.bytes}-${item.modified.millisecondsSinceEpoch}',
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 8, 4, 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  formatBytes(item.bytes),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryText,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      onPressed: () => FileActions.showLocation(context, item),
                      icon: const Icon(Icons.folder_outlined, size: 19),
                      color: AppColors.primary,
                      tooltip: '定位',
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline, size: 19),
                      color: AppColors.danger,
                      tooltip: '删除',
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
