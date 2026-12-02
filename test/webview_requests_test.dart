import 'dart:convert';

import 'package:flutter_dev_monitor/src/data/datasources/webview_datasource.dart';
import 'package:flutter_dev_monitor/src/domain/entities/api_log_item.dart';
import 'package:flutter_dev_monitor/src/domain/services/web_request_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final page = {
    'page': 'https://report.vd.vn/app',
    'a': [
      {
        'k': 'fetch',
        'm': 'POST',
        'u': 'https://report.vd.vn/api/report?from=1',
        't0': 1700000000100.4,
        't1': 1700000000350.9,
        's': 201,
        'rq': {'Authorization': 'Bearer x'},
        'rb': '{"a":1}',
        'rs': {'content-type': 'application/json'},
        'res': '{"ok":true}',
        'sz': 11,
      },
      {
        'k': 'fetch',
        'm': 'GET',
        'u': 'https://report.vd.vn/api/offline',
        't0': 1700000000400,
        't1': 1700000000410,
        's': 0,
        'err': 'TypeError: Failed to fetch',
      },
      {'k': 'fetch', 'm': 'GET', 'u': 'data:image/png;base64,AAA', 't0': 1},
    ],
    'r': [
      {
        'k': 'early',
        'm': '',
        'u': 'https://report.vd.vn/api/early',
        't0': 1700000000000,
        't1': 1700000000040,
        's': -1,
        'sz': 321,
      },
    ],
  };

  test('bản ghi webview → ApiLogItem (nhãn Web, đúng thứ tự thời gian)', () {
    final items = WebRequestParser.parse(page, '/report');
    expect(items.map((e) => e.url), [
      'https://report.vd.vn/api/early',
      'https://report.vd.vn/api/report?from=1',
      'https://report.vd.vn/api/offline',
    ]);
    expect(items.every((e) => e.isWeb), isTrue);

    final early = items[0];
    expect(early.method, '—');
    expect(early.statusCode, ApiLogItem.statusUnknown);
    expect(early.statusText, '—');
    expect(early.isSuccess, isTrue); // không biết ≠ lỗi
    expect(early.duration, 40);

    final post = items[1];
    expect(post.method, 'POST');
    expect(post.statusCode, 201);
    expect(post.duration, 251);
    expect(post.queryParams, {'from': '1'});
    expect(post.requestHeaders['Authorization'], 'Bearer x');
    expect(post.requestBody, '{"a":1}');
    expect(post.responseBody, '{"ok":true}');
    expect(post.trigger, ApiTrigger.ready);
    expect(post.triggerInferred, isFalse);

    final offline = items[2];
    expect(offline.isSuccess, isFalse);
    expect(offline.statusText, 'ERR');
    expect(offline.responseBody, contains('Failed to fetch'));
  });

  test('giải mã kết quả: iOS trả chuỗi JSON, Android mã hoá thêm một lần', () {
    final json = jsonEncode(page);
    expect(WebViewDatasource.decodeResult(json)?['page'], page['page']);
    expect(
      WebViewDatasource.decodeResult(jsonEncode(json))?['page'],
      page['page'],
    );
    expect(WebViewDatasource.decodeResult('null'), isNull);
    expect(WebViewDatasource.decodeResult('lỗi'), isNull);
  });

  test('WebSocket (101 = thành công), beacon (không có phản hồi)', () {
    final items = WebRequestParser.parse({
      'page': 'https://rt.vd.vn/',
      'a': [
        {
          'k': 'ws',
          'm': 'WS',
          'u': 'wss://rt.vd.vn/s',
          't0': 1,
          't1': 9,
          's': 101,
          'res': '{"closeCode":1000,"messages":[]}',
        },
        {
          'k': 'beacon',
          'm': 'POST',
          'u': 'https://rt.vd.vn/b',
          't0': 20,
          't1': 20,
          's': -1,
          'rb': '{"e":1}',
        },
      ],
    }, '/rt');
    expect(items[0].method, 'WS');
    expect(items[0].isSuccess, isTrue);
    expect(items[0].statusText, '101');
    expect(items[1].statusText, '—');
    expect(items[1].isSuccess, isTrue);
    expect(items[1].requestBody, '{"e":1}');
  });
}
