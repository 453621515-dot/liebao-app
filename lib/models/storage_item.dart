import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:photo_manager/photo_manager.dart';

enum FileCategory { image, video, audio, document, other }

extension FileCategoryInfo on FileCategory {
  String get label => switch (this) {
    FileCategory.image => '图片',
    FileCategory.video => '视频',
    FileCategory.audio => '音频',
    FileCategory.document => '办公文档',
    FileCategory.other => '其他文件',
  };
}

abstract final class FileClassifier {
  static const Set<String> imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.bmp',
    '.webp',
    '.tif',
    '.tiff',
    '.ico',
    '.heic',
    '.heif',
    '.svg',
  };
  static const Set<String> videoExtensions = {
    '.mp4',
    '.avi',
    '.mkv',
    '.mov',
    '.wmv',
    '.flv',
    '.rmvb',
    '.rm',
    '.m2ts',
    '.mpg',
    '.mpeg',
    '.3gp',
    '.webm',
    '.vob',
    '.m4v',
  };
  static const Set<String> audioExtensions = {
    '.mp3',
    '.wav',
    '.flac',
    '.ape',
    '.aac',
    '.ogg',
    '.wma',
    '.m4a',
  };
  static const Set<String> documentExtensions = {
    '.doc',
    '.docx',
    '.xls',
    '.xlsx',
    '.ppt',
    '.pptx',
    '.pdf',
    '.txt',
    '.md',
    '.csv',
    '.rtf',
    '.wps',
    '.et',
    '.dps',
    '.odt',
    '.ods',
    '.odp',
    '.epub',
    '.mobi',
    '.chm',
  };

  static FileCategory classify(String name) {
    final extension = p.extension(name).toLowerCase();
    if (imageExtensions.contains(extension)) return FileCategory.image;
    if (videoExtensions.contains(extension)) return FileCategory.video;
    if (audioExtensions.contains(extension)) return FileCategory.audio;
    if (documentExtensions.contains(extension)) return FileCategory.document;
    return FileCategory.other;
  }
}

String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  double value = bytes.toDouble();
  int unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  if (unit == 0) return '$bytes B';
  final display = value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '$display ${units[unit]}';
}

class StorageItem {
  const StorageItem({
    required this.id,
    required this.name,
    required this.displayPath,
    required this.bytes,
    required this.modified,
    required this.category,
    this.asset,
    this.filePath,
  });

  final String id;
  final String name;
  final String displayPath;
  final int bytes;
  final DateTime modified;
  final FileCategory category;
  final AssetEntity? asset;
  final String? filePath;

  bool get isMedia => asset != null;

  factory StorageItem.fromAsset(AssetEntity asset, int bytes) {
    final name = (asset.title == null || asset.title!.trim().isEmpty)
        ? '${asset.id}.${_extensionForMime(asset.mimeType)}'
        : asset.title!;
    final relative = asset.relativePath ?? '';
    return StorageItem(
      id: asset.id,
      name: name,
      displayPath: relative.isEmpty ? name : p.join(relative, name),
      bytes: bytes,
      modified: asset.modifiedDateTime,
      category: switch (asset.type) {
        AssetType.image => FileCategory.image,
        AssetType.video => FileCategory.video,
        AssetType.audio => FileCategory.audio,
        _ => FileClassifier.classify(name),
      },
      asset: asset,
    );
  }

  factory StorageItem.fromFile(File file, int bytes, DateTime modified) {
    final name = p.basename(file.path);
    return StorageItem(
      id: file.path,
      name: name,
      displayPath: file.path,
      bytes: bytes,
      modified: modified,
      category: FileClassifier.classify(name),
      filePath: file.path,
    );
  }

  Future<File?> resolveOriginalFile() {
    if (filePath != null) return Future.value(File(filePath!));
    return asset?.originFile ?? Future.value(null);
  }

  static String _extensionForMime(String? mime) => switch (mime) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    'image/heic' => 'heic',
    'video/quicktime' => 'mov',
    'video/webm' => 'webm',
    'video/mp4' => 'mp4',
    String value when value.startsWith('audio/') => 'm4a',
    _ => 'jpg',
  };
}
