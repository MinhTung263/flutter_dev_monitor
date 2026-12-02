/// Lúc nào trong vòng đời màn một API được gọi.
enum ApiTrigger {
  /// Lúc màn đang khởi tạo: `onInit`, `initState`, `didChangeDependencies`,
  /// hoặc trước khi màn vẽ xong khung hình đầu.
  init,

  /// Sau khung hình đầu, người dùng chưa thao tác: `onReady`,
  /// `addPostFrameCallback`…
  ready,

  /// Do người dùng thao tác (chạm, cuộn, kéo tải lại…).
  action,
}

/// Nơi gọi một API, đọc từ stack mà Dio chụp ngay tại chỗ gọi
/// (`RequestOptions.sourceStackTrace`).
///
/// Thuần Dart, không phụ thuộc Flutter → test được độc lập.
class ApiOrigin {
  /// Hàm của app gọi API gần nhất, dạng `Class.method` (`unknown` nếu không
  /// đọc được).
  final String caller;

  /// Chuỗi hàm của app từ ngoài vào trong, tối đa [maxChain] bước, ví dụ
  /// `['HomeController.onInit', 'loadData']`.
  final List<String> chain;

  /// Giai đoạn đọc được từ stack; `null` nếu stack không cho biết (khi đó
  /// dựa vào thời điểm gọi).
  final ApiTrigger? lifecycle;

  const ApiOrigin({
    required this.caller,
    this.chain = const [],
    this.lifecycle,
  });

  static const ApiOrigin unknown = ApiOrigin(caller: 'unknown');

  /// Chuỗi gọi để hiển thị: `HomeController.onInit → loadData` (bỏ tên lớp
  /// lặp lại ở các bước sau).
  String get chainLabel {
    if (chain.isEmpty) return caller;
    final parts = <String>[];
    String? prevClass;
    for (final step in chain) {
      final dot = step.lastIndexOf('.');
      final cls = dot > 0 ? step.substring(0, dot) : null;
      parts.add(
        cls != null && cls == prevClass ? step.substring(dot + 1) : step,
      );
      prevClass = cls;
    }
    return parts.join(' → ');
  }

  static const int maxChain = 3;

  /// `#12   HomeController.onInit (package:app/home.dart:20:5)`
  static final RegExp _frame = RegExp(r'^#\d+\s+(.+?)\s+\((.*)\)\s*$');
  static final RegExp _frameIndex = RegExp(r'^#\d+\s+');

  static const _initMethods = {
    'onInit',
    'initState',
    'didChangeDependencies',
    'onStart',
  };
  static const _readyMethods = {'onReady'};

  /// Khung stack của `SchedulerBinding.handleDrawFrame` tại chỗ gọi callback
  /// lúc DỰNG khung hình (build / layout) và chỗ gọi callback SAU khung hình
  /// (`addPostFrameCallback`). Monitor tự học lúc chạy (xem
  /// `FramePhaseProbe`) bằng cách chụp stack trong callback của chính nó:
  /// địa chỉ trả về ở hai chỗ này giống hệt với mọi callback, nên nhận ra
  /// được cả khi stack chỉ còn địa chỉ (bản build `--obfuscate`
  /// `--split-debug-info`).
  static Set<String> buildFrameSites = {};
  static Set<String> postFrameSites = {};

  /// Nội dung một khung stack, bỏ số thứ tự `#12` — dùng để so khớp.
  static String? frameToken(String line) {
    final t = line.trim();
    if (!t.startsWith('#')) return null;
    final token = t.replaceFirst(_frameIndex, '');
    return token.isEmpty ? null : token;
  }

  static ApiOrigin parse(String trace) {
    String? caller;
    final userFrames = <String>[];
    ApiTrigger? lifecycle;

    for (final line in trace.split('\n')) {
      final token = frameToken(line);
      if (token == null) continue;

      // Đọc từ trên xuống: khung gần chỗ gọi nhất quyết định.
      if (lifecycle == null) {
        if (postFrameSites.contains(token)) {
          lifecycle = ApiTrigger.ready;
        } else if (buildFrameSites.contains(token)) {
          lifecycle = ApiTrigger.init;
        }
      }

      final m = _frame.firstMatch(line.trim());
      if (m == null) continue; // stack chỉ có địa chỉ: không có tên hàm
      final fn = m.group(1)!;
      lifecycle ??= _lifecycleOf(fn);

      if (!_isFramework(m.group(2)!)) {
        final name = _clean(fn);
        if (name.isNotEmpty &&
            (userFrames.isEmpty || userFrames.last != name)) {
          caller ??= name;
          if (userFrames.length < 8) userFrames.add(name);
        }
      }
    }

    if (caller == null && lifecycle == null) return unknown;
    final chain = userFrames.reversed.toList();
    return ApiOrigin(
      caller: caller ?? 'unknown',
      chain: chain.length > maxChain
          ? chain.sublist(chain.length - maxChain)
          : chain,
      lifecycle: lifecycle,
    );
  }

  /// Giai đoạn mà tên hàm [fn] cho biết:
  /// - hàm vòng đời gọi trực tiếp (không phải closure bên trong nó);
  /// - đang dựng widget (`buildScope`) → init;
  /// - callback khung hình (`_invokeFrameCallback`, khi chưa học được
  ///   [postFrameSites]) → ready.
  static ApiTrigger? _lifecycleOf(String fn) {
    if (fn.contains('<anonymous closure>')) return null;
    final method = fn.split('.').last;
    if (_initMethods.contains(method)) return ApiTrigger.init;
    if (_readyMethods.contains(method)) return ApiTrigger.ready;
    if (fn == 'BuildOwner.buildScope') return ApiTrigger.init;
    if (fn == 'SchedulerBinding._invokeFrameCallback') {
      return ApiTrigger.ready;
    }
    return null;
  }

  static bool _isFramework(String location) =>
      location.startsWith('dart:') ||
      location.startsWith('package:flutter/') ||
      location.startsWith('package:dio/') ||
      location.startsWith('package:get/') ||
      // Thư viện quản lý state / DI: khung của chúng không phải "nơi gọi".
      location.startsWith('package:bloc/') ||
      location.startsWith('package:flutter_bloc/') ||
      location.startsWith('package:provider/') ||
      location.startsWith('package:riverpod/') ||
      location.startsWith('package:flutter_riverpod/') ||
      location.startsWith('package:hooks_riverpod/') ||
      location.startsWith('package:flutter_hooks/') ||
      location.startsWith('package:mobx/') ||
      location.startsWith('package:flutter_mobx/') ||
      location.startsWith('package:get_it/') ||
      location.startsWith('package:rxdart/') ||
      location.startsWith('package:nested/') ||
      location.startsWith('package:fake_async/') ||
      location.startsWith('package:stack_trace/') ||
      location.startsWith('package:flutter_dev_monitor/') ||
      location.startsWith('package:flutter_test/') ||
      location.startsWith('package:test_api/');

  static String _clean(String fn) => fn
      .replaceAll('.<anonymous closure>', '')
      .replaceAll('<anonymous closure>', 'λ')
      .replaceFirst(RegExp(r'^new '), '');
}
