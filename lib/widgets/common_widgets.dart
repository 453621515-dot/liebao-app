import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../theme/app_theme.dart';

class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppColors.secondaryText,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
      ),
    );
  }
}

class ScanStatus extends StatelessWidget {
  const ScanStatus({
    super.key,
    required this.text,
    this.currentPath = '',
    this.scanning = false,
  });
  final String text;
  final String currentPath;
  final bool scanning;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (scanning) ...[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(fontSize: 13, color: AppColors.text),
                ),
              ),
            ],
          ),
          if (currentPath.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                currentPath,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.secondaryText,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 46, horizontal: 24),
        child: Column(
          children: [
            Icon(icon, size: 46, color: const Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.secondaryText),
            ),
          ],
        ),
      ),
    );
  }
}

class ScanButtons extends StatelessWidget {
  const ScanButtons({
    super.key,
    required this.scanning,
    required this.onScan,
    required this.onCancel,
    required this.scanLabel,
  });
  final bool scanning;
  final VoidCallback onScan;
  final VoidCallback onCancel;
  final String scanLabel;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: scanning ? null : onScan,
          icon: const Icon(Icons.search, size: 19),
          label: Text(scanLabel),
        ),
        OutlinedButton.icon(
          onPressed: scanning ? onCancel : null,
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
          icon: const Icon(Icons.close, size: 19),
          label: const Text('取消'),
        ),
      ],
    );
  }
}

class AuthorFooter extends StatelessWidget {
  const AuthorFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return const SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Image(
                width: 34,
                height: 34,
                image: AssetImage('assets/images/cheetah_logo.png'),
              ),
              SizedBox(width: 10),
              Text(
                '猎豹管家',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              SizedBox(width: 8),
              Text(
                AppConstants.version,
                style: TextStyle(color: AppColors.secondaryText),
              ),
            ],
          ),
          Divider(height: 26),
          Text(
            AppConstants.author,
            style: TextStyle(fontSize: 13, color: AppColors.secondaryText),
          ),
          SizedBox(height: 6),
          Text(
            AppConstants.cooperation,
            style: TextStyle(fontSize: 13, color: AppColors.secondaryText),
          ),
          SizedBox(height: 6),
          Text(
            AppConstants.email,
            style: TextStyle(fontSize: 13, color: AppColors.secondaryText),
          ),
        ],
      ),
    );
  }
}
