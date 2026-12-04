import 'dart:collection';

import '../../core/l10n/monitor_strings.dart';
import '../services/api_origin.dart';
import '../services/status_meaning.dart';
import '../services/web_pages.dart';
import '../services/web_trackers.dart';
import '../services/request_kind.dart';

export '../services/api_origin.dart' show ApiOrigin, ApiTrigger;
export '../services/web_pages.dart' show WebPages;
export '../services/request_kind.dart' show RequestKind;

/// Nội dung body request/response của một log — dùng CHUNG giữa các bản sao
/// [ApiLogItem.copyWith] (gộp log trùng) để giải phóng một lần là áp dụng cho
/// mọi bản sao. Body chỉ mã hoá thành chuỗi khi có người đọc.
class _LogBodies {
  _LogBodies({
    String? request,
    String? Function()? requestBuilder,
    String? response,
    String? Function()? responseBuilder,
    this.rawBytes = 0,
  }) : _request = request,
       _requestBuilder = requestBuilder,
       _response = response,
       _responseBuilder = responseBuilder;

  String? _request;
  String? Function()? _requestBuilder;
  String? _response;
  String? Function()? _responseBuilder;
  bool released = false;

  /// Kích thước response trên dây (byte) — để ước lượng RAM khi monitor còn
  /// giữ dữ liệu gốc chưa mã hoá.
  final int rawBytes;

  /// Ước lượng RAM (byte) mà riêng monitor đang giữ cho body này.
  int get retainedBytes {
    if (released) return 0;
    var b = 0;
    // Chuỗi Dart: tối đa 2 byte/ký tự (tiếng Việt có dấu → UTF-16).
    if (_request != null) b += _request!.length * 2;
    if (_response != null) b += _response!.length * 2;
    // Còn giữ dữ liệu response gốc (Map/List đã parse) → trên heap thường
    // gấp ~3 lần kích thước JSON trên dây.
    if (_response == null && _responseBuilder != null) b += rawBytes * 3;
    return b;
  }

  bool get hasContent =>
      _request != null ||
      _requestBuilder != null ||
      _response != null ||
      _responseBuilder != null;

  String? get request {
    final b = _requestBuilder;
    if (_request == null && b != null) {
      _request = b();
      _requestBuilder = null;
    }
    return _request;
  }

  String? get response {
    final b = _responseBuilder;
    if (_response == null && b != null) {
      _response = b();
      _responseBuilder = null;
    }
    return _response;
  }

  /// Bỏ nội dung (và tham chiếu tới dữ liệu gốc của request/response) để GC
  /// thu hồi RAM.
  void release() {
    if (!hasContent) return;
    _request = _response = ApiLogItem.releasedBodyNote;
    _requestBuilder = _responseBuilder = null;
    released = true;
  }
}

/// Nơi gọi API (tên hàm + giai đoạn vòng đời), tính một lần khi được đọc
/// lần đầu; dùng chung giữa các bản sao [ApiLogItem.copyWith].
///
/// Interceptor chỉ giữ tham chiếu tới stack Dio đã chụp sẵn (không tốn gì);
/// việc chuyển stack thành chuỗi rồi phân tích chỉ chạy khi có người xem.
class _LazyOrigin {
  _LazyOrigin(this._fallback, this._builder, this._trace);

  final String _fallback;
  String Function()? _builder;
  StackTrace? _trace;
  ApiOrigin? _origin;

  ApiOrigin get value {
    final cached = _origin;
    if (cached != null) return cached;
    var origin = ApiOrigin.unknown;
    try {
      final trace = _trace;
      if (trace != null) origin = ApiOrigin.parse(trace.toString());
      if (origin.caller == 'unknown') {
        final b = _builder;
        final name = b != null ? b() : _fallback;
        origin = ApiOrigin(
          caller: name,
          chain: origin.chain,
          lifecycle: origin.lifecycle,
        );
      }
    } catch (_) {}
    _trace = null;
    _builder = null;
    return _origin = origin;
  }
}

/// Represents a single captured API request and response log.
class ApiLogItem {
  static int _nextId = 1;

