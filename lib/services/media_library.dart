import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/storage_item.dart';

class ScanProgressInfo {
  const ScanProgressInfo({
    required this.checked,
    required this.found,
    required this.currentPath,
    this.total = 0,
  });

  final int checked;
  final int found;
  final int total;
  final String currentPath;
}

class ScanResult {
  const ScanResult({required this.items, required this.cancelled});
  final List<StorageItem> items;
  final bool cancelled;
}

class DeleteResult {
  const DeleteResult(this.success, this.movedToTrash, [this.error]);
  final bool success;
  final bool movedToTrash;
  final String? error;
}

typedef ScanProgressCallback = void Function(ScanProgressInfo progress);
typedef ScanCancelledCheck = bool Function();

class MediaLibrary {
  MediaLibrary._();
  static final MediaLibrary instance = MediaLibrary._();

  int _androidSdk = 0;
  int get androidSdk => _androidSdk;
  bool get supportsFullStorage => Platform.isAndroid;
  bool get usesSystemTrash => Platform.isIOS || _androidSdk >= 30;

  Future<void> initialize() async {
    if (!Platform.isAndroid || _androidSdk != 0) return;
    final info = await DeviceInfoPlugin().androidInfo;
    _androidSdk = info.version.sdkInt;
  }

  Future<bool> requestMediaAccess({bool includeAudio = false}) async {
    final state = await PhotoManager.requestPermissionExtend();
    if (!state.hasAccess) return false;
    if (Platform.isAndroid && includeAudio && _androidSdk >= 33) {
      final status = await Permission.audio.status;
      if (!status.isGranted) {
        return (await Permission.audio.request()).isGranted;
      }
    }
    return true;
  }

  Future<bool> requestFullStorageAccess() async {
    if (!Platform.isAndroid) return false;
    await initialize();
    if (_androidSdk >= 30) {
      final current = await Permission.manageExternalStorage.status;
      if (current.isGranted) return true;
      return (await Permission.manageExternalStorage.request()).isGranted;
    }
    final current = await Permission.storage.status;
    if (current.isGranted) return true;
    return (await Permission.storage.request()).isGranted;
  }

  Future<List<AssetPathEntity>> loadAlbums(RequestType type) {
    return PhotoManager.getAssetPathList(
      type: type,
      hasAll: true,
      filterOption: FilterOptionGroup(
        orders: const [OrderOption(type: OrderOptionType.createDate)],
      ),
    );
  }

  Future<ScanResult> scanMedia({
    required RequestType type,
    required int minBytes,
    String? albumId,
    Set<FileCategory>? categories,
    bool includeHidden = false,
    ScanProgressCallback? onProgress,
    ScanCancelledCheck? isCancelled,
  }) async {
    final paths = await loadAlbums(type);
    if (paths.isEmpty) return const ScanResult(items: [], cancelled: false);

    AssetPathEntity? target;
    for (final path in paths) {
      if (albumId == null ? path.isAll : path.id == albumId) {
        target = path;
        break;
      }
    }
    target ??= paths.firstWhere(
      (path) => path.isAll,
      orElse: () => paths.first,
    );

    final total = await target.assetCountAsync;
    const pageSize = 80;
    final items = <StorageItem>[];
    int checked = 0;
    bool cancelled = false;

    outer:
    for (int page = 0; page * pageSize < total; page++) {
      final assets = await target.getAssetListPaged(page: page, size: pageSize);
      if (assets.isEmpty) break;
      for (final asset in assets) {
        if (isCancelled?.call() ?? false) {
          cancelled = true;
          break outer;
        }
        checked++;
        try {
          final name = asset.title ?? '';
          final relative = asset.relativePath ?? '';
          if (!includeHidden && _isHidden(name, relative)) continue;
          final bytes = await _actualAssetSize(asset);
          final item = StorageItem.fromAsset(asset, bytes);
          if (bytes >= minBytes &&
              (categories == null || categories.contains(item.category))) {
            items.add(item);
          }
        } catch (_) {
          // 单个资源可能正被系统删除或无法读取，继续扫描其他资源。
        }
        if (checked % 5 == 0 || checked == total) {
          onProgress?.call(
            ScanProgressInfo(
              checked: checked,
              found: items.length,
              total: total,
              currentPath: asset.relativePath ?? asset.title ?? '',
            ),
          );
        }
      }
    }

    onProgress?.call(
      ScanProgressInfo(
        checked: checked,
        found: items.length,
        total: total,
        currentPath: '',
      ),
    );
    return ScanResult(items: items, cancelled: cancelled);
  }

