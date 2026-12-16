import 'dart:collection';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';

import '../services/thumbnail_queue.dart';

class MediaThumbnail extends StatefulWidget {
  const MediaThumbnail({
    super.key,
    required this.asset,
    this.video = false,
    this.refreshKey,
  });
  final AssetEntity asset;
  final bool video;
  final String? refreshKey;

  static final LinkedHashMap<String, Uint8List> _cache = LinkedHashMap();
  static const int _cacheLimit = 140;

  static Uint8List? cached(String id) => _cache[id];

  static void evict(String id) => _cache.remove(id);

  static void _store(String id, Uint8List data) {
    _cache.remove(id);
    _cache[id] = data;
    if (_cache.length > _cacheLimit) _cache.remove(_cache.keys.first);
  }

  @override
  State<MediaThumbnail> createState() => _MediaThumbnailState();
}

class _MediaThumbnailState extends State<MediaThumbnail> {
  Uint8List? _data;
  ThumbnailHandle? _handle;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MediaThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset.id != widget.asset.id ||
        oldWidget.refreshKey != widget.refreshKey) {
      MediaThumbnail.evict(oldWidget.asset.id);
      _cancel();
      _data = null;
      _load();
    }
  }

  void _load() {
    final cached = MediaThumbnail.cached(widget.asset.id);
    if (cached != null) {
      _data = cached;
      return;
    }
    _handle = ThumbnailQueue.instance.schedule(
      (token) => widget.asset.thumbnailDataWithSize(
        const ThumbnailSize(420, 320),
        quality: 82,
        cancelToken: token,
      ),
      debugLabel: widget.asset.id,
    );
    _handle!.future.then((data) {
      if (!mounted || data == null) return;
      MediaThumbnail._store(widget.asset.id, data);
      setState(() => _data = data);
    });
  }

  void _cancel() {
    final handle = _handle;
    if (handle != null) ThumbnailQueue.instance.cancel(handle);
    _handle = null;
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return ColoredBox(
      color: widget.video ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (data != null)
            Image.memory(
              data,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            )
          else
            Center(
              child: Icon(
                widget.video
                    ? Icons.video_library_outlined
                    : Icons.image_outlined,
                color: widget.video
                    ? const Color(0xFF475569)
                    : const Color(0xFFCBD5E1),
                size: 34,
              ),
            ),
          if (widget.video)
            const Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0x99000000),
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: EdgeInsets.all(7),
                  child: Icon(Icons.play_arrow, color: Colors.white, size: 25),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