  /// Unique identifier for this log item, stable across deduping and updates.
  final int id;

  /// Label for request triggered during screen initialization.
  static const String phaseInit = 'OPEN';

  /// Label for request triggered by user actions on the screen.
  static const String phaseRefresh = 'ACTION';

  /// Mã trạng thái không biết (yêu cầu của webview chỉ đọc được từ
  /// Resource Timing của trình duyệt) — hiển thị "—", không tính là lỗi.
  static const int statusUnknown = -1;

  /// Yêu cầu do trang web trong WebView tự gọi (không qua Dio).
  final bool isWeb;

  /// Màn web (trang trong WebView) đã gọi yêu cầu này — khoá của
  /// [WebPages]; `null` với API của app.
  final String? webPage;

  /// Tên dịch vụ thống kê (Google Analytics…) nếu đây là yêu cầu gửi thống
  /// kê, không phải API nghiệp vụ; `null` nếu không phải.
  late final String? trackerName = WebTrackers.nameOf(url, web: isWeb);

  bool get isTracker => trackerName != null;

  /// Nguồn bản ghi của WebView: `fetch`, `xhr`, `early`, `doc`, `beacon`,
  /// `ws`, `sse`; `null` với API của app.
  final String? webSource;

  /// Số lần người dùng thao tác TRONG trang web (chạm, gõ, cuộn) tính tới
  /// lúc yêu cầu bắt đầu: 0 = trang tự tải (Sẵn sàng), n = do lần thao tác
  /// thứ n gây ra (Thao tác). Chỉ có với yêu cầu của WebView.
  final int webInteraction;

  /// Chia nhỏ thời gian (ms), `null` nếu không đo được:
  /// * [waitMs]: từ lúc gửi tới khi nhận byte phản hồi đầu tiên (mạng +
  ///   máy chủ xử lý);
  /// * [downloadMs]: tải phần còn lại của phản hồi;
  /// * [appMs]: SAU khi tải xong, app xử lý trước khi kết quả tới tay code
  ///   gọi API (giải mã JSON trên luồng UI, các interceptor khác). Không
  ///   tính vào [duration].
  final int? waitMs;
  final int? downloadMs;
  final int? appMs;

  /// API nghiệp vụ hay thứ khác (thống kê, tệp tĩnh, kết nối, tải trang).
  late final RequestKind kind = RequestKinds.classify(
    url: url,
    method: method,
    isTracker: isTracker,
    source: isWeb ? (webSource ?? 'fetch') : null,
    responseHeaders: responseHeaders,
  );

  /// Chỉ API nghiệp vụ mới tính vào thời gian tải / chu kỳ thao tác.
  bool get isApi => kind == RequestKind.api;

  /// Tên màn web để hiển thị (tên trang tự khai, không có thì đường dẫn).
  String? get webPageLabel {
    final p = webPage;
    return p == null ? null : WebPages.labelOf(p);
  }

  /// The complete endpoint URL of the request.
  final String url;

  /// The HTTP method used (e.g., GET, POST).
  final String method;

  /// The response status code.
  final int statusCode;

  /// The duration of the request in milliseconds.
  final int duration;

  /// The total size of the response payload in bytes.
  final int _responseBytes;

  /// The screen route name where this request originated.
  final String screen;

  /// The exact timestamp when this request was recorded.
  final DateTime timestamp;

  /// The name of the calling method/class in the stack trace.
  ///
  /// Tính LƯỜI: interceptor chỉ chụp [StackTrace] (rẻ); việc chuyển stack
  /// thành chuỗi rồi tách tên hàm (tốn CPU trên luồng UI) chỉ chạy khi có
  /// người đọc — tức khi mở dashboard / tìm kiếm.
  String get callerName => _origin.value.caller;
  final _LazyOrigin _origin;

  /// Nơi gọi API: chuỗi hàm của app và giai đoạn đọc được từ stack.
  ApiOrigin get origin => _origin.value;

  /// Request bắt đầu khi màn mới mở chưa vẽ xong khung hình đầu.
  final bool startedBeforeFirstFrame;

