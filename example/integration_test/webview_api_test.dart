// Chạy trên máy / simulator thật:
//   cd example && flutter test integration_test/webview_api_test.dart -d <id>
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor_example/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('API do trang trong WebView gọi hiện trong DevMonitor', (
    t,
  ) async {
    await t.pumpWidget(const MyApp());
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Web lab'), 200);
    await t.tap(find.text('Web lab'));

    // Trang tải, gọi fetch ngay, XHR sau 1,5 s, POST sau 2,5 s.
    List<ApiLogItem> web() =>
        MonitorController.instance.globalApiLogs.where((l) => l.isWeb).toList();
    bool has(String path, String method) =>
        web().any((l) => Uri.parse(l.url).path == path && (l.method == method));
    for (
      var i = 0;
      i < 60 &&
          !(has('/users/2', 'GET') &&
              web().any((l) => l.url.endsWith('/todos/2')));
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await t.pump();
    }

    for (final l in web()) {
      // ignore: avoid_print
      print(
        'WEB ${l.method.padRight(5)} ${l.statusText} ${l.duration}ms '
        '${l.url}  body=${(l.responseBody ?? '').length}  '
        'page=${l.webPage}  label=${l.webPageLabel}'
        '${l.isSuccess ? '' : '  res=${l.responseBody}'}',
      );
    }
    expect(has('/posts', 'POST'), isTrue, reason: 'fetch POST');
    expect(has('/users/1', 'GET'), isTrue, reason: 'XHR GET');
    // Mã ghi lại chèn lúc trang bắt đầu tải: yêu cầu NGAY đầu trang cũng có
    // đủ phương thức + mã trạng thái (trước đây chỉ có từ Resource Timing).
    final first = web().firstWhere((l) => l.url.endsWith('/posts/1'));
    expect(first.method, 'GET', reason: 'fetch GET đầu trang');
    expect(first.statusCode, 200);
    expect(first.responseBody, contains('"title"'));
    // sendBeacon.
    expect(has('/comments', 'POST'), isTrue, reason: 'sendBeacon');
    // iframe.
    expect(
      web().any((l) => l.url.endsWith('/albums/1') && l.statusCode == 200),
      isTrue,
      reason: 'fetch trong iframe',
    );
    // Gọi ngay trước khi chuyển trang: không mất.
    expect(has('/users/2', 'GET'), isTrue, reason: 'trước khi chuyển trang');

    // HUD / dashboard ẩn → tắt ghi: trang gọi thêm API cũng không ghi.
    MonitorController.instance.webViews.stop();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    const ch = MethodChannel('flutter_dev_monitor/system_monitor');
    final state = await ch.invokeMethod<List<dynamic>>('pollWebViews', '''
      fetch('/photos/1');
      JSON.stringify({on: window.__devMonitor ? window.__devMonitor.on : null,
        active: window.__devMonitor ? window.__devMonitor.active() : null,
        bridge: !!(window.webkit && window.webkit.messageHandlers &&
          window.webkit.messageHandlers.__devMonitor)})''');
    // ignore: avoid_print
    print('SAU KHI TẮT: $state');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(
      web().any((l) => l.url.endsWith('/photos/1')),
      isFalse,
      reason: 'đã tắt mà vẫn ghi',
    );
    expect('$state', contains('"active":false'));
    expect('$state', contains('"bridge":false'));
    final post = web().firstWhere(
      (l) => Uri.parse(l.url).path == '/posts' && l.method == 'POST',
    );
    expect(post.statusCode, 201);
    expect(post.requestBody, contains('DevMonitor'));
    expect(post.responseBody, contains('"id"'));

    // Màn web: trang đầu đặt tên theo <h1>, đổi màn bằng pushState.
    ApiLogItem byPath(String p) =>
        web().firstWhere((l) => Uri.parse(l.url).path == p);
    expect(post.webPage, 'jsonplaceholder.typicode.com/');
    expect(post.webPageLabel, 'Web page');
    expect(
      byPath('/comments/1').webPage,
      'jsonplaceholder.typicode.com/steps/:id',
    );
    expect(byPath('/comments/1').webPageLabel, 'Step 2');
    // Không có tiêu đề lẫn <h1> → đường dẫn.
    expect(byPath('/todos/1').webPageLabel, '/summary');
  });
}
