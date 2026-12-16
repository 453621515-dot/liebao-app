import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../models/storage_item.dart';
import '../theme/app_theme.dart';
import 'media_library.dart';

abstract final class FileActions {
  static Future<bool> open(BuildContext context, StorageItem item) async {
    try {
      final file = await item.resolveOriginalFile();
      if (!context.mounted) return false;
      if (file == null || !file.existsSync()) {
        _message(context, '无法读取文件：${item.name}');
        return false;
      }
      final result = await OpenFilex.open(file.path);
      if (!context.mounted) return false;
      if (result.type != ResultType.done) {
        _message(
          context,
          result.message.isEmpty ? '没有找到可打开此文件的应用' : result.message,
        );
        return false;
      }
      return true;
    } catch (error) {
      if (!context.mounted) return false;
      _message(context, '打开失败：$error');
      return false;
    }
  }

  static Future<bool> searchOnBaidu(StorageItem item) async {
    final uri = Uri.https('www.baidu.com', '/s', {'wd': item.name});
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<bool> share(BuildContext context, StorageItem item) async {
    try {
      final file = await item.resolveOriginalFile();
      if (!context.mounted) return false;
      if (file == null || !file.existsSync()) {
        _message(context, '无法读取文件：${item.name}');
        return false;
      }
      final renderObject = context.findRenderObject();
      final box = renderObject is RenderBox && renderObject.hasSize
          ? renderObject
          : null;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: item.name,
          sharePositionOrigin: origin,
        ),
      );
      return true;
    } catch (error) {
      if (!context.mounted) return false;
      _message(context, '分享失败：$error');
      return false;
    }
  }

  static Future<void> showLocation(BuildContext context, StorageItem item) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text('文件位置', style: Theme.of(sheetContext).textTheme.bodySmall),
              const SizedBox(height: 4),
              SelectableText(item.displayPath),
              const SizedBox(height: 8),
              Text(
                item.isMedia
                    ? '系统相册不提供逐项定位接口，可打开或分享此文件。'
                    : '可打开文件，或通过系统分享面板发送到其他应用。',
                style: const TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => open(sheetContext, item),
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('打开'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => share(sheetContext, item),
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('分享'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<DeleteResult?> deleteWithConfirmation(
    BuildContext context,
    StorageItem item,
  ) async {
    final library = MediaLibrary.instance;
    final destination = !item.isMedia
        ? '文件将被永久删除。'
        : item.isMedia && library.usesSystemTrash
        ? '文件将移入系统回收站或“最近删除”。'
        : '文件将被永久删除。';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认删除'),
        content: SingleChildScrollView(
          child: Text(
            '${AppConstants.deleteWarning}\n\n${item.name}\n${item.displayPath}\n\n$destination',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return null;

    final result = await library.delete(item);
    if (!context.mounted) return result;
    if (!result.success) {
      _message(
        context,
        result.error?.isNotEmpty == true
            ? '删除失败：${result.error}'
            : '已取消或系统未允许删除',
      );
    }
    return result;
  }

  static void _message(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