  /// Giai đoạn gọi API: **Init** / **Ready** chia nhỏ phần LOAD theo stack
  /// (không đọc được thì theo thời điểm so với khung hình đầu); **Action** là
  /// phần INTERACTION. Chốt theo lúc API BẮT ĐẦU gọi — API chạy lâu vẫn giữ
  /// đúng giai đoạn.
  /// Stack không cho biết giai đoạn (gọi từ Timer / then / stream, sau một
  /// `await`…) → Init / Ready đang ĐOÁN theo thời điểm gọi.
  bool get triggerInferred =>
      !isWeb && phase != phaseRefresh && origin.lifecycle == null;

  ApiTrigger get trigger {
    if (phase == phaseRefresh) return ApiTrigger.action;
    // Trang web tải sau khi WebView đã hiện ra.
    if (isWeb) return ApiTrigger.ready;
    return origin.lifecycle ??
        (startedBeforeFirstFrame ? ApiTrigger.init : ApiTrigger.ready);
  }

  /// The phase of the request log ('OPEN' or 'ACTION').
  final String phase;

  /// The number of repeated calls for deduplication.
  final int callCount;

  /// The refresh loop sequence number.
  final int refreshCycle;

  /// Flat map of the query parameters sent.
  final Map<String, String> queryParams;

  /// Flat map of the request headers sent.
  final Map<String, String> requestHeaders;

  /// Body content of the request, if any (lazily encoded on first read).
  String? get requestBody => _bodies.request;

  /// Flat map of the response headers received.
  final Map<String, String> responseHeaders;

  final _LogBodies _bodies;

  /// Body content of the response, if any (lazily encoded on first read).
  String? get responseBody => _bodies.response;

  /// Body đã được giải phóng để tiết kiệm RAM (xem [bodyRetentionLimit]).
  bool get isBodyReleased => _bodies.released;

  /// The total size of the response payload in bytes.
  int get responseBytes {
    if (_responseBytes > 0) return _responseBytes;
    final cached = _bodies._response;
    if (cached != null && !_bodies.released) return cached.length;
    return 0;
  }

  /// Nội dung hiển thị thay cho body đã giải phóng.
  static String get releasedBodyNote => LocaleKeys.apiReleasedBodyNote.tr;

  /// Số log gần nhất còn giữ body; 0 = giữ tất cả. DevMonitor đặt giá trị nhỏ
  /// khi overlay/dashboard đang ẩn (bản prod/staging): giữ body của mọi request
  /// nghĩa là giữ nguyên dữ liệu response đã parse (danh sách sản phẩm, bảng
  /// giá...) trong RAM — tăng áp lực GC, dễ hết RAM trên máy POS yếu.
  static int get bodyRetentionLimit => _bodyRetentionLimit;
  static int _bodyRetentionLimit = 0;
  static set bodyRetentionLimit(int value) {
    _bodyRetentionLimit = value < 0 ? 0 : value;
    _trimRetained();
  }

  static final Queue<_LogBodies> _retained = Queue<_LogBodies>();

  static void _retain(_LogBodies bodies) {
    if (!bodies.hasContent) return;
    _retained.addLast(bodies);
    _trimRetained();
  }

  /// Ước lượng RAM (byte) mà monitor đang giữ cho body của các log — để trừ
  /// ra khỏi RAM của app (số đo không bị cộng phần của monitor).
  static int estimateRetainedBytes() {
    var total = 0;
    for (final b in _retained) {
      total += b.retainedBytes;
    }
    return total;
  }

  static void _trimRetained() {
    final limit = _bodyRetentionLimit;
    if (limit == 0) {
      // Giữ tất cả: hàng đợi chỉ cần đủ để cắt khi chuyển sang chế độ ẩn —
      // tránh hàng đợi phình vô hạn khi DevMonitor mở lâu.
      while (_retained.length > 2000) {
        _retained.removeFirst();
      }
      return;
    }
    while (_retained.length > limit) {
      _retained.removeFirst().release();
    }
  }

