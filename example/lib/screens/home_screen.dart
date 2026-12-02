import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';

import '../ui/ios_theme.dart';
import '../ui/ios_widgets.dart';
import 'alignment_test_screen.dart';
import 'api_lab_screen.dart';
import 'app_health_screen.dart';
import 'web_lab_screen.dart';
import 'posts_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    return IosPage(
      title: 'DevMonitor Lab',
      children: [
        GroupedSection(
          dividerIndent: 16,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  IconTile(
                    icon: Icons.speed_rounded,
                    color: ios.blue,
                    size: 48,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'In-app dev monitor',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: ios.label,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'FPS, RAM, API calls and a screen map — right inside the app.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: ios.secondaryLabel,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        GroupedSection(
          header: 'Demos',
          children: [
            GroupedRow(
              icon: Icons.article_rounded,
              color: ios.orange,
              title: 'Posts',
              subtitle: 'GET /posts — tap a post to load its comments',
              onTap: () =>
                  pushNamedPage(context, '/posts', (_) => const PostsScreen()),
            ),
            GroupedRow(
              icon: Icons.swap_vert_rounded,
              color: ios.blue,
              title: 'API Lab',
              subtitle: 'GET, POST, PUT, PATCH, DELETE, FormData, errors',
              onTap: () => pushNamedPage(
                context,
                '/api-lab',
                (_) => const ApiLabScreen(),
              ),
            ),
            GroupedRow(
              icon: Icons.monitor_heart_rounded,
              color: ios.red,
              title: 'App health lab',
              subtitle: 'Duplicate API, UI freeze, slow API, RAM growth',
              onTap: () => pushNamedPage(
                context,
                '/app-health',
                (_) => const AppHealthScreen(),
              ),
            ),
            GroupedRow(
              icon: Icons.public_rounded,
              color: ios.indigo,
              title: 'Web lab',
              subtitle: 'A WebView page calling APIs with fetch and XHR',
              onTap: () => pushNamedPage(
                context,
                '/web-lab',
                (_) => const WebLabScreen(),
              ),
            ),
            GroupedRow(
              icon: Icons.grid_4x4_rounded,
              color: ios.teal,
              title: 'Grid Lab',
              subtitle: 'Check the grid and ruler overlay',
              onTap: () => pushNamedPage(
                context,
                '/grid-lab',
                (_) => const AlignmentTestScreen(),
              ),
            ),
          ],
        ),
        GroupedSection(
          header: 'Monitor',
          footer:
              'Long-press the HUD to switch between the pill and the panel; '
              'tap it to open the dashboard.',
          children: [
            GroupedRow(
              icon: Icons.insights_rounded,
              color: ios.purple,
              title: 'Open dashboard',
              subtitle: 'Performance, network log and screen map',
              onTap: () => DevMonitor.openDashboard(context),
            ),
          ],
        ),
      ],
    );
  }
}
