import 'dart:typed_data';

import 'package:cheetah/services/jpeg_rotation_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('无 EXIF 的 JPEG 通过方向元数据完成四次 90 度旋转', () {
    final source = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);

    final once = JpegRotationService.rotateByExif(source, 90);
    final twice = JpegRotationService.rotateByExif(once, 90);
    final threeTimes = JpegRotationService.rotateByExif(twice, 90);
    final fourTimes = JpegRotationService.rotateByExif(threeTimes, 90);

    expect(_readOrientation(once), 6);
    expect(_readOrientation(twice), 3);
    expect(_readOrientation(threeTimes), 8);
    expect(_readOrientation(fourTimes), 1);
    expect(fourTimes.length, once.length);
    expect(fourTimes.sublist(fourTimes.length - 2), [0xFF, 0xD9]);
  });

  test('已有 EXIF 但没有方向字段时保留原段并追加方向 IFD', () {
    final tiff = ByteData(14)
      ..setUint8(0, 0x4D)
      ..setUint8(1, 0x4D)
      ..setUint16(2, 42, Endian.big)
      ..setUint32(4, 8, Endian.big)
      ..setUint16(8, 0, Endian.big)
      ..setUint32(10, 0, Endian.big);
    final sourceBuilder = BytesBuilder(copy: false)
      ..add([0xFF, 0xD8, 0xFF, 0xE1, 0, 22])
      ..add(const [0x45, 0x78, 0x69, 0x66, 0, 0])
      ..add(tiff.buffer.asUint8List())
      ..add([0xFF, 0xD9]);
    final source = sourceBuilder.takeBytes();

    final rotated = JpegRotationService.rotateByExif(source, 270);

    expect(_readOrientation(rotated), 8);
    expect(rotated.length, source.length + 18);
    expect(rotated.sublist(rotated.length - 2), [0xFF, 0xD9]);
  });
}

int _readOrientation(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  var offset = 2;
  while (offset + 4 <= bytes.length) {
    final marker = bytes[offset + 1];
    if (marker == 0xDA || marker == 0xD9) break;
    final segmentEnd = offset + 2 + data.getUint16(offset + 2, Endian.big);
    if (marker == 0xE1 && bytes[offset + 4] == 0x45) {
      final tiff = offset + 10;
      final endian = bytes[tiff] == 0x49 ? Endian.little : Endian.big;
      final ifd = tiff + data.getUint32(tiff + 4, endian);
      final count = data.getUint16(ifd, endian);
      for (var index = 0; index < count; index++) {
        final entry = ifd + 2 + index * 12;
        if (data.getUint16(entry, endian) == 0x0112) {
          return data.getUint16(entry + 8, endian);
        }
      }
    }
    offset = segmentEnd;
  }
  throw StateError('未找到 EXIF 方向字段');
}
