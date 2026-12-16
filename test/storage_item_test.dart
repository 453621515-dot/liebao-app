import 'package:cheetah/models/storage_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('文件大小按 1024 进位并正确显示 B/KB/MB/GB', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(1023), '1023 B');
    expect(formatBytes(1024), '1 KB');
    expect(formatBytes(59463), '58.07 KB');
    expect(formatBytes(127037), '124.06 KB');
    expect(formatBytes(1024 * 1024), '1 MB');
    expect(formatBytes(1024 * 1024 * 1024), '1 GB');
  });
}
