import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../services/settings_store.dart';
import 'duplicates_page.dart';
import 'large_files_page.dart';
import 'media_gallery_page.dart';
import 'settings_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.settings});
  final SettingsStore settings;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  static const _titles = ['大文件扫描', '重复文件', '图片管理器', '视频查看器', '设置'];

  @override
  Widget build(BuildContext context) {
    final pages = [
      const LargeFilesPage(),
      const DuplicatesPage(),
      MediaGalleryPage(isVideo: false, settings: widget.settings),
      MediaGalleryPage(isVideo: true, settings: widget.settings),
      SettingsPage(settings: widget.settings),
    ];
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 74,
        titleSpacing: 14,
        title: Row(
          children: [
            Image.asset(
              'assets/images/cheetah_logo.png',
              width: 38,
              height: 38,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    '猎豹管家',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                  Text(
                    'CHEETAH · ${_titles[_index]}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9,
                      color: Color(0xFF94A3B8),
                      letterSpacing: 0.7,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const _AdBanner(),
          ],
        ),
      ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.folder_open), label: '大文件'),
          NavigationDestination(
            icon: Icon(Icons.copy_all_outlined),
            label: '重复',
          ),
          NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            label: '图片',
          ),
          NavigationDestination(
            icon: Icon(Icons.video_library_outlined),
            label: '视频',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: '设置',
          ),
        ],
      ),
    );
  }
}

class _AdBanner extends StatefulWidget {
  const _AdBanner();

  @override
  State<_AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<_AdBanner> {
  String? _imageUrl;
  String? _linkUrl;

  @override
  void initState() {
    super.initState();
    _loadRemoteBanner();
  }

  /// 优先读取官网广告接口，网络异常时回退到内置横幅图，保证离线可用。
  Future<void> _loadRemoteBanner() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client.getUrl(Uri.parse(AppConstants.bannerApiUrl));
      final response = await request.close();
      if (response.statusCode != 200) {
        return;
      }
      final body = await response.transform(utf8.decoder).join();
      final data = jsonDecode(body);
      if (data is! Map) {
        return;
      }
      final rawImage = (data['imageUrl'] ?? '').toString().trim();
      if (rawImage.isEmpty) {
        return;
      }
      final rawLink = (data['linkUrl'] ?? '').toString().trim();
      if (!mounted) {
        return;
      }
      setState(() {
        _imageUrl = rawImage.startsWith('http')
            ? rawImage
            : '${AppConstants.siteUrl}$rawImage';
        _linkUrl = rawLink.isEmpty ? null : rawLink;
      });
    } catch (_) {
      // 网络不可用时继续显示本地横幅，不打扰用户。
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _openLink() async {
    await launchUrl(
      Uri.parse(_linkUrl ?? AppConstants.siteUrl),
      mode: LaunchMode.externalApplication,
    );
  }

  Widget _localBanner(double width, double height) {
    return Image.asset(
      'assets/images/banner_liebao.png',
      width: width,
      height: height,
      fit: BoxFit.cover,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width * 0.5).clamp(140.0, 280.0);
    final height = width / 5;
    final remote = _imageUrl;
    return InkWell(
      onTap: _openLink,
      borderRadius: BorderRadius.circular(10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: remote == null
            ? _localBanner(width, height)
            : Image.network(
                remote,
                width: width,
                height: height,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    _localBanner(width, height),
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : _localBanner(width, height),
              ),
      ),
    );
  }
}
