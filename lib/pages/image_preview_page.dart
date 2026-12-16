import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show Drag, VelocityTracker;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/storage_item.dart';
import '../services/file_actions.dart';
import '../services/jpeg_rotation_service.dart';
import '../services/settings_store.dart';

class ImagePreviewPage extends StatefulWidget {
  const ImagePreviewPage({
    super.key,
    required this.items,
    required this.initialIndex,
    required this.settings,
    required this.onChanged,
    this.imageLoader,
  });

  final List<StorageItem> items;
  final int initialIndex;
  final SettingsStore settings;
  final VoidCallback onChanged;
  @visibleForTesting
  final Future<Uint8List> Function(StorageItem item)? imageLoader;

  @override
  State<ImagePreviewPage> createState() => _ImagePreviewPageState();
}

class _ImagePreviewPageState extends State<ImagePreviewPage> {
  late final PageController _pageController = PageController(
    initialPage: widget.initialIndex,
  );
  final Map<String, GlobalKey<_ZoomableImageState>> _viewerKeys = {};
  late int _index = widget.initialIndex;
  int _rotation = 0;
  double _scale = 1;
  bool _barsVisible = true;
  bool _immersive = false;
  bool _saving = false;
  bool _autoPlaying = false;
  Timer? _autoPlayTimer;

