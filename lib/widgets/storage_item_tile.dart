import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/storage_item.dart';
import '../services/file_actions.dart';
import '../theme/app_theme.dart';

class StorageItemTile extends StatelessWidget {
  const StorageItemTile({
    super.key,
    required this.item,
    required this.onDeleted,
  });

  final StorageItem item;
  final ValueChanged<StorageItem> onDeleted;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 13, 8, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _categoryIcon(item.category),
                color: AppColors.primary,
                size: 21,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatBytes(item.bytes),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            '${item.category.label} · ${DateFormat('yyyy-MM-dd HH:mm').format(item.modified.toLocal())}',
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.displayPath,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _ActionButton(
                  label: '定位',
                  icon: Icons.folder_outlined,
                  onPressed: () => FileActions.showLocation(context, item),
                ),
                _ActionButton(
                  label: '打开',
                  icon: Icons.open_in_new,
                  onPressed: () => FileActions.open(context, item),
                ),
                _ActionButton(
                  label: '查询',
                  icon: Icons.travel_explore,
                  onPressed: () => FileActions.searchOnBaidu(item),
                ),
                _ActionButton(
                  label: '删除',
                  icon: Icons.delete_outline,
                  color: AppColors.danger,
                  onPressed: () async {
                    final result = await FileActions.deleteWithConfirmation(
                      context,
                      item,
                    );
                    if (result?.success == true) onDeleted(item);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static IconData _categoryIcon(FileCategory category) => switch (category) {
    FileCategory.image => Icons.image_outlined,
    FileCategory.video => Icons.video_library_outlined,
    FileCategory.audio => Icons.audio_file_outlined,
    FileCategory.document => Icons.description_outlined,
    FileCategory.other => Icons.insert_drive_file_outlined,
  };
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.color = AppColors.primary,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
