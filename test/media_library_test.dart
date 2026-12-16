import 'package:cheetah/services/media_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';

class _CapturingPhotoManagerPlugin extends PhotoManagerPlugin {
  PMFilter? capturedFilter;

  @override
  Future<List<AssetPathEntity>> getAssetPathList({
    bool hasAll = true,
    bool onlyAll = false,
    RequestType type = RequestType.common,
    PMFilter? filterOption,
    PMPathFilter pathFilterOption = const PMPathFilter(),
  }) async {
    capturedFilter = filterOption;
    return <AssetPathEntity>[];
  }
}

void main() {
  test('相册查询始终携带排序字段，避免生成 ORDER BY LIMIT', () async {
    final originalPlugin = PhotoManager.plugin;
    final plugin = _CapturingPhotoManagerPlugin();
    PhotoManager.withPlugin(plugin);
    addTearDown(() => PhotoManager.withPlugin(originalPlugin));

    await MediaLibrary.instance.loadAlbums(RequestType.common);

    final filter = plugin.capturedFilter;
    expect(filter, isA<FilterOptionGroup>());
    final orders = (filter! as FilterOptionGroup).orders;
    expect(orders, hasLength(1));
    expect(orders.single.type, OrderOptionType.createDate);
    expect(orders.single.asc, isFalse);
  });
}
