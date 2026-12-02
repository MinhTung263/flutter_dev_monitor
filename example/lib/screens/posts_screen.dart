import 'package:flutter/material.dart';

import '../services/dio_client.dart';
import '../ui/ios_theme.dart';
import '../ui/ios_widgets.dart';
import 'post_detail_screen.dart';

class PostsScreen extends StatefulWidget {
  const PostsScreen({super.key});

  @override
  State<PostsScreen> createState() => _PostsScreenState();
}

class _PostsScreenState extends State<PostsScreen> {
  List<Map<String, dynamic>> _posts = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchPosts();
  }

  Future<void> _fetchPosts() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await dio.get<List<dynamic>>(
        '/posts',
        queryParameters: {'_limit': 20, '_page': 1},
      );
      final data = (res.data ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() => _posts = data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load posts.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    return IosPage(
      title: 'Posts',
      actions: [
        IconButton(
          tooltip: 'Reload',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _loading ? null : _fetchPosts,
        ),
      ],
      children: [
        if (_loading && _posts.isEmpty)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null && _posts.isEmpty)
          GroupedSection(
            dividerIndent: 16,
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.wifi_off_rounded,
                      size: 32,
                      color: ios.secondaryLabel,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(fontSize: 15, color: ios.secondaryLabel),
                    ),
                    const SizedBox(height: 16),
                    PillButton(
                      label: 'Try again',
                      tinted: true,
                      onPressed: _fetchPosts,
                    ),
                  ],
                ),
              ),
            ],
          )
        else
          GroupedSection(
            header: '${_posts.length} posts from jsonplaceholder',
            children: [
              if (_posts.isEmpty)
                const GroupedRow(title: 'No posts', showChevron: false),
              for (final post in _posts)
                GroupedRow(
                  icon: Icons.article_rounded,
                  color: ios.orange,
                  title: '${post['title'] ?? ''}',
                  subtitle: '${post['body'] ?? ''}'.replaceAll('\n', ' '),
                  onTap: () => openPostDetail(context, post),
                ),
            ],
          ),
      ],
    );
  }
}
