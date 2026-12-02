import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';

import '../../core/constants/monitor_constants.dart';

/// Đọc yêu cầu mạng do trang web trong WebView tự gọi (fetch / XHR), không
/// cần app sửa code: phần native tìm các WebView đang hiển thị và chạy
/// [pollScript] trong từng trang.
class WebViewDatasource {
  WebViewDatasource([MethodChannel? channel, MethodChannel? events])
    : _channel =
          channel ?? const MethodChannel(MonitorConstants.hardwareChannel),
      _events = events ?? const MethodChannel(eventsChannel);

  final MethodChannel _channel;
  final MethodChannel _events;

  /// Kênh native → Dart: trang đẩy bản ghi (`webBatch`).
  static const String eventsChannel = 'flutter_dev_monitor/webview';

  /// Gói lớn hơn mức này giải mã ở isolate nền, không chiếm luồng UI.
  static const int isolateDecodeThreshold = 32 * 1024;

  /// Bật chèn mã lúc trang bắt đầu tải + kênh đẩy; [onBatch] nhận từng gói
  /// (đúng thứ tự đến) đã giải mã.
  Future<void> startCapture(
    void Function(Map<String, dynamic> page) onBatch,
  ) async {
    var chain = Future<void>.value();
    _events.setMethodCallHandler((call) async {
      if (call.method != 'webBatch') return null;
      final raw = call.arguments;
      if (raw is! String) return null;
      // Giữ thứ tự các gói dù gói lớn giải mã ở isolate khác.
      chain = chain.then((_) async {
        final page = await decodeBatch(raw);
        if (page != null) onBatch(page);
      });
      return null;
    });
    await _channel.invokeMethod<void>('startWebViewCapture', hookScript);
  }

  Future<void> stopCapture() async {
    _events.setMethodCallHandler(null);
    await _channel.invokeMethod<void>('stopWebViewCapture', offScript);
  }

  static Future<Map<String, dynamic>?> decodeBatch(String raw) async {
    if (raw.length < isolateDecodeThreshold) return decodeResult(raw);
    try {
      return await Isolate.run(() => decodeResult(raw));
    } catch (_) {
      return decodeResult(raw);
    }
  }