  Future<ScanResult> scanFileSystem({
    required int minBytes,
    required Set<FileCategory> categories,
    required bool includeHidden,
    ScanProgressCallback? onProgress,
    ScanCancelledCheck? isCancelled,
  }) async {
    if (!Platform.isAndroid) {
      return const ScanResult(items: [], cancelled: false);
    }
    final root = Directory('/storage/emulated/0');
    if (!root.existsSync()) {
      throw const FileSystemException('无法访问设备共享存储');
    }

    final directories = <Directory>[root];
    final items = <StorageItem>[];
    int checked = 0;
    bool cancelled = false;

    while (directories.isNotEmpty) {
      if (isCancelled?.call() ?? false) {
        cancelled = true;
        break;
      }
      final directory = directories.removeLast();
      try {
        await for (final entity in directory.list(followLinks: false)) {
          if (isCancelled?.call() ?? false) {
            cancelled = true;
            break;
          }
          final basename = p.basename(entity.path);
          if (!includeHidden && basename.startsWith('.')) continue;
          if (entity is Directory) {
            directories.add(entity);
            continue;
          }
          if (entity is! File) continue;
          checked++;
          try {
            final stat = await entity.stat();
            if (stat.size >= minBytes) {
              final item = StorageItem.fromFile(
                entity,
                stat.size,
                stat.modified,
              );
              if (categories.contains(item.category)) {
                items.add(item);
              }
            }
          } catch (_) {
            // 忽略无权限或已被移动的文件。
          }
          if (checked % 25 == 0) {
            onProgress?.call(
              ScanProgressInfo(
                checked: checked,
                found: items.length,
                currentPath: entity.path,
              ),
            );
          }
        }
      } catch (_) {
        // Android/data 等目录可能受系统限制，跳过并继续其他目录。
      }
      if (cancelled) break;
    }

    onProgress?.call(
      ScanProgressInfo(checked: checked, found: items.length, currentPath: ''),
    );
    return ScanResult(items: items, cancelled: cancelled);
  }

  Future<DeleteResult> delete(StorageItem item) async {
    try {
      final filePath = item.filePath;
      if (filePath != null) {
        await File(filePath).delete();
        return const DeleteResult(true, false);
      }
      final asset = item.asset;
      if (asset == null) return const DeleteResult(false, false, '文件信息不可用');

      if (Platform.isAndroid && _androidSdk >= 30) {
        final deleted = await PhotoManager.editor.android.moveToTrash([asset]);
        return DeleteResult(deleted.contains(item.id), true);
      }
      final deleted = await PhotoManager.editor.deleteWithIds([item.id]);
      return DeleteResult(deleted.contains(item.id), Platform.isIOS);
    } catch (error) {
      return DeleteResult(false, false, error.toString());
    }
  }

  static Future<int> _actualAssetSize(AssetEntity asset) async {
    if (Platform.isAndroid) {
      try {
        final file = await asset.originFile;
        if (file != null && await file.exists()) return await file.length();
      } catch (_) {
        // 文件路径暂时不可用时，回退到系统媒体库记录的大小。
      }
    }
    return asset.fileSize;
  }

  static bool _isHidden(String name, String path) {
    if (name.startsWith('.')) return true;
    return path.split(RegExp(r'[\\/]')).any((part) => part.startsWith('.'));
  }
}
