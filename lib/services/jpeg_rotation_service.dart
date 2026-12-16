import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:jpegtran_ffi/jpegtran_ffi.dart';
import 'package:path/path.dart' as p;
import 'package:photo_manager/photo_manager.dart';

import '../models/storage_item.dart';

class RotationSaveResult {
  const RotationSaveResult({required this.item, required this.savedCopy});
  final StorageItem item;
  final bool savedCopy;
}

abstract final class JpegRotationService {
  static bool supports(StorageItem item) {
    final extension = p.extension(item.name).toLowerCase();
    return extension == '.jpg' || extension == '.jpeg';
  }

  static Future<RotationSaveResult> rotateAndSave(
    StorageItem item,
    int angle,
  ) async {
    final normalized = ((angle % 360) + 360) % 360;
    if (normalized == 0) {
      return RotationSaveResult(item: item, savedCopy: false);
    }
    if (!supports(item)) throw const FormatException('仅 JPEG 图片支持无损旋转保存');

    final file = await item.resolveOriginalFile();
    if (file == null || !await file.exists()) {
      throw const FileSystemException('无法读取原始图片');
    }
    final source = await file.readAsBytes();
    final rotated = await compute(
      _rotateBytes,
      _RotationRequest(source, normalized),
    );

    if (Platform.isAndroid && await _tryWriteInPlace(file, rotated)) {
      return RotationSaveResult(
        item: StorageItem(
          id: item.id,
          name: item.name,
          displayPath: item.displayPath,
          bytes: rotated.length,
          modified: DateTime.now(),
          category: item.category,
          asset: item.asset,
          filePath: file.path,
        ),
        savedCopy: false,
      );
    }

    final extension = p.extension(item.name).toLowerCase();
    final base = p.basenameWithoutExtension(item.name);
    final newAsset = await PhotoManager.editor.saveImage(
      rotated,
      filename: '${base}_rotated$extension',
      title: item.name,
      relativePath: item.asset?.relativePath,
      creationDate: DateTime.now(),
    );
    return RotationSaveResult(
      item: StorageItem.fromAsset(newAsset, rotated.length),
      savedCopy: true,
    );
  }

