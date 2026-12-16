import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:photo_manager/photo_manager.dart';

class ThumbnailHandle {
  ThumbnailHandle._(this.token);

  final PMCancelToken token;
  final Completer<Uint8List?> completer = Completer<Uint8List?>();
  bool cancelled = false;

  Future<Uint8List?> get future => completer.future;
}

class _ThumbnailWork {
  _ThumbnailWork(this.handle, this.loader);
  final ThumbnailHandle handle;
  final Future<Uint8List?> Function(PMCancelToken token) loader;
}

class ThumbnailQueue {
  ThumbnailQueue._();
  static final ThumbnailQueue instance = ThumbnailQueue._();

  static const int _maxConcurrent = 4;
  final Queue<_ThumbnailWork> _waiting = Queue<_ThumbnailWork>();
  int _active = 0;

  ThumbnailHandle schedule(
    Future<Uint8List?> Function(PMCancelToken token) loader, {
    String? debugLabel,
  }) {
    final handle = ThumbnailHandle._(PMCancelToken(debugLabel: debugLabel));
    _waiting.add(_ThumbnailWork(handle, loader));
    _pump();
    return handle;
  }

  void cancel(ThumbnailHandle handle) {
    if (handle.cancelled || handle.completer.isCompleted) return;
    handle.cancelled = true;
    handle.completer.complete(null);
    handle.token.cancelRequest().catchError((_) {});
    _waiting.removeWhere((work) => identical(work.handle, handle));
  }

  void _pump() {
    while (_active < _maxConcurrent && _waiting.isNotEmpty) {
      final work = _waiting.removeFirst();
      if (work.handle.cancelled) continue;
      _active++;
      _run(work);
    }
  }

  Future<void> _run(_ThumbnailWork work) async {
    try {
      final data = await work.loader(work.handle.token);
      if (!work.handle.cancelled && !work.handle.completer.isCompleted) {
        work.handle.completer.complete(data);
      }
    } catch (_) {
      if (!work.handle.cancelled && !work.handle.completer.isCompleted) {
        work.handle.completer.complete(null);
      }
    } finally {
      _active--;
      _pump();
    }
  }
}
