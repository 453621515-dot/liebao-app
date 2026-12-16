import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/settings_store.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.settings});
  final SettingsStore settings;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
        children: [
          const PageHeader(title: '设置', subtitle: '个性化你的看图体验，改动即时生效并自动保存'),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '图片查看 · 手势操作',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 5),
                const Text(
                  '默认启用全部手势，无需切换模式',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryText,
                  ),
                ),
                const SizedBox(height: 14),
                _GestureOption(
                  title: '左右翻页与图片缩放',
                  subtitle: '左右滑动翻页，双指缩放，放大后单指拖动平移',
                  icon: Icons.swipe,
                  selected: true,
                  onTap: () =>
                      settings.setGestureMode(ImageGestureMode.swipeNavigate),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '图片查看 · 自动播放',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 5),
                const Text(
                  '普通浏览和全屏浏览都按此间隔自动切换到下一张',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryText,
                  ),
                ),
                const SizedBox(height: 12),
                _AutoPlaySecondsField(settings: settings),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '图片查看 · 触屏操作',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 12),
                _GestureHelp(
                  icon: Icons.pinch,
                  text: '双指缩放，缩小到 100% 以下松手会自动回到 100%',
                ),
                _GestureHelp(icon: Icons.swipe, text: '正常比例左右滑动翻页'),
                _GestureHelp(
                  icon: Icons.pan_tool_outlined,
                  text: '放大后单指拖动平移图片',
                ),
                _GestureHelp(
                  icon: Icons.rotate_90_degrees_cw,
                  text: '旋转预览，点击保存无损写回',
                ),
                _GestureHelp(icon: Icons.fullscreen, text: '全屏浏览，轻点图片显示或隐藏工具栏'),
                _GestureHelp(
                  icon: Icons.play_circle_outline,
                  text: '自动播放按设置秒数循环切换，全屏同样生效',
                ),
                _GestureHelp(
                  icon: Icons.delete_outline,
                  text: '删除前统一确认，媒体进入系统回收站',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _AutoUpdateCard(),
          const SizedBox(height: 14),
          SectionCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.shield_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    Platform.isIOS
                        ? 'iOS 应用受系统沙盒保护，大文件与重复文件扫描覆盖相册中的图片和视频；删除后可在“最近删除”恢复。'
                        : 'Android 支持全部存储与相册扫描。全部存储需要系统“所有文件访问”权限；媒体删除优先进入系统回收站。',
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.55,
                      color: AppColors.secondaryText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const AuthorFooter(),
        ],
      ),
    );
  }
}

class _GestureOption extends StatelessWidget {
  const _GestureOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: selected ? AppColors.primary : AppColors.secondaryText,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.secondaryText,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? AppColors.primary : AppColors.secondaryText,
            ),
          ],
        ),
      ),
    );
  }
}

class _AutoPlaySecondsField extends StatefulWidget {
  const _AutoPlaySecondsField({required this.settings});
  final SettingsStore settings;

  @override
  State<_AutoPlaySecondsField> createState() => _AutoPlaySecondsFieldState();
}

class _AutoPlaySecondsFieldState extends State<_AutoPlaySecondsField> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.settings.autoPlaySeconds}',
  );
  String? _error;

  void _submit() {
    final seconds = int.tryParse(_controller.text.trim());
    if (seconds == null || seconds < 1 || seconds > 60) {
      setState(() => _error = '请输入 1 - 60 之间的整数秒数');
      return;
    }
    setState(() => _error = null);
    widget.settings.setAutoPlaySeconds(seconds);
    _controller.text = '$seconds';
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 130,
              child: TextField(
                controller: _controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: '3',
                  suffixText: '秒',
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                ),
                onSubmitted: (_) => _submit(),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(onPressed: _submit, child: const Text('保存')),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626)),
            ),
          ),
      ],
    );
  }
}

class _GestureHelp extends StatelessWidget {
  const _GestureHelp({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Icon(icon, size: 21, color: AppColors.primary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.secondaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AutoUpdateCard extends StatelessWidget {
  const _AutoUpdateCard();

  Future<void> _onPressed(BuildContext context) async {
    final service = UpdateService.instance;
    if (!service.hasUpdate) {
      await service.check();
      return;
    }
    final error = await service.downloadAndInstall();
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: UpdateService.instance,
      builder: (context, _) {
        final service = UpdateService.instance;
        return SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '自动更新',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 5),
              const Text(
                '每次启动自动检查官网版本，官网版本更高时按钮旁的红点点亮，点击即可下载并安装最新版本',
                style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          service.status,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          service.currentVersionText,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      FilledButton(
                        onPressed: service.downloading
                            ? null
                            : () => _onPressed(context),
                        child: Text(service.downloading ? '下载中…' : '自动更新'),
                      ),
                      if (service.hasUpdate)
                        Positioned(
                          right: -2,
                          top: -2,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