  StorageItem get _current => widget.items[_index];

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettingsChanged);
  }

  void _onSettingsChanged() {
    if (_autoPlaying) _startAutoPlayTimer();
  }

  void _toggleAutoPlay() {
    final playing = !_autoPlaying;
    setState(() => _autoPlaying = playing);
    if (playing) {
      _startAutoPlayTimer();
    } else {
      _autoPlayTimer?.cancel();
      _autoPlayTimer = null;
    }
  }

  void _startAutoPlayTimer() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = Timer.periodic(
      Duration(seconds: widget.settings.autoPlaySeconds),
      (_) {
        if (!mounted || widget.items.length < 2) return;
        _goTo((_index + 1) % widget.items.length);
      },
    );
  }

  GlobalKey<_ZoomableImageState> _keyFor(StorageItem item) =>
      _viewerKeys.putIfAbsent(item.id, () => GlobalKey<_ZoomableImageState>());

  /// 左右翻页直接监听触摸点实现，不注册任何手势识别器：
  /// 单指轻滑即可跟手翻页；双指全部交给 InteractiveViewer 缩放，
  /// 不存在手势竞争，双指缩放不会被翻页抢走。
  final Set<int> _downPointers = <int>{};
  int? _dragPointer;
  bool _dragging = false;
  Offset _dragStart = Offset.zero;
  Offset _dragStartGlobal = Offset.zero;
  double _dragStartPixels = 0;
  int _dragBaseIndex = 0;
  VelocityTracker? _velocityTracker;

  /// 原生拖拽会话：拖拽过程中不会启动任何归位动画，
  /// 手指按住停在半页时页面保持不动，松手后才决定回弹还是翻页。
  Drag? _scrollDrag;

  void _onPointerDown(PointerDownEvent event) {
    _downPointers.add(event.pointer);
    if (_downPointers.length > 1) {
      // 第二根手指落下：取消单指翻页，把半页拉回复位，专心缩放
      if (_dragging) _cancelPageDrag();
      return;
    }
    if (!_pageController.hasClients) return;
    if (!_pageController.position.hasContentDimensions) return;
    _dragPointer = event.pointer;
    _dragStart = event.localPosition;
    _dragStartGlobal = event.position;
    _dragStartPixels = _pageController.offset;
    _dragBaseIndex = _index;
    _velocityTracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
  }

  bool _atPanEdge(bool left) {
    final state = _keyFor(_current).currentState;
    if (state == null) return true;
    return state.isAtPanEdge(left);
  }

  void _beginPageDrag(PointerMoveEvent event) {
    _dragging = true;
    _scrollDrag = _pageController.position.drag(
      DragStartDetails(
        sourceTimeStamp: event.timeStamp,
        globalPosition: _dragStartGlobal,
        localPosition: _dragStart,
        kind: event.kind,
      ),
      () => _scrollDrag = null,
    );
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_dragPointer != event.pointer || _downPointers.length != 1) return;
    _velocityTracker?.addPosition(event.timeStamp, event.localPosition);
    final dx = event.localPosition.dx - _dragStart.dx;
    final dy = event.localPosition.dy - _dragStart.dy;
    if (!_dragging) {
      // 20px 起步（略大于点按判定距离），横向意图明确即开始跟手
      if (dx.abs() < 20 || dx.abs() < dy.abs()) return;
      if (_scale > 1.01) {
        // 放大状态：先拖图片本身，到达左/右边界后才进入翻页
        if (!_atPanEdge(dx > 0)) return;
        _dragStartPixels = _pageController.offset;
      }
      _beginPageDrag(event);
    }
    _scrollDrag?.update(
      DragUpdateDetails(
        sourceTimeStamp: event.timeStamp,
        delta: event.delta,
        primaryDelta: event.delta.dx,
        globalPosition: event.position,
        localPosition: event.localPosition,
      ),
    );
  }

  void _onPointerUp(PointerUpEvent event) {
    _downPointers.remove(event.pointer);
    if (_dragPointer != event.pointer) return;
    _velocityTracker?.addPosition(event.timeStamp, event.localPosition);
    if (!_dragging || !_pageController.hasClients) {
      _dragging = false;
      _dragPointer = null;
      _velocityTracker = null;
      _scrollDrag = null;
      return;
    }
    final width = _pageController.position.viewportDimension;
    final delta = _pageController.offset - _dragStartPixels;
    final velocity = _velocityTracker?.getVelocity().pixelsPerSecond.dx ?? 0;
    var target = _dragBaseIndex;
    // 轻滑即可翻页：速度超过 200px/s 或拖动超过 18% 屏宽
    if (velocity.abs() > 200) {
      target = velocity < 0 ? _dragBaseIndex + 1 : _dragBaseIndex - 1;
    } else if (delta.abs() > width * 0.18) {
      target = delta > 0 ? _dragBaseIndex + 1 : _dragBaseIndex - 1;
    }
    _endPageDrag(target);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _downPointers.remove(event.pointer);
    if (_dragPointer != event.pointer) return;
    if (_dragging) {
      _cancelPageDrag();
    } else {
      _dragPointer = null;
      _velocityTracker = null;
    }
  }

  /// 松手（或取消）时才结束拖拽并归位；拖拽中途不调用，页面就一直停在原地
  void _endPageDrag(int target) {
    _dragging = false;
    _dragPointer = null;
    _velocityTracker = null;
    final drag = _scrollDrag;
    _scrollDrag = null;
    drag?.cancel();
    _settlePage(target);
  }

  void _cancelPageDrag() => _endPageDrag(_dragBaseIndex);

  void _settlePage(int index) {
    if (!_pageController.hasClients) return;
    final target = index.clamp(0, widget.items.length - 1);
    // 剩余距离越短动画越快，接近原生相册的回弹手感
    final width = _pageController.position.viewportDimension;
    final remaining = width > 0
        ? ((_pageController.offset - target * width).abs() / width).clamp(0.1, 1.0)
        : 0.3;
    _pageController.animateToPage(
      target,
      duration: Duration(milliseconds: (140 + 160 * remaining).round()),
      curve: Curves.easeOutCubic,
    );
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.items.length) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  void _toggleBars() {
    setState(() {
      _barsVisible = !_barsVisible;
      if (_barsVisible) _immersive = false;
    });
    SystemChrome.setEnabledSystemUIMode(
      _barsVisible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    );
  }

  void _toggleImmersive() {
    setState(() {
      _immersive = !_immersive;
      _barsVisible = !_immersive;
    });
    SystemChrome.setEnabledSystemUIMode(
      _immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  Future<void> _saveRotation() async {
    if (_rotation == 0 || _saving) return;
    setState(() => _saving = true);
    final item = _current;
    try {
      final result = await JpegRotationService.rotateAndSave(item, _rotation);
      if (!mounted) return;
      setState(() {
        final savedIndex = widget.items.indexWhere(
          (entry) => entry.id == item.id,
        );
        if (savedIndex >= 0) widget.items[savedIndex] = result.item;
        _rotation = 0;
        _scale = 1;
      });
      _keyFor(result.item).currentState?.resetTransform();
      widget.onChanged();
      _message(result.savedCopy ? '已保存无损旋转副本，原图保留' : '已无损保存旋转后的原图');
    } catch (error) {
      _message('保存失败：$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteCurrent() async {
    final item = _current;
    final result = await FileActions.deleteWithConfirmation(context, item);
    if (result?.success != true || !mounted) return;
    final removedIndex = _index;
    setState(() {
      widget.items.removeAt(removedIndex);
      _rotation = 0;
      _scale = 1;
    });
    _viewerKeys.remove(item.id);
    widget.onChanged();
    if (widget.items.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final next = math.min(removedIndex, widget.items.length - 1);
    _pageController.jumpToPage(next);
    setState(() => _index = next);
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    widget.settings.removeListener(_onSettingsChanged);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.settings,
      builder: (context, _) {
        if (widget.items.isEmpty) {
          return const Scaffold(
            backgroundColor: Colors.black,
            body: SizedBox.shrink(),
          );
        }
        _index = _index.clamp(0, widget.items.length - 1);
        final item = _current;
        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: _onPointerCancel,
                  child: GestureDetector(
                    onTap: _toggleBars,
                    child: PageView.builder(
                      controller: _pageController,
                      // 关闭 PageView 自带的触摸滚动，翻页由上面的触摸监听驱动
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: widget.items.length,
                      onPageChanged: (value) => setState(() {
                        _index = value;
                        _rotation = 0;
                        _scale = 1;
                      }),
                      itemBuilder: (context, index) {
                        final pageItem = widget.items[index];
                        return _ZoomableImage(
                          key: _keyFor(pageItem),
                          item: pageItem,
                          rotation: index == _index ? _rotation : 0,
                          imageLoader: widget.imageLoader,
                          onScaleChanged: index == _index
                              ? (scale) {
                                  if (!mounted ||
                                      (scale - _scale).abs() < 0.01) {
                                    return;
                                  }
                                  setState(() => _scale = scale);
                                }
                              : null,
                        );
                      },
                    ),
                  ),
                ),
              ),
              if (_barsVisible) ...[
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Container(
                      color: const Color(0xE60B1220),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 7,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(
                              Icons.arrow_back,
                              color: Colors.white,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${_index + 1} / ${widget.items.length} · ${formatBytes(item.bytes)}',
                                  style: const TextStyle(
                                    color: Color(0xFF93C5FD),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () =>
                                FileActions.showLocation(context, item),
                            icon: const Icon(
                              Icons.folder_outlined,
                              color: Colors.white,
                            ),
                            tooltip: '定位',
                          ),
                          IconButton(
                            onPressed: () => FileActions.share(context, item),
                            icon: const Icon(
                              Icons.share_outlined,
                              color: Colors.white,
                            ),
                            tooltip: '分享',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Container(
                      color: const Color(0xF2111827),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            _ToolButton(
                              icon: Icons.chevron_left,
                              label: '上一张',
                              onPressed: _index > 0
                                  ? () => _goTo(_index - 1)
                                  : null,
                            ),
                            _ToolButton(
                              icon: Icons.chevron_right,
                              label: '下一张',
                              onPressed: _index < widget.items.length - 1
                                  ? () => _goTo(_index + 1)
                                  : null,
                            ),
                            _ToolButton(
                              icon: Icons.zoom_out,
                              label: '缩小',
                              onPressed: () =>
                                  _keyFor(item).currentState?.zoom(0.8),
                            ),
                            _ToolButton(
                              icon: Icons.zoom_in,
                              label: '放大',
                              onPressed: () =>
                                  _keyFor(item).currentState?.zoom(1.25),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              child: Text(
                                '${(_scale * 100).round()}%',
                                style: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            _ToolButton(
                              icon: Icons.fullscreen,
                              label: '全屏',
                              onPressed: _toggleImmersive,
                            ),
                            _ToolButton(
                              icon: _autoPlaying
                                  ? Icons.pause_circle_outline
                                  : Icons.play_circle_outline,
                              label: _autoPlaying ? '停止播放' : '自动播放',
                              color: _autoPlaying
                                  ? const Color(0xFF60A5FA)
                                  : const Color(0xFFE5E7EB),
                              onPressed: widget.items.length > 1
                                  ? _toggleAutoPlay
                                  : null,
                            ),
                            _ToolButton(
                              icon: Icons.rotate_90_degrees_cw,
                              label: '旋转',
                              onPressed: () => setState(
                                () => _rotation = (_rotation + 90) % 360,
                              ),
                            ),
                            _ToolButton(
                              icon: Icons.save_outlined,
                              label: _saving ? '保存中' : '保存',
                              onPressed:
                                  !_saving &&
                                      _rotation != 0 &&
                                      JpegRotationService.supports(item)
                                  ? _saveRotation
                                  : null,
                            ),
                            _ToolButton(
                              icon: Icons.delete_outline,
                              label: '删除',
                              color: const Color(0xFFF87171),
                              onPressed: _deleteCurrent,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (!_barsVisible)
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: SafeArea(
                    child: IconButton.filled(
                      onPressed: _toggleBars,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0x66000000),
                      ),
                      icon: const Icon(
                        Icons.fullscreen_exit,
                        color: Colors.white,
                      ),
                      tooltip: '退出全屏',
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({
    super.key,
    required this.item,
    required this.rotation,
    this.imageLoader,
    this.onScaleChanged,
  });

  final StorageItem item;
  final int rotation;
  final Future<Uint8List> Function(StorageItem item)? imageLoader;
  final ValueChanged<double>? onScaleChanged;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final TransformationController _controller = TransformationController();
  final GlobalKey _imageKey = GlobalKey();
  Uint8List? _bytes;
  String? _error;
  double _scale = 1;
  int _pointers = 0;

  /// 双指按下即可拖动；单指需要放大后才拖动，未放大时保留左右翻页
  bool get _canPan => _scale > 1.01 || _pointers >= 2;

  void _changePointers(int delta) {
    final next = (_pointers + delta).clamp(0, 10);
    if (next == _pointers) return;
    setState(() => _pointers = next);
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTransform);
    _load();
  }

  @override
  void didUpdateWidget(covariant _ZoomableImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.modified != widget.item.modified ||
        oldWidget.item.bytes != widget.item.bytes) {
      _bytes = null;
      _error = null;
      _controller.value = Matrix4.identity();
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final loader = widget.imageLoader;
      final Uint8List bytes;
      if (loader != null) {
        bytes = await loader(widget.item);
      } else {
        final file = await widget.item.resolveOriginalFile();
        if (file == null) throw StateError('无法取得原图');
        bytes = await file.readAsBytes();
      }
      if (!mounted) return;
      setState(() => _bytes = bytes);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  void _onTransform() {
    final scale = _matrixScale;
    if ((scale - _scale).abs() >= 0.005) {
      _scale = scale;
      widget.onScaleChanged?.call(scale);
      if (mounted) setState(() {});
    }
    if (scale > 1.01) _clampToBounds();
  }

  /// 图片在屏幕上的显示尺寸（含 90° 旋转后的宽高互换）
  Size? _displaySize() {
    final box = _imageKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final rotated = widget.rotation % 180 != 0;
    return rotated ? Size(box.size.height, box.size.width) : box.size;
  }

  /// 当前单指平移是否已到图片左/右边界。
  /// 放大时到达边界后继续拖动就交给外层翻页，而不是露出黑边。
  bool isAtPanEdge(bool left) {
    final scale = _matrixScale;
    if (scale <= 1.01) return true;
    final viewport = context.size;
    final display = _displaySize();
    if (viewport == null || display == null) return false;
    final scaledWidth = display.width * scale;
    if (scaledWidth <= viewport.width + 1) return true;
    final limit = (scaledWidth - viewport.width) / 2;
    final tx = _controller.value.storage[12];
    return left ? tx >= limit - 2 : tx <= -limit + 2;
  }

  /// 上下左右都贴边即停：任何方向到达图片边界后都不能再拖出黑色区域，
  /// 左右到边后继续拖动由外层接管翻页。
  void _clampToBounds() {
    final viewport = context.size;
    final display = _displaySize();
    if (viewport == null || display == null) return;
    final scale = _matrixScale;
    final limitX =
        math.max(0.0, (display.width * scale - viewport.width) / 2);
    final limitY =
        math.max(0.0, (display.height * scale - viewport.height) / 2);
    final matrix = _controller.value;
    final tx = matrix.storage[12];
    final ty = matrix.storage[13];
    final cx = tx.clamp(-limitX, limitX);
    final cy = ty.clamp(-limitY, limitY);
    if ((cx - tx).abs() < 0.01 && (cy - ty).abs() < 0.01) return;
    _controller.value = Matrix4.copy(matrix)
      ..storage[12] = cx
      ..storage[13] = cy;
  }

  /// 矩阵 Z 轴始终为 1，不能用 getMaxScaleOnAxis 判断缩小比例。
  double get _matrixScale {
    final storage = _controller.value.storage;
    return math.sqrt(storage[0] * storage[0] + storage[1] * storage[1]);
  }

  void zoom(double factor) {
    final current = _matrixScale;
    final target = (current * factor).clamp(0.4, 6.0);
    final ratio = target / current;
    _controller.value = _controller.value.multiplied(
      Matrix4.diagonal3Values(ratio, ratio, ratio),
    );
    if ((target - 1).abs() < 0.001) _controller.value = Matrix4.identity();
  }

  /// 双指缩放可以临时缩小到 100% 以下，松手后回到 100%；
  /// 100% 时的双指平移也一并复位，避免图片停在偏移位置。
  void _onInteractionEnd(ScaleEndDetails details) {
    if (_scale <= 1.001) _controller.value = Matrix4.identity();
  }

  void resetTransform() {
    _controller.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTransform)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (_error != null) {
      return Center(
        child: Text(
          '图片加载失败\n$_error',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
      );
    }
    if (bytes == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return Listener(
      onPointerDown: (_) => _changePointers(1),
      onPointerUp: (_) => _changePointers(-1),
      onPointerCancel: (_) => _changePointers(-1),
      child: InteractiveViewer(
        transformationController: _controller,
        alignment: Alignment.center,
        minScale: 0.4,
        maxScale: 6,
        panEnabled: _canPan,
        scaleEnabled: true,
        // 放大后不限制拖动范围，头、脚、左右边缘都能拖到屏幕里查看
        boundaryMargin: const EdgeInsets.all(double.infinity),
        onInteractionEnd: _onInteractionEnd,
        child: Center(
          child: Transform.rotate(
            angle: widget.rotation * math.pi / 180,
            child: Image.memory(
              key: _imageKey,
              bytes,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color = const Color(0xFFE5E7EB),
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 62,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: color,
          disabledForegroundColor: const Color(0xFF475569),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 10)),
          ],
        ),
      ),
    );
  }
}
