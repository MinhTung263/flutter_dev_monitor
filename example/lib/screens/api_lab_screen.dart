import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';

import '../services/dio_client.dart';
import '../ui/console.dart';
import '../ui/ios_theme.dart';
import '../ui/ios_widgets.dart';

class ApiLabScreen extends StatefulWidget {
  const ApiLabScreen({super.key});

  @override
  State<ApiLabScreen> createState() => _ApiLabScreenState();
}

class _ApiLabScreenState extends State<ApiLabScreen> with ConsoleRunner {
  // ── Requests ─────────────────────────────────────────────────────────────

  static String _summary(Response<dynamic> res) {
    final data = res.data;
    final size = data is List ? '${data.length} items' : 'object';
    return '${res.requestOptions.method} ${res.realUri.path} → ${res.statusCode} ($size)';
  }

  Future<String?> _getWithQuery() async => _summary(
    await dio.get(
      '/posts',
      queryParameters: {
        '_limit': 3,
        '_page': 2,
        '_sort': 'id',
        '_order': 'desc',
      },
    ),
  );

  Future<String?> _getSingle() async => _summary(await dio.get('/users/1'));

  Future<String?> _largeList() async => _summary(await dio.get('/posts'));

  Future<String?> _todos() async =>
      _summary(await dio.get('/todos', queryParameters: {'userId': 1}));

  Future<String?> _post() async => _summary(
    await dio.post(
      '/posts',
      data: {
        'title': 'Monitor Test Post',
        'body': 'This is a test post created from flutter_dev_monitor example.',
        'userId': 1,
        'tags': ['flutter', 'monitor', 'test'],
        'meta': {'createdAt': '2025-01-01', 'version': '1.1.1'},
      },
    ),
  );

  Future<String?> _put() async => _summary(
    await dio.put(
      '/posts/1',
      data: {
        'id': 1,
        'title': 'Updated Title via Monitor',
        'body': 'Updated body content.',
        'userId': 1,
      },
    ),
  );

  Future<String?> _patch() async => _summary(
    await dio.patch('/posts/1', data: {'title': 'Patched title only'}),
  );

  Future<String?> _delete() async => _summary(await dio.delete('/posts/1'));

  Future<String?> _formData() async {
    final formData = FormData.fromMap({
      'name': 'mario',
      'age': '25',
      'file': MultipartFile.fromString(
        'Hello world this is a test file content!',
        filename: 'test_upload.txt',
      ),
      'avatar': MultipartFile.fromString(
        'fake image data',
        filename: 'avatar.png',
      ),
    });
    return _summary(await dio.post('https://httpbin.org/post', data: formData));
  }

  Future<String?> _notFound() async {
    try {
      await dio.get('/posts/9999999');
      return 'Unexpected success';
    } on DioException catch (e) {
      return 'Expected error → ${e.response?.statusCode ?? e.type.name}';
    }
  }

  // ── Errors ───────────────────────────────────────────────────────────────

  void _throwUiError() {
    throw StateError('Simulated Flutter UI Error: widget state crash!');
  }

  void _throwAsyncError() {
    setConsole(
      'Async exception scheduled — check the monitor’s error log.',
      ConsoleState.error,
    );
    unawaited(
      Future<void>.delayed(Duration.zero, () {
        throw ArgumentError(
          'Simulated Async Dart Error: background task failed!',
        );
      }),
    );
  }

  // ── UI ───────────────────────────────────────────────────────────────────

  Widget _row(
    String label,
    String path,
    IconData icon,
    Color color,
    Future<String?> Function() action,
  ) {
    return GroupedRow(
      icon: icon,
      color: color,
      title: label,
      subtitle: path,
      trailing: busyTrailing(label),
      showChevron: false,
      onTap: isBusy ? null : () => run(label, action),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    return IosPage(
      title: 'API Lab',
      actions: [
        IconButton(
          tooltip: 'Open dashboard',
          icon: const Icon(Icons.insights_rounded),
          onPressed: () => DevMonitor.openDashboard(context),
        ),
      ],
      children: [
        ConsoleCard(
          text: consoleText,
          state: consoleState,
          footer: 'Every request goes through DevMonitor.interceptor.',
        ),
        GroupedSection(
          header: 'Read',
          children: [
            _row(
              'GET with query',
              '/posts?_limit=3&_page=2&_sort=id&_order=desc',
              Icons.download_rounded,
              ios.blue,
              _getWithQuery,
            ),
            _row(
              'GET single resource',
              '/users/1',
              Icons.person_rounded,
              ios.blue,
              _getSingle,
            ),
            _row(
              'GET large list',
              '/posts — 100 items',
              Icons.view_list_rounded,
              ios.blue,
              _largeList,
            ),
            _row(
              'GET todos',
              '/todos?userId=1',
              Icons.checklist_rounded,
              ios.blue,
              _todos,
            ),
          ],
        ),
        GroupedSection(
          header: 'Write',
          children: [
            _row(
              'POST create',
              '/posts — JSON body',
              Icons.add_rounded,
              ios.green,
              _post,
            ),
            _row(
              'PUT replace',
              '/posts/1',
              Icons.edit_rounded,
              ios.orange,
              _put,
            ),
            _row(
              'PATCH update',
              '/posts/1 — title only',
              Icons.edit_note_rounded,
              ios.purple,
              _patch,
            ),
            _row('DELETE', '/posts/1', Icons.delete_rounded, ios.red, _delete),
            _row(
              'POST FormData',
              'httpbin.org/post — fields + 2 files',
              Icons.upload_file_rounded,
              ios.indigo,
              _formData,
            ),
          ],
        ),
        GroupedSection(
          header: 'Errors',
          footer: 'Errors show up in the dashboard’s error log.',
          children: [
            _row(
              'GET 404 not found',
              '/posts/9999999',
              Icons.search_off_rounded,
              ios.orange,
              _notFound,
            ),
            GroupedRow(
              icon: Icons.bug_report_rounded,
              color: ios.red,
              title: 'Unhandled UI error',
              subtitle: 'Throws StateError in a tap handler',
              showChevron: false,
              onTap: _throwUiError,
            ),
            GroupedRow(
              icon: Icons.bolt_rounded,
              color: ios.red,
              title: 'Async exception',
              subtitle: 'Throws inside a Future callback',
              showChevron: false,
              onTap: _throwAsyncError,
            ),
          ],
        ),
      ],
    );
  }
}
