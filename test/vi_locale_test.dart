// Máy để tiếng Việt: mọi chữ hiện trên giao diện phải là tiếng Việt, trừ
// các viết tắt kỹ thuật / tên riêng trong [_allowed].
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/core/l10n/monitor_strings.dart';
import 'package:flutter_dev_monitor/src/domain/entities/overlay_state_entity.dart';
import 'package:flutter_dev_monitor/src/presentation/pages/dashboard/flow_map/flow_map_html_builder.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_details_panel.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_pill_badge.dart';
import 'package:flutter_test/flutter_test.dart';

/// Viết tắt kỹ thuật, tên riêng, tên hàm trong code — được giữ nguyên.
const _allowed = {
  'api', 'fps', 'ram', 'rom', 'url', 'json', 'http', 'curl', 'gpu', 'get',
  'post', 'put', 'delete', 'patch', 'devmonitor', 'flutter', 'dart',
  'android', 'ios', 'iphone', 'mac', 'sim', 'oninit', 'initstate', 'onready',
  'hz', 'kb', 'mb', 'gb', 'ms', 'web',
  // Dữ liệu mẫu của test (URL, tham số, nội dung).
  'https', 'vd', 'don', 'hang', 'khach', 'trang', 'ma', 'ten', 'tong', 'tien',
  'application', 'bearer', 'authorization', 'accept', 'content', 'type',
  // Yêu cầu Google Analytics mẫu (tên riêng, URL, tham số).
  'google', 'analytics', 'easy', 'pos', 'ecommerce', 'collect', 'tid', 'qwjl',
  'gtm', 'app', 'config', 'page', 'view',
};

final _word = RegExp(r'[A-Za-z]{3,}');

/// Từ tiếng Anh (ASCII ≥ 3 chữ) không nằm trong [_allowed]. Chữ tiếng Việt
/// luôn có dấu hoặc ngắn; từ không dấu dài ≥ 3 chữ cái như "Lưu" vẫn có dấu.
Set<String> _englishWords(Iterable<String> texts) {
  final out = <String>{};
  for (final text in texts) {
    for (final m in _word.allMatches(text)) {
      final w = m[0]!;
      // Bỏ phần của một từ tiếng Việt có dấu (vd "Tìm" → "T", "ìm").
      final before = m.start > 0 ? text.codeUnitAt(m.start - 1) : 32;
      final after = m.end < text.length ? text.codeUnitAt(m.end) : 32;
      if (before > 127 || after > 127) continue;
      if (_allowed.contains(w.toLowerCase())) continue;
      // Âm tiết tiếng Việt viết không dấu ("cong", "sang", "truy"…).
      if (_isVietnameseSyllable(w.toLowerCase())) continue;
      out.add('$w  ←  "${text.replaceAll('\n', ' ')}"');
    }
  }
  return out;
}

/// Âm tiết tiếng Việt (không dấu): phụ âm đầu + vần + âm cuối. Từ tiếng
/// Anh như "Request", "Copy", "Load", "Ready" không khớp.
final _viSyllable = RegExp(
  r'^(ngh|ng|nh|ch|gh|gi|kh|ph|qu|th|tr|b|c|d|g|h|k|l|m|n|p|r|s|t|v|x)?'
  r'(uyeu|uye|uya|uyu|oai|oay|uoi|uou|ieu|yeu|uay|'
  r'ai|ao|au|ay|eo|eu|ia|iu|oa|oe|oi|ua|ue|ui|uo|uy|ie|ye|uu|'
  r'a|e|i|o|u|y)'
  r'(ch|ng|nh|c|m|n|p|t)?$',
);

bool _isVietnameseSyllable(String w) => _viSyllable.hasMatch(w);

Iterable<String> _visibleTexts(WidgetTester t) sync* {
  for (final e in find.byType(RichText, skipOffstage: false).evaluate()) {
    final text = (e.widget as RichText).text.toPlainText();
    // Bỏ ký tự icon (vùng Private Use của font icon).
    if (text.runes.every((r) => r >= 0xE000 && r <= 0xF8FF)) continue;
    yield text;
  }
  for (final e in find.byType(Tooltip, skipOffstage: false).evaluate()) {
    final msg = (e.widget as Tooltip).message;
    if (msg != null) yield msg;
  }
}

