import 'storage_item.dart';

class DuplicateGroup {
  DuplicateGroup({required this.hash, required List<StorageItem> files})
    : files = List.of(files);

  final String hash;
  final List<StorageItem> files;

  int get bytes => files.first.bytes;
  int get count => files.length;
  int get wastedBytes => bytes * (count - 1);
  String get header =>
      '${formatBytes(bytes)} × $count 份 · 可节省 ${formatBytes(wastedBytes)}';
}