  static final RegExp _statusCodeRegExp = RegExp(r'^[1-5][0-9]{2}$');

  /// Creates a new [ApiLogItem] log entry.
  ApiLogItem({
    int? id,
    required this.url,
    required this.method,
    required this.statusCode,
    required this.duration,
    required this.screen,
    required this.timestamp,
    int responseBytes = 0,
    String callerName = 'unknown',
    String Function()? callerNameBuilder,
    StackTrace? sourceStackTrace,
    this.startedBeforeFirstFrame = false,
    this.isWeb = false,
    this.webPage,
    this.webSource,
    this.webInteraction = 0,
    this.waitMs,
    this.downloadMs,
    this.appMs,
    this.phase = phaseInit,
    this.callCount = 1,
    this.refreshCycle = 0,
    this.queryParams = const {},
    this.requestHeaders = const {},
    String? requestBody,
    String? Function()? requestBodyBuilder,
    this.responseHeaders = const {},
    String? responseBody,
    String? Function()? responseBodyBuilder,
  }) : id = id ?? _nextId++,
       _origin = _LazyOrigin(callerName, callerNameBuilder, sourceStackTrace),
       _responseBytes = responseBytes,
       _bodies = _LogBodies(
         request: requestBody,
         requestBuilder: requestBody == null ? requestBodyBuilder : null,
         response: responseBody,
         responseBuilder: responseBody == null ? responseBodyBuilder : null,
         rawBytes: responseBytes,
       ) {
    _retain(_bodies);
  }

  ApiLogItem._copy({
    required this.id,
    required this.url,
    required this.method,
    required this.statusCode,
    required this.duration,
    required this.screen,
    required this.timestamp,
    required int responseBytes,
    required _LazyOrigin origin,
    required this.startedBeforeFirstFrame,
    required this.isWeb,
    required this.webPage,
    required this.webSource,
    required this.webInteraction,
    required this.waitMs,
    required this.downloadMs,
    required this.appMs,
    required this.phase,
    required this.callCount,
    required this.refreshCycle,
    required this.queryParams,
    required this.requestHeaders,
    required this.responseHeaders,
    required _LogBodies bodies,
  }) : _origin = origin,
       _responseBytes = responseBytes,
       _bodies = bodies;

  /// Whether the request completed successfully (status 200-299).
  /// 1xx: WebSocket đã kết nối (101) của trang trong WebView.
  bool get isSuccess =>
      statusCode == statusUnknown || (statusCode >= 100 && statusCode < 300);

  /// Mã trạng thái để hiển thị: "—" khi không biết, "ERR" khi lỗi mạng.
  String get statusText => statusCode == statusUnknown
      ? '—'
      : (statusCode > 0 ? '$statusCode' : 'ERR');

  /// Câu báo lỗi máy chủ trả về (chỉ với API lỗi), đọc một lần rồi nhớ.
  late final String? errorMessage = isSuccess
      ? null
      : StatusMeaning.serverMessage(responseBody);

  /// Whether the request duration exceeded 1000 milliseconds.
  bool get isSlow => duration > 1000;

  /// Whether this request was categorized as an ACTION phase log.
  bool get isRefresh => phase == phaseRefresh;

  /// Whether this log has a valid non-unknown caller name.
  bool get hasCallerName => callerName.isNotEmpty && callerName != 'unknown';

  /// Whether this log grouping has more than 1 call.
  bool get hasMultipleCalls => callCount > 1;

  /// Whether the response has a size greater than 0.
  bool get hasResponseSize => responseBytes > 0;

  /// The formatted size string of the response payload (e.g. KB, MB).
  String get responseSizeFormatted {
    if (responseBytes <= 0) return '';
    if (responseBytes < 1024) return '${responseBytes}B';
    if (responseBytes < 1024 * 1024) {
      return '${(responseBytes / 1024).toStringAsFixed(1)}KB';
    }
    return '${(responseBytes / (1024 * 1024)).toStringAsFixed(2)}MB';
  }

