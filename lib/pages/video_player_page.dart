import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/storage_item.dart';
import '../services/file_actions.dart';

class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({
    super.key,
    required this.item,
    required this.onDeleted,
  });

  final StorageItem item;
  final VoidCallback onDeleted;

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _controller;
  String? _error;
  bool _fullScreen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final file = await widget.item.resolveOriginalFile();
      if (file == null || !await file.exists()) throw StateError('无法读取视频文件');
      final controller = VideoPlayerController.file(file);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onChanged);
      setState(() => _controller = controller);
      await controller.play();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _toggleFullScreen() {
    setState(() => _fullScreen = !_fullScreen);
    if (_fullScreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      _restoreSystemUi();
    }
  }

  void _restoreSystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  }

  Future<void> _delete() async {
    await _controller?.pause();
    if (!mounted) return;
    final result = await FileActions.deleteWithConfirmation(
      context,
      widget.item,
    );
    if (result?.success != true || !mounted) return;
    widget.onDeleted();
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _controller
      ?..removeListener(_onChanged)
      ..dispose();
    _restoreSystemUi();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _fullScreen
          ? null
          : AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15),
                  ),
                  Text(
                    formatBytes(widget.item.bytes),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF93C5FD),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  onPressed: () => FileActions.share(context, widget.item),
                  icon: const Icon(Icons.share_outlined),
                ),
                IconButton(
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
      body: SafeArea(
        child: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    '视频加载失败\n$_error',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
              )
            : controller == null
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            : Column(
                children: [
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: controller.value.aspectRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            GestureDetector(
                              onTap: () => controller.value.isPlaying
                                  ? controller.pause()
                                  : controller.play(),
                              child: VideoPlayer(controller),
                            ),
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: IconButton.filled(
                                onPressed: _toggleFullScreen,
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.black54,
                                ),
                                icon: Icon(
                                  _fullScreen
                                      ? Icons.fullscreen_exit
                                      : Icons.fullscreen,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!_fullScreen)
                    _Controls(controller: controller, item: widget.item),
                ],
              ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.controller, required this.item});
  final VideoPlayerController controller;
  final StorageItem item;

  @override
  Widget build(BuildContext context) {
    final position = controller.value.position;
    final duration = controller.value.duration;
    return Container(
      color: const Color(0xFF111827),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
      child: Column(
        children: [
          VideoProgressIndicator(
            controller,
            allowScrubbing: true,
            colors: const VideoProgressColors(
              playedColor: Color(0xFF2563EB),
              bufferedColor: Color(0xFF475569),
              backgroundColor: Color(0xFF1E293B),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10),
          ),
          Row(
            children: [
              Text(
                '${_format(position)} / ${_format(duration)}',
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
              ),
              const Spacer(),
              IconButton(
                onPressed: () =>
                    controller.seekTo(position - const Duration(seconds: 10)),
                icon: const Icon(Icons.replay_10, color: Colors.white),
              ),
              IconButton.filled(
                onPressed: () => controller.value.isPlaying
                    ? controller.pause()
                    : controller.play(),
                icon: Icon(
                  controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
                  color: Colors.white,
                ),
              ),
              IconButton(
                onPressed: () =>
                    controller.seekTo(position + const Duration(seconds: 10)),
                icon: const Icon(Icons.forward_10, color: Colors.white),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => FileActions.open(context, item),
                icon: const Icon(Icons.open_in_new, color: Colors.white),
                tooltip: '系统播放器',
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _format(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}