  /// Mỗi phần tử là kết quả của một WebView: `{page, a: [...], r: [...]}`.
  Future<List<Map<String, dynamic>>> poll() async {
    final raw = await _channel.invokeMethod<List<dynamic>>(
      'pollWebViews',
      pollScript,
    );
    if (raw == null) return const [];
    final out = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final decoded = decodeResult(item['json']);
      if (decoded != null) out.add(decoded);
    }
    return out;
  }

  /// iOS trả về chính chuỗi JSON; Android (`evaluateJavascript`) trả về chuỗi
  /// đó đã mã hoá JSON thêm một lần (nằm trong ngoặc kép).
  static Map<String, dynamic>? decodeResult(Object? value) {
    if (value is! String || value.isEmpty || value == 'null') return null;
    try {
      Object? v = jsonDecode(value);
      if (v is String) v = jsonDecode(v);
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null;
    }
  }

  /// Mã ghi lại yêu cầu, chạy trong trang (mọi khung, kể cả `iframe`):
  /// bọc `fetch`, `XMLHttpRequest`, `navigator.sendBeacon`, `WebSocket`,
  /// `EventSource` — chỉ GHI LẠI, yêu cầu / phản hồi của trang giữ nguyên.
  ///
  /// * Có kênh đẩy của monitor (`webkit.messageHandlers.__devMonitor` trên
  ///   iOS, `__devMonitorBridge` trên Android): gom bản ghi 250 ms rồi đẩy
  ///   một lần; đẩy ngay khi trang sắp bị đóng / chuyển (`pagehide`) → không
  ///   mất yêu cầu cuối trước khi chuyển trang.
  /// * Không có kênh (máy Android cũ, trang đã mở trước khi monitor bật):
  ///   giữ trong hàng đợi để [pollScript] lấy định kỳ.
  /// * Chèn lúc trang bắt đầu tải (`force` = false): không có kênh thì không
  ///   bọc gì; kênh bị gỡ (HUD ẩn) thì các hàm bọc chỉ chuyển tiếp, không ghi.
  static const String _install = r'''
function __devMonitorInstall(force) {
  var w = window;
  var bridge = function () {
    try {
      var h = w.webkit && w.webkit.messageHandlers && w.webkit.messageHandlers.__devMonitor;
      if (h) return h;
    } catch (_) {}
    return w.__devMonitorBridge || null;
  };
  var old = w.__devMonitor;
  if (old && old.v === 2) { if (force) { old.on = true; old.forced = true; } return old; }
  if (!force && !bridge()) return null;
  var P = w.performance;
  var T0 = (P && (P.timeOrigin || (P.timing && P.timing.navigationStart))) || 0;
  var M = w.__devMonitor = { v: 2, q: [], out: [], seen: 0, hookAt: P ? P.now() : 0, nav: false,
    hookHref: location.href, titles: {}, on: true, forced: !!force, timer: 0 };
  var frame = false;
  try { frame = w.top !== w; } catch (_) { frame = true; }
  var active = function () { return M.on && (M.forced || !!bridge()); };
  // iframe srcdoc / about:blank: dùng địa chỉ của trang chứa (baseURI).
  var here = function () {
    var h = location.href;
    if (/^about:/.test(h)) { try { h = document.baseURI || h; } catch (_) {} }
    return h;
  };
  M.active = active;
  try { P.setResourceTimingBufferSize(1000); } catch (_) {}
  var LIM = 524288; // 512 KB
  var now = function () { return P ? T0 + P.now() : Date.now(); };
  var cut = function (s) {
    if (s == null) return null;
    s = String(s);
    return s.length > LIM ? s.slice(0, LIM) : s;
  };
  var abs = function (u) {
    try { return new URL(String(u), location.href).href; } catch (_) { return String(u); }
  };
  var bodyText = function (b) {
    if (b == null) return null;
    if (typeof b === 'string') return cut(b);
    try {
      if (w.URLSearchParams && b instanceof URLSearchParams) return cut(b.toString());
      if (w.FormData && b instanceof FormData) {
        var o = {};
        b.forEach(function (v, k) { o[k] = typeof v === 'string' ? v : '[file]'; });
        return cut(JSON.stringify(o));
      }
    } catch (_) {}
    return '[binary]';
  };
  var headers = function (h) {
    var o = {};
    try {
      if (!h) return o;
      if (typeof h.forEach === 'function' && !Array.isArray(h)) {
        h.forEach(function (v, k) { o[k] = String(v); });
      } else if (Array.isArray(h)) {
        h.forEach(function (p) { o[p[0]] = String(p[1]); });
      } else {
        for (var k in h) o[k] = String(h[k]);
      }
    } catch (_) {}
    return o;
  };
  var textual = function (ct) { return !ct || /json|text|xml|javascript|form/.test(ct); };

  // Thao tác của người dùng TRONG trang (chạm, gõ phím, cuộn): đếm số lần;
  // các sự kiện cách nhau < 400 ms là một lần. Mỗi yêu cầu ghi số lần thao
  // tác lúc nó bắt đầu (`ic`): 0 = trang tự tải, n = sau lần thao tác thứ n.
  // Đếm tiếp qua các lần chuyển trang trong cùng thẻ (sessionStorage, cùng
  // tên miền): trang mở ra do một cú chạm (bấm liên kết) thì yêu cầu lúc tải
  // của nó thuộc chính lần thao tác đó, không phải "trang tự tải".
  M.ic = 0; M.lastI = -1e12;
  if (!frame) {
    try {
      var saved = +(w.sessionStorage.getItem('__devMonitorIc') || 0);
      if (saved > 0) M.ic = saved;
    } catch (_) {}
  }
  var mark = function () {
    var t = Date.now();
    if (t - M.lastI > 400) {
      M.ic++;
      if (!frame) {
        try { w.sessionStorage.setItem('__devMonitorIc', String(M.ic)); } catch (_) {}
      }
    }
    M.lastI = t;
  };
  ['pointerdown', 'touchstart', 'keydown', 'wheel'].forEach(function (n) {
    try { w.addEventListener(n, mark, { capture: true, passive: true }); } catch (_) {}
  });
  // iframe cùng nguồn: thao tác ở trang chứa cũng tính.
  var ic = function () {
    var n = M.ic;
    if (frame) {
      try { var T = w.top.__devMonitor; if (T && T.ic > n) n = T.ic; } catch (_) {}
    }
    return n;
  };

  // Tên màn web: tiêu đề trang → og:title → thẻ <h1> đầu tiên.
  M.title = function () {
    var d = document, t = (d.title || '').trim();
    if (!t) {
      var og = d.querySelector('meta[property="og:title"]');
      t = og ? (og.getAttribute('content') || '').trim() : '';
    }
    if (!t) {
      var h = d.querySelector('h1');
      t = h ? (h.textContent || '').replace(/\s+/g, ' ').trim() : '';
    }
    return t.slice(0, 80);
  };
  // Tên màn lấy ở khung chính; iframe không ghi đè tên của trang chứa.
  var remember = function () {
    if (frame) return;
    try { var t = M.title(); if (t) M.titles[location.href] = t; } catch (_) {}
  };
  // Trang một-trang đổi màn bằng history: ghi tên màn đang rời TRƯỚC khi đổi.
  ['pushState', 'replaceState'].forEach(function (n) {
    var H = w.history, f = H && H[n];
    if (typeof f !== 'function') return;
    H[n] = function () { if (active()) remember(); return f.apply(this, arguments); };
  });

  M.flush = function () {
    if (M.timer) { clearTimeout(M.timer); M.timer = 0; }
    if (!M.out.length) return;
    var b = bridge();
    if (!b) {
      Array.prototype.push.apply(M.q, M.out);
      M.out = [];
      if (M.q.length > 300) M.q.splice(0, M.q.length - 300);
      return;
    }
    remember();
    var batch = { page: here(), titles: M.titles, a: M.out };
    M.out = []; M.titles = {};
    try { b.postMessage(JSON.stringify(batch)); } catch (_) {}
  };
  var push = function (e) {
    if (frame) e.fr = 1;
    M.out.push(e);
    if (M.out.length > 300) M.out.shift();
    if (!M.timer) M.timer = setTimeout(M.flush, 250);
  };
  w.addEventListener('pagehide', function () { M.flush(); });
  try {
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'hidden') M.flush();
    });
  } catch (_) {}

  var originalFetch = w.fetch;
  if (originalFetch) {
    w.fetch = function (input, init) {
      if (!active()) return originalFetch.apply(this, arguments);
      var req = (w.Request && input instanceof w.Request) ? input : null;
      var e = {
        k: 'fetch',
        m: String((init && init.method) || (req && req.method) || 'GET').toUpperCase(),
        u: abs(req ? req.url : input),
        pg: here(),
        ic: ic(),
        t0: now(),
        rq: headers((init && init.headers) || (req && req.headers)),
        rb: bodyText(init && init.body)
      };
      var p = originalFetch.apply(this, arguments);
      try {
        p.then(function (r) {
          e.s = r.status; e.th = e.t1 = now(); e.rs = headers(r.headers);
          var ct = r.headers.get('content-type') || '';
          var len = +(r.headers.get('content-length') || 0);
          if (textual(ct) && len < 2000000) {
            r.clone().text().then(function (t) {
              e.res = cut(t); e.sz = t.length; e.t1 = now(); push(e);
            }, function () { push(e); });
          } else { e.sz = len; push(e); }
        }, function (err) { e.s = 0; e.t1 = now(); e.err = String(err); push(e); });
      } catch (_) {}
      return p;
    };
  }

  var X = w.XMLHttpRequest && w.XMLHttpRequest.prototype;
  if (X) {
    var open = X.open, send = X.send, setHeader = X.setRequestHeader;
    X.open = function (m, u) {
      this.__devMonitor = active()
        ? { k: 'xhr', m: String(m).toUpperCase(), u: abs(u), rq: {} } : null;
      return open.apply(this, arguments);
    };
    X.setRequestHeader = function (k, v) {
      if (this.__devMonitor) this.__devMonitor.rq[k] = String(v);
      return setHeader.apply(this, arguments);
    };
    X.send = function (b) {
      var x = this, e = x.__devMonitor;
      if (e) {
        e.t0 = now(); e.pg = here(); e.ic = ic(); e.rb = bodyText(b);
        // Nhận xong tiêu đề phản hồi (chờ máy chủ xong, bắt đầu tải về).
        x.addEventListener('readystatechange', function () {
          if (x.readyState === 2 && !e.th) e.th = now();
        });
        x.addEventListener('loadend', function () {
          e.t1 = now(); e.s = x.status;
          try {
            var t = x.responseType === '' || x.responseType === 'text'
              ? x.responseText
              : (x.responseType === 'json' ? JSON.stringify(x.response) : null);
            if (t != null) { e.res = cut(t); e.sz = t.length; }
          } catch (_) {}
          try {
            var rs = {};
            (x.getAllResponseHeaders() || '').trim().split(/[\r\n]+/).forEach(function (l) {
              var i = l.indexOf(':');
              if (i > 0) rs[l.slice(0, i).trim()] = l.slice(i + 1).trim();
            });
            e.rs = rs;
          } catch (_) {}
          push(e);
        });
      }
      return send.apply(this, arguments);
    };
  }

  // navigator.sendBeacon: gửi rồi quên — không có phản hồi.
  var nav = w.navigator;
  if (nav && typeof nav.sendBeacon === 'function') {
    var beacon = nav.sendBeacon;
    nav.sendBeacon = function (u, d) {
      var ok = beacon.apply(this, arguments);
      if (active()) {
        var t = now();
        push({ k: 'beacon', m: 'POST', u: abs(u), pg: here(), ic: ic(), t0: t, t1: t,
          s: -1, rb: bodyText(d), err: ok ? undefined : 'sendBeacon: false' });
      }
      return ok;
    };
  }

  // WebSocket: một bản ghi khi kết nối; khi đóng thêm một bản ghi kèm 50
  // tin nhắn gửi / nhận gần nhất.
  var WS = w.WebSocket;
  if (WS) {
    var WrappedWS = function (u, protocols) {
      var ws = protocols === undefined ? new WS(u) : new WS(u, protocols);
      if (!active()) return ws;
      var e = { u: abs(u), pg: here(), t0: now(), log: [], opened: false };
      var note = function (dir, d) {
        if (e.log.length >= 50) e.log.shift();
        e.log.push({ dir: dir, ms: Math.round(now() - e.t0),
          data: typeof d === 'string' ? d.slice(0, 2000) : '[binary]' });
      };
      ws.addEventListener('open', function () {
        e.opened = true;
        push({ k: 'ws', m: 'WS', u: e.u, pg: e.pg, t0: e.t0, t1: now(), s: 101 });
      });
      ws.addEventListener('message', function (ev) { note('in', ev.data); });
      var wsSend = ws.send;
      ws.send = function (d) { note('out', d); return wsSend.apply(ws, arguments); };
      ws.addEventListener('close', function (ev) {
        var t1 = now();
        push(e.opened
          ? { k: 'ws', m: 'WS', u: e.u, pg: e.pg, t0: e.t0, t1: t1, s: 101,
              res: JSON.stringify({ closeCode: ev.code, reason: ev.reason, messages: e.log }) }
          : { k: 'ws', m: 'WS', u: e.u, pg: e.pg, t0: e.t0, t1: t1, s: 0,
              err: 'WebSocket ' + ev.code + (ev.reason ? ' ' + ev.reason : '') });
      });
      return ws;
    };
    WrappedWS.prototype = WS.prototype;
    ['CONNECTING', 'OPEN', 'CLOSING', 'CLOSED'].forEach(function (k) { WrappedWS[k] = WS[k]; });
    w.WebSocket = WrappedWS;
  }

  // EventSource: một bản ghi khi kết nối được (hoặc lỗi trước khi kết nối).
  var ES = w.EventSource;
  if (ES) {
    var WrappedES = function (u, cfg) {
      var es = cfg === undefined ? new ES(u) : new ES(u, cfg);
      if (!active()) return es;
      var e = { u: abs(u), pg: here(), t0: now(), done: false };
      es.addEventListener('open', function () {
        if (e.done) return; e.done = true;
        push({ k: 'sse', m: 'SSE', u: e.u, pg: e.pg, t0: e.t0, t1: now(), s: 200 });
      });
      es.addEventListener('error', function () {
        if (e.done) return; e.done = true;
        push({ k: 'sse', m: 'SSE', u: e.u, pg: e.pg, t0: e.t0, t1: now(), s: 0,
          err: 'EventSource error' });
      });
      return es;
    };
    WrappedES.prototype = ES.prototype;
    ['CONNECTING', 'OPEN', 'CLOSED'].forEach(function (k) { WrappedES[k] = ES[k]; });
    w.EventSource = WrappedES;
  }
  return M;
}
''';

  /// Chèn lúc trang bắt đầu tải, vào mọi khung (iOS `WKUserScript`, Android
  /// `addDocumentStartJavaScript`). Chỉ bọc khi kênh đẩy của monitor có mặt.
  static const String hookScript =
      '(function () {\n$_install\n__devMonitorInstall(false);\n})();';

  /// Tắt ghi trong trang đang mở (khi HUD / dashboard ẩn).
  static const String offScript =
      'window.__devMonitor && (window.__devMonitor.on = false); void 0;';

  /// Đọc định kỳ (chạy ở khung chính): bọc nếu chưa bọc (trang mở trước khi
  /// monitor bật), lấy bản ghi trong hàng đợi, tên màn, và từ Resource Timing
  /// của trình duyệt những yêu cầu fetch / XHR bắt đầu TRƯỚC khi kịp bọc
  /// cùng yêu cầu tải trang (chỉ có URL, thời gian, kích thước; mã trạng thái
  /// nếu trình duyệt hỗ trợ). `b` = trang đang đẩy qua kênh (đọc thưa hơn).
  static const String pollScript =
      '''
(function () {
$_install
  var w = window, P = w.performance;
  var M = __devMonitorInstall(true);
  var T0 = (P && (P.timeOrigin || (P.timing && P.timing.navigationStart))) || 0;
  M.flush();
  try { var ct = M.title(); if (ct) M.titles[location.href] = ct; } catch (_) {}
  var titles = M.titles; M.titles = {};
  var out = M.q; M.q = [];
  var res = [];
  try {
    if (!M.nav) {
      M.nav = true;
      var n = P.getEntriesByType('navigation')[0];
      // Trình duyệt không cho biết phương thức của yêu cầu tải trang.
      if (n) res.push({ k: 'doc', m: '', u: n.name, pg: n.name, t0: T0 + n.startTime,
        t1: T0 + (n.responseEnd || n.duration), s: n.responseStatus || -1,
        sz: n.transferSize || n.encodedBodySize || 0 });
    }
    var es = P.getEntriesByType('resource');
    for (var i = M.seen; i < es.length; i++) {
      var r = es[i];
      if ((r.initiatorType === 'fetch' || r.initiatorType === 'xmlhttprequest' ||
           r.initiatorType === 'beacon') && r.startTime < M.hookAt) {
        res.push({ k: 'early', m: '', u: r.name, pg: M.hookHref, t0: T0 + r.startTime,
          t1: T0 + r.responseEnd, s: r.responseStatus || -1,
          sz: r.transferSize || r.encodedBodySize || 0 });
      }
    }
    M.seen = es.length;
  } catch (_) {}
  var b = false;
  try { b = !!((w.webkit && w.webkit.messageHandlers && w.webkit.messageHandlers.__devMonitor) || w.__devMonitorBridge); } catch (_) {}
  return JSON.stringify({ page: location.href, titles: titles, a: out, r: res, b: b });
})()
''';
}