  static Future<bool> _tryWriteInPlace(File file, Uint8List bytes) async {
    final temporary = File('${file.path}.cheetah-rotate.tmp');
    final backup = File('${file.path}.cheetah-rotate.bak');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      await file.rename(backup.path);
      await temporary.rename(file.path);
      if (await backup.exists()) await backup.delete();
      return true;
    } catch (_) {
      try {
        if (!await file.exists() && await backup.exists()) {
          await backup.rename(file.path);
        }
        if (await temporary.exists()) await temporary.delete();
        if (await backup.exists() && await file.exists()) await backup.delete();
      } catch (_) {
        // 保留可恢复的原图备份，返回 false 后改为保存旋转副本。
      }
      return false;
    }
  }

  static Uint8List _rotateBytes(_RotationRequest request) {
    final transformer = JpegTransformer(request.bytes);
    try {
      final info = transformer.getInfo();
      final perfect = switch (request.angle) {
        90 => info.height % info.mcuHeight == 0,
        180 =>
          info.width % info.mcuWidth == 0 && info.height % info.mcuHeight == 0,
        270 => info.width % info.mcuWidth == 0,
        _ => false,
      };
      if (!perfect) return rotateByExif(request.bytes, request.angle);
      return transformer.transform(
        JpegRotation(
          angle: request.angle,
          options: const JpegOptions(trimIfLossy: false, failIfLossy: true),
        ),
      );
    } finally {
      transformer.dispose();
    }
  }

  /// 无法完美移动边缘 MCU 时，仅修改方向元数据，不重编码也不裁剪像素。
  @visibleForTesting
  static Uint8List rotateByExif(Uint8List source, int angle) {
    final normalized = ((angle % 360) + 360) % 360;
    if (normalized != 90 && normalized != 180 && normalized != 270) {
      throw ArgumentError.value(angle, 'angle', '仅支持 90、180、270 度旋转');
    }
    if (source.length < 4 || source[0] != 0xFF || source[1] != 0xD8) {
      throw const FormatException('不是有效的 JPEG 图片');
    }

    var offset = 2;
    while (offset + 4 <= source.length) {
      if (source[offset] != 0xFF) {
        throw const FormatException('JPEG 段结构损坏');
      }
      final marker = source[offset + 1];
      if (marker == 0xDA || marker == 0xD9) break;
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
        offset += 2;
        continue;
      }
      final length = (source[offset + 2] << 8) | source[offset + 3];
      final segmentEnd = offset + 2 + length;
      if (length < 2 || segmentEnd > source.length) {
        throw const FormatException('JPEG 段长度无效');
      }
      if (marker == 0xE1 &&
          length >= 14 &&
          source[offset + 4] == 0x45 &&
          source[offset + 5] == 0x78 &&
          source[offset + 6] == 0x69 &&
          source[offset + 7] == 0x66 &&
          source[offset + 8] == 0 &&
          source[offset + 9] == 0) {
        return _updateExifSegment(source, offset, segmentEnd, normalized);
      }
      offset = segmentEnd;
    }
    return _insertExifSegment(source, normalized);
  }

  static Uint8List _updateExifSegment(
    Uint8List source,
    int segmentStart,
    int segmentEnd,
    int angle,
  ) {
    final tiffStart = segmentStart + 10;
    if (tiffStart + 8 > segmentEnd) {
      throw const FormatException('EXIF 头不完整');
    }
    final byteOrder = (source[tiffStart] << 8) | source[tiffStart + 1];
    final endian = switch (byteOrder) {
      0x4949 => Endian.little,
      0x4D4D => Endian.big,
      _ => throw const FormatException('EXIF 字节序无效'),
    };
    final data = ByteData.sublistView(source);
    if (data.getUint16(tiffStart + 2, endian) != 42) {
      throw const FormatException('EXIF TIFF 头无效');
    }
    final ifdStart = tiffStart + data.getUint32(tiffStart + 4, endian);
    if (ifdStart + 2 > segmentEnd) {
      throw const FormatException('EXIF IFD 位置无效');
    }
    final count = data.getUint16(ifdStart, endian);
    final entriesEnd = ifdStart + 2 + count * 12;
    if (entriesEnd + 4 > segmentEnd) {
      throw const FormatException('EXIF IFD 内容不完整');
    }

    var currentOrientation = 1;
    var orientationEntry = -1;
    for (var index = 0; index < count; index++) {
      final entry = ifdStart + 2 + index * 12;
      if (data.getUint16(entry, endian) != 0x0112) continue;
      orientationEntry = entry;
      if (data.getUint16(entry + 2, endian) == 3 &&
          data.getUint32(entry + 4, endian) == 1) {
        final value = data.getUint16(entry + 8, endian);
        if (value >= 1 && value <= 8) currentOrientation = value;
      }
      break;
    }
    final orientation = _nextOrientation(currentOrientation, angle);
    if (orientationEntry >= 0) {
      final result = Uint8List.fromList(source);
      _writeOrientationEntry(result, orientationEntry, orientation, endian);
      return result;
    }

    final entries = <List<int>>[
      for (var index = 0; index < count; index++)
        source.sublist(ifdStart + 2 + index * 12, ifdStart + 14 + index * 12),
      _orientationEntry(orientation, endian),
    ];
    entries.sort((a, b) {
      final aTag = ByteData.sublistView(Uint8List.fromList(a))
          .getUint16(0, endian);
      final bTag = ByteData.sublistView(Uint8List.fromList(b))
          .getUint16(0, endian);
      return aTag.compareTo(bTag);
    });
    final newCount = ByteData(2)..setUint16(0, count + 1, endian);
    final newIfd = BytesBuilder(copy: false)
      ..add(newCount.buffer.asUint8List());
    for (final entry in entries) {
      newIfd.add(entry);
    }
    newIfd.add(source.sublist(entriesEnd, entriesEnd + 4));
    final newIfdBytes = newIfd.takeBytes();
    final newSegmentLength = segmentEnd - segmentStart - 2 + newIfdBytes.length;
    if (newSegmentLength > 0xFFFF) {
      throw const FormatException('EXIF 段过大，无法写入方向信息');
    }

    final result = BytesBuilder(copy: false)
      ..add(source.sublist(0, segmentEnd))
      ..add(newIfdBytes)
      ..add(source.sublist(segmentEnd));
    final bytes = result.takeBytes();
    final output = ByteData.sublistView(bytes);
    output.setUint16(segmentStart + 2, newSegmentLength, Endian.big);
    output.setUint32(tiffStart + 4, segmentEnd - tiffStart, endian);
    return bytes;
  }

  static Uint8List _insertExifSegment(Uint8List source, int angle) {
    final orientation = _nextOrientation(1, angle);
    final tiff = ByteData(26)
      ..setUint8(0, 0x4D)
      ..setUint8(1, 0x4D)
      ..setUint16(2, 42, Endian.big)
      ..setUint32(4, 8, Endian.big)
      ..setUint16(8, 1, Endian.big)
      ..setUint32(22, 0, Endian.big);
    final tiffBytes = tiff.buffer.asUint8List();
    _writeOrientationEntry(tiffBytes, 10, orientation, Endian.big);
    final payloadBuilder = BytesBuilder(copy: false)
      ..add(const [0x45, 0x78, 0x69, 0x66, 0, 0])
      ..add(tiffBytes);
    final payload = payloadBuilder.takeBytes();
    final segmentLength = payload.length + 2;
    final result = BytesBuilder(copy: false)
      ..add(source.sublist(0, 2))
      ..add([0xFF, 0xE1, (segmentLength >> 8) & 0xFF, segmentLength & 0xFF])
      ..add(payload)
      ..add(source.sublist(2));
    return result.takeBytes();
  }

  static Uint8List _orientationEntry(int orientation, Endian endian) {
    final entry = Uint8List(12);
    _writeOrientationEntry(entry, 0, orientation, endian);
    return entry;
  }

  static void _writeOrientationEntry(
    Uint8List target,
    int offset,
    int orientation,
    Endian endian,
  ) {
    final data = ByteData.sublistView(target);
    data.setUint16(offset, 0x0112, endian);
    data.setUint16(offset + 2, 3, endian);
    data.setUint32(offset + 4, 1, endian);
    data.setUint16(offset + 8, orientation, endian);
    data.setUint16(offset + 10, 0, endian);
  }

  static int _nextOrientation(int current, int angle) {
    const clockwise = {1: 6, 2: 7, 3: 8, 4: 5, 5: 2, 6: 3, 7: 4, 8: 1};
    var result = current;
    for (var step = 0; step < angle ~/ 90; step++) {
      result = clockwise[result]!;
    }
    return result;
  }
}

class _RotationRequest {
  const _RotationRequest(this.bytes, this.angle);
  final Uint8List bytes;
  final int angle;
}
