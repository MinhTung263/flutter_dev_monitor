import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/core/l10n/monitor_strings.dart';
import 'package:flutter_dev_monitor/src/domain/services/web_request_parser.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/api_log/api_trigger_label.dart';
import 'package:flutter_test/flutter_test.dart';

ApiLogItem _web(
  String url, {
  String k = 'fetch',
  String m = 'GET',
  Map<String, String> rs = const {},
}) => WebRequestParser.parse({
  'page': 'https://app.vd.vn/bao-cao',
  'a': [
    {'k': k, 'm': m, 'u': url, 't0': 1, 't1': 5, 's': 200, 'rs': rs},
  ],
}, '/web').single;

void main() {
  setUpAll(() => MonitorStrings.debugOverrideLanguage('vi'));
  tearDownAll(() => MonitorStrings.debugOverrideLanguage(null));

  test('phân loại: API / thống kê / tệp tĩnh / kết nối / tải trang', () {
    expect(
      _web('https://api.vd.vn/company/get-with-paging?page=0').kind,
      RequestKind.api,
    );
    expect(
      _web('https://api.vd.vn/report.json').kind,
      RequestKind.api,
      reason: '.json ngoài thư mục tĩnh vẫn là API',
    );
    expect(
      _web('https://app.vd.vn/i18n/vi.json?_=3392').kind,
      RequestKind.staticFile,
    );
    expect(
      _web('https://app.vd.vn/assets/config/menu.json').kind,
      RequestKind.staticFile,
    );
    expect(_web('https://app.vd.vn/main.3f2a.js').kind, RequestKind.staticFile);
    expect(
      _web('https://app.vd.vn/x', rs: {'Content-Type': 'text/html'}).kind,
      RequestKind.staticFile,
    );
    expect(
      _web('wss://app.vd.vn/ws', k: 'ws', m: 'WS').kind,
      RequestKind.socket,
    );
    expect(
      _web('https://app.vd.vn/bao-cao', k: 'doc', m: '').kind,
      RequestKind.page,
    );
    expect(
      _web('https://region1.google-analytics.com/g/collect').kind,
      RequestKind.tracker,
    );
    // API của app (Dio) luôn là API, kể cả đuôi .json.
    expect(
      ApiLogItem(
        url: 'https://api.vd.vn/i18n/vi.json',
        method: 'GET',
        statusCode: 200,
        duration: 1,
        screen: '/',
        timestamp: DateTime(2026),
      ).kind,
      RequestKind.api,
    );
  });

  testWidgets(
    'đang đọc giữa danh sách: API mới không làm nhảy, hiện nút "mới"',
    (t) async {
      t.view.physicalSize = const Size(430 * 3, 932 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_dev_monitor/system_monitor'),
        (call) async =>
            call.method == 'getOverlayConfig' ? <String, dynamic>{} : null,
      );
      final c = MonitorController.instance..clearAll();
      c.logRoutePush('/web', null);
      final t0 = DateTime.now();
      ApiLogItem api(int i) => ApiLogItem(
        url: 'https://api.vd.vn/v1/muc-$i',
        method: 'GET',
        statusCode: 200,
        duration: 50,
        screen: '/web',
        timestamp: t0.add(Duration(milliseconds: i * 10)),
      );
      for (var i = 0; i < 30; i++) {
        c.addLog(api(i));
      }
      await t.pumpWidget(
        const MaterialApp(home: MonitorDashboardPage(initialScreen: 'ALL')),
      );
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }

      // Cuộn tới giữa danh sách.
      await t.scrollUntilVisible(
        find.text('/v1/muc-15'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -200));
      await t.pump(const Duration(milliseconds: 300));
      final before = t.getTopLeft(find.text('/v1/muc-15', skipOffstage: false));

      // Trang tải thêm: API mới (và một API chen giữa theo giờ bắt đầu).
      c.addLog(api(100));
      c.addLog(api(14));
      await t.pump(const Duration(milliseconds: 300));
      expect(
        t.getTopLeft(find.text('/v1/muc-15', skipOffstage: false)),
        before,
        reason: 'nội dung đang đọc không được dời',
      );
      expect(find.text('2 mới · chạm để hiện'), findsOneWidget);

      // Chạm để hiện → danh sách cập nhật, nút biến mất.
      await t.tap(find.text('2 mới · chạm để hiện'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('2 mới · chạm để hiện'), findsNothing);
      expect(find.text('/v1/muc-100', skipOffstage: false), findsOneWidget);

      await t.pumpWidget(const SizedBox());
      c
        ..updateHardwareMonitoring(visible: false)
        ..updatePingMonitoring(visible: false)
        ..clearAll();
      await t.pump(const Duration(seconds: 30));
    },
  );

  testWidgets('mặc định "Chỉ API": ẩn tệp tĩnh / WebSocket, "Tất cả" hiện đủ', (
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
    c.logRoutePush('/web', null);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final item in WebRequestParser.parse({
      'page': 'https://app.vd.vn/bao-cao',
      'a': [
        {
          'k': 'fetch',
          'm': 'GET',
          'u': 'https://api.vd.vn/v1/bao-cao',
          't0': now,
          't1': now + 50,
          's': 200,
        },
        {
          'k': 'fetch',
          'm': 'GET',
          'u': 'https://app.vd.vn/i18n/vi.json',
          't0': now + 60,
          't1': now + 70,
          's': 200,
        },
        {
          'k': 'ws',
          'm': 'WS',
          'u': 'wss://app.vd.vn/ws',
          't0': now + 80,
          't1': now + 90,
          's': 101,
        },
      ],
    }, '/web')) {
      c.addLog(item);
    }
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'ALL')),
    );
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.scrollUntilVisible(
      find.text('Chỉ API'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pump(const Duration(milliseconds: 300));
    final shown = find.textContaining('vi.json', skipOffstage: false);
    expect(find.textContaining('bao-cao', skipOffstage: false), findsWidgets);
    expect(shown, findsNothing, reason: 'mặc định ẩn tệp tĩnh');
    expect(find.text('/ws', skipOffstage: false), findsNothing);

    await t.ensureVisible(find.text('Tất cả'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Tất cả'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('vi.json', skipOffstage: false), findsWidgets);

    await t.pumpWidget(const SizedBox());
    c
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false)
      ..clearAll();
    await t.pump(const Duration(seconds: 30));
  });

  test('WebView: trang tự tải → Sẵn sàng; sau mỗi lần chạm → Thao tác #n', () {
    final c = MonitorController.instance..clearAll();
    c.logRoutePush('/bao-cao', null);
    // Trang tải xong dữ liệu 5 s sau khi màn mở (trước đây bị dồn vào
    // Thao tác vì đã qua lúc tải của màn Flutter).
    final t0 = DateTime.now().add(const Duration(seconds: 5));
    Map<String, dynamic> e(String path, int ic, int ms) => {
      'k': 'fetch',
      'm': 'GET',
      'u': 'https://api.vd.vn/$path',
      'pg': 'https://app.vd.vn/bao-cao',
      'ic': ic,
      't0': t0.millisecondsSinceEpoch + ms,
      't1': t0.millisecondsSinceEpoch + ms + 100,
      's': 200,
    };
    void push(List<Map<String, dynamic>> a) {
      for (final item in WebRequestParser.parse({
        'page': 'https://app.vd.vn/bao-cao',
        'a': a,
      }, '/bao-cao')) {
        c.addLog(item);
      }
    }

    push([e('tong-quan', 0, 0), e('danh-sach', 0, 50)]);
    // Lần chạm 1 gây ra 2 API, về lệch thứ tự với lần chạm 2.
    push([e('loc-1a', 1, 3000), e('loc-2', 2, 6000)]);
    push([e('loc-1b', 1, 3100)]);

    final s = c.screenStats('/bao-cao');
    expect(s.readyCount, 2);
    expect(s.initCount, 0);
    expect(s.actionCycles, 2);
    expect(s.actionCount, 1, reason: 'chu kỳ mới nhất (#2) có 1 API');
    String label(String path) => apiTriggerLabel(
      c.globalApiLogs.firstWhere((l) => l.url.endsWith(path)),
    );
    expect(label('tong-quan'), 'Web · /bao-cao');
    expect(label('loc-1a'), 'Web · /bao-cao · Thao tác #1');
    expect(label('loc-1b'), 'Web · /bao-cao · Thao tác #1');
    expect(label('loc-2'), 'Web · /bao-cao · Thao tác #2');
    c.clearAll();
  });
}