  /// Returns a copy of this log with updated fields.
  ApiLogItem copyWith({
    int? id,
    int? statusCode,
    int? duration,
    int? responseBytes,
    int? callCount,
    String? phase,
    int? refreshCycle,
    DateTime? timestamp,
    String? screen,
    Map<String, String>? queryParams,
    Map<String, String>? requestHeaders,
    String? requestBody,
    Map<String, String>? responseHeaders,
    String? responseBody,
  }) {
    // Dùng CHUNG body với bản gốc (không mã hoá lại, giải phóng một lần là
    // áp dụng cho mọi bản sao); chỉ tạo body mới khi truyền body khác vào.
    final _LogBodies bodies;
    if (requestBody == null && responseBody == null) {
      bodies = _bodies;
    } else {
      bodies = _LogBodies(
        request: requestBody ?? _bodies._request,
        requestBuilder: requestBody == null ? _bodies._requestBuilder : null,
        response: responseBody ?? _bodies._response,
        responseBuilder: responseBody == null ? _bodies._responseBuilder : null,
      );
      _retain(bodies);
    }
    return ApiLogItem._copy(
      id: id ?? this.id,
      url: url,
      method: method,
      statusCode: statusCode ?? this.statusCode,
      duration: duration ?? this.duration,
      responseBytes: responseBytes ?? this.responseBytes,
      screen: screen ?? this.screen,
      timestamp: timestamp ?? this.timestamp,
      origin: _origin,
      startedBeforeFirstFrame: startedBeforeFirstFrame,
      isWeb: isWeb,
      webPage: webPage,
      webSource: webSource,
      webInteraction: webInteraction,
      waitMs: waitMs,
      downloadMs: downloadMs,
      appMs: appMs,
      phase: phase ?? this.phase,
      callCount: callCount ?? this.callCount,
      refreshCycle: refreshCycle ?? this.refreshCycle,
      queryParams: queryParams ?? this.queryParams,
      requestHeaders: requestHeaders ?? this.requestHeaders,
      responseHeaders: responseHeaders ?? this.responseHeaders,
      bodies: bodies,
    );
  }

  /// Checks whether this log matches a given search query string.
  /// Handles HTTP method filtering (e.g. searching 'get' only matches GET requests),
  /// status code filtering (e.g. '200', '404'), and URL/caller text search.
  bool matchesQuery(String rawQuery) {
    final query = rawQuery.trim().toLowerCase();
    if (query.isEmpty) return true;

    const httpMethods = {
      'get',
      'post',
      'put',
      'delete',
      'patch',
      'head',
      'options',
    };

    final itemMethod = method.toLowerCase();

    // 1. If query is an exact HTTP method (e.g. "get", "post", "put", "delete")
    // User intends to filter by HTTP method only!
    if (httpMethods.contains(query)) {
      return itemMethod == query;
    }

    // 2. If query starts with an HTTP method followed by a space (e.g. "get /orders", "post auth")
    final spaceIdx = query.indexOf(' ');
    if (spaceIdx > 0) {
      final firstWord = query.substring(0, spaceIdx);
      if (httpMethods.contains(firstWord)) {
        if (itemMethod != firstWord) return false;
        final restQuery = query.substring(spaceIdx + 1).trim();
        if (restQuery.isEmpty) return true;
        return url.toLowerCase().contains(restQuery) ||
            statusCode.toString().contains(restQuery) ||
            callerName.toLowerCase().contains(restQuery);
      }
    }

    // 3. If query is a 3-digit HTTP status code (e.g. "200", "404", "500")
    if (_statusCodeRegExp.hasMatch(query)) {
      return statusCode.toString() == query ||
          url.toLowerCase().contains(query);
    }

    // 4. General search across URL, status code, or caller
    final urlMatch = url.toLowerCase().contains(query);
    final statusMatch = statusCode.toString().contains(query);
    final callerMatch = callerName.toLowerCase().contains(query);
    final pageMatch =
        webPage != null &&
        (webPage!.toLowerCase().contains(query) ||
            (webPageLabel ?? '').toLowerCase().contains(query));

    return urlMatch || statusMatch || callerMatch || pageMatch;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ApiLogItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
