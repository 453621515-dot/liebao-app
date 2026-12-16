import 'dart:io';

import 'package:cheetah/models/storage_item.dart';
import 'package:cheetah/services/duplicate_finder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('重复查找使用全量 MD5 排除头部相同的文件', () async {
    final directory = await Directory.systemTemp.createTemp(
      'cheetah-duplicates-test',
    );
    try {
      final a = await _write(directory, 'a.bin', [1, 2, 3, 4]);
      final b = await _write(directory, 'b.bin', [1, 2, 3, 4]);
      final c = await _write(directory, 'c.bin', [4, 3, 2, 1]);
      final prefix = List<int>.filled(1024 * 1024, 7);
      final d = await _write(directory, 'd.bin', [...prefix, 1]);
      final e = await _write(directory, 'e.bin', [...prefix, 2]);

      final groups = await DuplicateFinder.find([a, b, c, d, e]);

      expect(groups, hasLength(1));
      expect(groups.single.count, 2);
      expect(
        groups.single.files.map((file) => file.name),
        containsAll(['a.bin', 'b.bin']),
      );
    } finally {
      await directory.delete(recursive: true);
    }
  });
}

Future<StorageItem> _write(
  Directory directory,
  String name,
  List<int> bytes,
) async {
  final file = File('${directory.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(bytes, flush: true);
  return StorageItem.fromFile(file, bytes.length, DateTime.now());
}
