import 'package:flutter/material.dart';

import '../services/dio_client.dart';
import '../ui/ios_theme.dart';
import '../ui/ios_widgets.dart';

/// Opens the detail page for [post] under a named route.
Future<void> openPostDetail(BuildContext context, Map<String, dynamic> post) {
  return pushNamedPage<void>(
    context,
    '/posts/detail',
    (_) => PostDetailScreen(post: post),
    arguments: post['id'],
  );
}

class PostDetailScreen extends StatefulWidget {
  final Map<String, dynamic> post;
  const PostDetailScreen({super.key, required this.post});

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  List<Map<String, dynamic>> _comments = const [];
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  Future<void> _loadComments() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final res = await dio.get<List<dynamic>>(
        '/comments',
        queryParameters: {'postId': widget.post['id'], '_limit': 5},
      );
      final data = (res.data ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() => _comments = data);
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    final post = widget.post;
    return IosPage(
      title: 'Post #${post['id']}',
      children: [
        GroupedSection(
          dividerIndent: 16,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconTile(icon: Icons.person_rounded, color: ios.indigo),
                      const SizedBox(width: 12),
                      Text(
                        'User ${post['userId']}',
                        style: TextStyle(
                          fontSize: 15,
                          color: ios.secondaryLabel,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${post['title'] ?? ''}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      color: ios.label,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${post['body'] ?? ''}',
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: ios.label,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_failed)
          GroupedSection(
            header: 'Comments',
            dividerIndent: 16,
            children: [
              GroupedRow(
                title: 'Could not load comments',
                subtitle: 'Tap to try again',
                titleColor: ios.red,
                showChevron: false,
                onTap: _loadComments,
              ),
            ],
          )
        else
          GroupedSection(
            header: 'Comments (${_comments.length})',
            children: [
              if (_comments.isEmpty)
                const GroupedRow(title: 'No comments yet', showChevron: false),
              for (final c in _comments)
                GroupedRow(
                  icon: Icons.chat_bubble_rounded,
                  color: ios.green,
                  title: '${c['name'] ?? 'Anonymous'}',
                  subtitle: '${c['email'] ?? ''} · ${c['body'] ?? ''}'
                      .replaceAll('\n', ' '),
                  subtitleMaxLines: 3,
                  showChevron: false,
                ),
            ],
          ),
      ],
    );
  }
}