ApiLogItem _api(
  String screen,
  String method,
  String path,
  int code, {
  Map<String, String> q = const {},
  String? body,
}) => ApiLogItem(
  url: 'https://api.vd.vn/v1/$path',
  method: method,
  statusCode: code,
  duration: 240,
  screen: screen,
  timestamp: DateTime.now(),
  queryParams: q,
  requestBody: body,
  responseBytes: 1200,
  responseBody: '{"ma":1,"ten":"Khach"}',
  requestHeaders: const {'Accept': 'application/json'},
  responseHeaders: const {'Content-Type': 'application/json'},
);

void main() {
  setUpAll(() => MonitorStrings.debugOverrideLanguage('vi'));
  tearDownAll(() => MonitorStrings.debugOverrideLanguage(null));

  testWidgets('dashboard, chi tiết API, bản đồ, HUD: toàn tiếng Việt', (
    t,
  ) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_dev_monitor/system_monitor'),
      (call) async =>
          call.method == 'getOverlayConfig' ? <String, dynamic>{} : null,
    );

    final c = MonitorController.instance..clearAll();
    c.updateCustomRouteName('/don-hang', 'Đơn hàng');
    c.updateCustomRouteName('/khach-hang', 'Khách hàng');
    c.logRoutePush('/don-hang', null);
    c.addLog(_api('/don-hang', 'GET', 'don-hang', 200, q: {'trang': '1'}));
    c.addLog(_api('/don-hang', 'GET', 'don-hang', 200, q: {'trang': '2'}));
    c.addLog(
      _api(
        '/don-hang',
        'POST',
        'don-hang',
        500,
        body: '{"ma":7,"tong_tien":120}',
      ),
    );
    // Yêu cầu Google Analytics của trang web: tham số rất dài.
    c.addLog(
      ApiLogItem(
        url:
            'https://region1.google-analytics.com/g/collect?v=2&tid=G-QWJL2K9Q35'
            '&gtm=45je6bi1v9266100731za200zd926610073&dl=https%3A%2F%2Fapp.vd.vn'
            '%2Feasy-pos%2Fecommerce%2Fecommerce-config%2Fthiet-lap&en=page_view',
        method: 'POST',
        statusCode: 204,
        duration: 80,
        screen: '/don-hang',
        timestamp: DateTime.now(),
        isWeb: true,
        webPage: 'app.vd.vn/easy-pos/ecommerce',
        queryParams: const {
          'tid': 'G-QWJL2K9Q35',
          'gtm': '45je6bi1v9266100731za200zd926610073',
          'dl':
              'https://app.vd.vn/easy-pos/ecommerce/ecommerce-config/thiet-lap',
          'en': 'page_view',
        },
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    c.logRoutePush('/khach-hang', '/don-hang', routeType: 'bottomSheet');

    final seen = <String>[];
    var step = 'start';
    Future<void> settle([int n = 10]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final e = t.takeException();
      expect(e, isNull, reason: 'Lỗi ở bước "$step": $e');
      seen.addAll(_visibleTexts(t));
      // Không cắt chữ bằng "…".
      // Chữ gợi ý trong ô nhập (placeholder) không phải dữ liệu → bỏ qua.
      final inInput = find
          .descendant(
            of: find.byType(InputDecorator, skipOffstage: false),
            matching: find.byType(RichText, skipOffstage: false),
          )
          .evaluate()
          .toSet();
      for (final e in find.byType(RichText, skipOffstage: false).evaluate()) {
        if (inInput.contains(e)) continue;
        final w = e.widget as RichText;
        expect(
          w.overflow,
          isNot(TextOverflow.ellipsis),
          reason: 'Cắt chữ "…" ở bước "$step": ${w.text.toPlainText()}',
        );
        final plain = w.text.toPlainText();
        expect(
          plain.contains('…') && !plain.contains('mã lỗi…'),
          isFalse,
          reason: 'Có "…" ở bước "$step": $plain',
        );
      }
    }

    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'ALL')),
    );
    step = 'dashboard';
    await settle();
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -700));
    step = 'dashboard cuộn';
    await settle();

    // Mở một dòng API và xem từng tab.
    await t.tap(find.text('/v1/don-hang').first);
    step = 'mở dòng API';
    await settle();
    for (final tab in ['Phản hồi', 'Diễn biến', 'Tiêu đề', 'Yêu cầu']) {
      final f = find.textContaining(tab);
      if (f.evaluate().isNotEmpty) {
        await t.tap(f.first, warnIfMissed: false);
        step = 'tab $tab';
        await settle(4);
      }
    }
    // Bảng chọn nội dung để sao chép.
    final copy = find.text(LocaleKeys.apiCopy.tr);
    if (copy.evaluate().isNotEmpty) {
      await t.tap(copy.first, warnIfMissed: false);
      step = 'bảng sao chép';
      await settle(6);
      await t.tapAt(const Offset(215, 150)); // chạm nền để đóng
      step = 'đóng bảng sao chép';
      await settle(6);
    }

    // Bản đồ màn.
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, 2000));
    await settle(4);
    await t.tap(find.byIcon(Icons.account_tree_outlined).first);
    step = 'bản đồ màn';
    await settle(15);

    // HUD: bảng chi tiết + viên thuốc.
    await t.pumpWidget(
      MaterialApp(
        home: const SizedBox(),
        builder: (context, child) => Stack(
          children: [
            child!,
            Positioned(
              top: 10,
              left: 10,
              child: FpsOverlayDetailsPanel(
                onCollapse: () {},
                onHide: () {},
                onOpenDashboard: () {},
                onClear: () {},
                gridMode: GridMode.off,
                onToggleGrid: () {},
              ),
            ),
            const Positioned(top: 600, left: 10, child: FpsOverlayPillBadge()),
          ],
        ),
      ),
    );
    step = 'HUD';
    await settle(3);

    final bad = _englishWords(seen);
    expect(bad, isEmpty, reason: 'Còn chữ tiếng Anh:\n${bad.join('\n')}');

    await t.pumpWidget(const SizedBox());
    c
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false);
    await t.pump(const Duration(seconds: 30));
  });

  test('file bản đồ HTML chia sẻ: chữ hiển thị là tiếng Việt', () {
    final html = buildFlowMapHtml(
      jsonData: jsonEncode({
        'nodes': [
          {
            'route': '/don-hang',
            'title': 'Đơn hàng',
            'type': 'page',
            'visitCount': 2,
            'isCurrent': true,
            'apis': [
              {
                'method': 'GET',
                'url': 'https://api.vd.vn/v1/don-hang',
                'statusCode': 500,
                'duration': 1200,
                'isSlow': true,
              },
            ],
            'errors': [
              {'message': 'Lỗi', 'stackTrace': ''},
            ],
          },
        ],
        'transitions': [],
      }),
    );
    // Chữ nằm giữa thẻ HTML (ngoài <script>/<style>) và các thuộc tính
    // title / placeholder.
    final noCode = html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>'), '')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>'), '');
    final texts = [
      for (final m in RegExp(r'>([^<>]+)<').allMatches(noCode))
        if (!m[1]!.contains("' +")) m[1]!.replaceAll(RegExp(r'&\w+;'), ''),
      for (final m in RegExp(
        r'(?:title|placeholder)="([^"]*)"',
      ).allMatches(html))
        if (!m[1]!.contains("' +")) m[1]!,
    ];
    final bad = _englishWords(texts);
    expect(bad, isEmpty, reason: 'Còn chữ tiếng Anh:\n${bad.join('\n')}');

    // Chuỗi do JavaScript chèn vào trang lúc chạy.
    for (final english in [
      ' visits<',
      ' requests<',
      ' api err<',
      "' err<",
      'Slow: ',
      'Stack Trace',
      '>Copy<',
      '>Method<',
      '>Status<',
      'Request Headers',
      'Request Body',
      'Response Headers',
      'Response Body',
      "'Copied!'",
      "? 'popup' : 'page'",
      'API Logs',
    ]) {
      expect(html.contains(english), isFalse, reason: english);
    }
  });
}
