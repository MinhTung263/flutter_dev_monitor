import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/entities/api_log_item.dart';
import '../../../domain/services/param_volatility.dart';
import '../../../domain/services/status_meaning.dart';
import '../../../core/l10n/monitor_strings.dart';
import '../../../core/utils/json_pretty.dart';
import '../../../core/constants/monitor_constants.dart';
import '../../controllers/monitor_controller.dart';
import '../../theme/monitor_theme.dart';
import '../common/glass.dart';
import '../common/monitor_text.dart';
import '../common/monitor_theme_scope.dart';
import '../common/responsive_dialog_wrapper.dart';
import 'api_trigger_label.dart';

part 'api_log_rows.dart';
part 'api_log_expanded.dart';
part 'api_log_curl.dart';
part 'api_log_params.dart';
part 'api_log_contents.dart';
part 'api_log_copy_sheet.dart';
part 'api_log_shared_widgets.dart';
part 'api_detail_page.dart';

/// Xem [apiTriggerLabel].
String _triggerLabel(ApiLogItem l, {bool withWebPage = true}) =>
    apiTriggerLabel(l, withWebPage: withWebPage);

String _extractCleanPath(String rawUrl) {
  try {
    final uri = Uri.parse(rawUrl);
    return uri.path.isNotEmpty ? uri.path : rawUrl;
  } catch (_) {
    final idx = rawUrl.indexOf('?');
    return idx >= 0 ? rawUrl.substring(0, idx) : rawUrl;
  }
}

Map<String, String> _extractEffectiveQueryParams(ApiLogItem log) {
  if (log.queryParams.isNotEmpty) return log.queryParams;
  try {
    final uri = Uri.parse(log.url);
    if (uri.queryParameters.isNotEmpty) {
      return uri.queryParameters;
    }
  } catch (_) {}
  return const {};
}

void _flattenJsonIntoMap(
  dynamic value,
  String prefix,
  Map<String, String> out, {
  int depth = 0,
}) {
  if (value == null) {
    out[prefix] = 'null';
    return;
  }
  if (depth < 3 && value is Map) {
    if (value.isEmpty) {
      out[prefix] = '{}';
      return;
    }
    value.forEach((k, v) {
      final nextKey = prefix.isEmpty ? k.toString() : '$prefix.$k';
      _flattenJsonIntoMap(v, nextKey, out, depth: depth + 1);
    });
    return;
  }
  if (depth < 2 &&
      value is List &&
      value.isNotEmpty &&
      value.length <= 4 &&
      value.every((e) => e is Map)) {
    for (int i = 0; i < value.length; i++) {
      final nextKey = '$prefix[$i]';
      _flattenJsonIntoMap(value[i], nextKey, out, depth: depth + 1);
    }
    return;
  }
  if (value is Map || value is List) {
    out[prefix] = jsonEncode(value);
  } else {
    out[prefix] = value.toString();
  }
}

Map<String, String> _extractBodyMapParams(ApiLogItem log) {
  final raw = log.requestBody;
  if (raw == null || raw.isEmpty) return const {};
  final trimmed = raw.trim();
  if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final Map<dynamic, dynamic> targetMap =
            (decoded['@type'] == 'FormData' && decoded['@fields'] is Map)
            ? decoded['@fields'] as Map
            : decoded;
        final result = <String, String>{};
        _flattenJsonIntoMap(targetMap, '', result);
        return result;
      }
    } catch (_) {}
  } else if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is List) {
        final result = <String, String>{};
        _flattenJsonIntoMap(decoded, 'body', result);
        return result;
      }
    } catch (_) {}
  }
  return const {};
}

/// Params của một log không đổi → tính một lần cho mỗi log (có thể phải
/// jsonDecode body), không tính lại ở mỗi lần vẽ.
final Expando<Map<String, String>> _paramsCache = Expando('params');
final Expando<String> _cleanPathCache = Expando('cleanPath');

String _cleanPathOf(ApiLogItem log) =>
    _cleanPathCache[log] ??= _extractCleanPath(log.url);

Map<String, String> _extractAllParamsMap(ApiLogItem log) =>
    _paramsCache[log] ??= _extractAllParamsMapUncached(log);

Map<String, String> _extractAllParamsMapUncached(ApiLogItem log) {
  final query = _extractEffectiveQueryParams(log);
  final body = _extractBodyMapParams(log);
  if (query.isEmpty && body.isEmpty) {
    if (log.requestBody != null && !_isBlankParam(log.requestBody!)) {
      return {'@body': log.requestBody!.trim()};
    }
    return const {};
  }
  return {...query, ...body};
}

class _ParamDiffEntry {
  final String key;
  final String currentValue;
  final List<({int callIndex, String value, String phase})> otherValues;
  final List<({int callIndex, String value, String phase, bool isCurrent})>
  allCallValues;
  final bool isMissingInCurrent;

  /// Chữ ký / nonce / mốc thời gian đổi ở mọi lần gọi ([ParamVolatility]).
  final bool isVolatile;

  const _ParamDiffEntry({
    required this.key,
    required this.currentValue,
    required this.otherValues,
    required this.allCallValues,
    this.isMissingInCurrent = false,
    this.isVolatile = false,
  });
}

class _SiblingEndpointInfo {
  final List<ApiLogItem> siblings;
  final int currentCallIndex;
  final Set<String> diffKeys;
  final List<_ParamDiffEntry> diffEntries;
  final Map<String, String> sameParams;
  final bool hasDiffCaller;
  final bool hasDiffPhase;

  const _SiblingEndpointInfo({
    required this.siblings,
    required this.currentCallIndex,
    required this.diffKeys,
    required this.diffEntries,
    required this.sameParams,
    required this.hasDiffCaller,
    required this.hasDiffPhase,
  });

  bool get hasMultipleCallsToEndpoint => siblings.length > 1;
  bool get hasParamDiffs => diffEntries.isNotEmpty;

  /// Khác biệt có ý nghĩa (bỏ chữ ký / mốc thời gian đổi mỗi lần gọi).
  List<_ParamDiffEntry> get meaningfulDiffs => [
    for (final e in diffEntries)
      if (!e.isVolatile) e,
  ];

  List<_ParamDiffEntry> get volatileDiffs => [
    for (final e in diffEntries)
      if (e.isVolatile) e,
  ];
}

// ── Cache phân tích "gọi trùng endpoint" ─────────────────────────────────
// Trước đây MỖI dòng API ở MỖI lần vẽ đều quét toàn bộ log (và ở tab Luồng
// còn dựng + sắp xếp lại toàn bộ danh sách) → O(n²) mỗi lần dashboard vẽ lại
// (mỗi API mới, mỗi lần cập nhật RAM). Giờ: nhóm log theo endpoint một lần
// cho mỗi phiên bản danh sách, kết quả từng log được nhớ lại.
Object? _siblingSource;
int _siblingVersion = -1;
List<ApiLogItem> _globalLogsCache = const [];
int _globalLogsVersion = -1;
final Map<String, List<ApiLogItem>> _logsByEndpoint = {};
final Map<int, _SiblingEndpointInfo> _siblingInfoCache = {};

List<ApiLogItem> _currentSiblingSource() {
  final ctrl = MonitorController.instance;
  if (ctrl.apiLogs.isNotEmpty) return ctrl.apiLogs;
  final v = ctrl.apiLogsVersion;
  if (v != _globalLogsVersion) {
    _globalLogsCache = ctrl.globalApiLogs;
    _globalLogsVersion = v;
  }
  return _globalLogsCache;
}

_SiblingEndpointInfo _analyzeSiblingEndpoint(ApiLogItem log) {
  final src = _currentSiblingSource();
  final v = MonitorController.instance.apiLogsVersion;
  if (!identical(src, _siblingSource) || v != _siblingVersion) {
    _siblingSource = src;
    _siblingVersion = v;
    _siblingInfoCache.clear();
    _logsByEndpoint.clear();
    for (final l in src) {
      (_logsByEndpoint['${l.method} ${_cleanPathOf(l)}'] ??= []).add(l);
    }
  }
  return _siblingInfoCache[log.id] ??= _analyzeSiblingEndpointUncached(log);
}

_SiblingEndpointInfo _analyzeSiblingEndpointUncached(ApiLogItem log) {
  final siblingLogs = List<ApiLogItem>.of(
    _logsByEndpoint['${log.method} ${_cleanPathOf(log)}'] ?? const [],
  );

  // Sort oldest -> newest so #1 is the first call, #2 is the second call, etc.
  siblingLogs.sort((a, b) {
    final cmp = a.timestamp.compareTo(b.timestamp);
    if (cmp != 0) return cmp;
    return a.id.compareTo(b.id);
  });

  int currentIdx = siblingLogs.indexWhere((s) => s.id == log.id);
  if (currentIdx < 0) currentIdx = 0;
  final int currentCallNumber = currentIdx + 1;

  if (siblingLogs.length <= 1) {
    return _SiblingEndpointInfo(
      siblings: siblingLogs.isEmpty ? [log] : siblingLogs,
      currentCallIndex: 1,
      diffKeys: const {},
      diffEntries: const [],
      sameParams: _extractAllParamsMap(log),
      hasDiffCaller: false,
      hasDiffPhase: false,
    );
  }

  final List<Map<String, String>> siblingParamMaps = siblingLogs
      .map(_extractAllParamsMap)
      .toList();
  final Map<String, String> currentParams = siblingParamMaps[currentIdx];

  final Set<String> allKeys = {};
  for (final m in siblingParamMaps) {
    allKeys.addAll(m.keys);
  }

  final Set<String> diffKeys = {};
  final List<_ParamDiffEntry> diffEntries = [];
  final Map<String, String> sameParams = {};

  final String notSent = LocaleKeys.apiParamNotSent.tr;
  for (final key in allKeys) {
    final Set<String> distinctVals = {};
    for (final m in siblingParamMaps) {
      distinctVals.add(m[key] ?? notSent);
    }
    if (distinctVals.length > 1) {
      diffKeys.add(key);
      final bool isMissing = !currentParams.containsKey(key);
      final String curVal = currentParams[key] ?? notSent;
      final List<({int callIndex, String value, String phase})> others = [];
      final List<({int callIndex, String value, String phase, bool isCurrent})>
      allVals = [];

      for (int i = 0; i < siblingLogs.length; i++) {
        final sib = siblingLogs[i];
        final v = siblingParamMaps[i][key] ?? notSent;
        allVals.add((
          callIndex: i + 1,
          value: v,
          phase: sib.phase,
          isCurrent: i == currentIdx,
        ));
        if (i != currentIdx && v != curVal) {
          others.add((callIndex: i + 1, value: v, phase: sib.phase));
        }
      }

      diffEntries.add(
        _ParamDiffEntry(
          key: key,
          currentValue: curVal,
          otherValues: others,
          allCallValues: allVals,
          isMissingInCurrent: isMissing,
          isVolatile: ParamVolatility.isVolatile(key, [
            for (final m in siblingParamMaps) m[key],
          ]),
        ),
      );
    } else if (currentParams.containsKey(key)) {
      sameParams[key] = currentParams[key]!;
    }
  }

  final callers = siblingLogs
      .map((s) => s.callerName.trim())
      .where((c) => c.isNotEmpty && c != 'unknown')
      .toSet();
  final phases = siblingLogs.map((s) => s.phase).toSet();

  // Khác biệt có ý nghĩa lên trước, chữ ký đổi mỗi lần gọi xuống cuối.
  final orderedDiffs = [
    for (final e in diffEntries)
      if (!e.isVolatile) e,
    for (final e in diffEntries)
      if (e.isVolatile) e,
  ];

  return _SiblingEndpointInfo(
    siblings: siblingLogs,
    currentCallIndex: currentCallNumber,
    diffKeys: diffKeys,
    diffEntries: orderedDiffs,
    sameParams: sameParams,
    hasDiffCaller: callers.length > 1,
    hasDiffPhase: phases.length > 1,
  );
}

/// Param rỗng / null không có giá trị thông tin trong danh sách → ẩn đi
/// (vẫn xem đủ trong phần chi tiết khi mở rộng).
bool _isBlankParam(String v) {
  final t = v.replaceAll(RegExp(r'\s'), '');
  return t.isEmpty ||
      t == 'null' ||
      t == '""' ||
      t == "''" ||
      t == '{}' ||
      t == '[]';
}

/// Params hiển thị trong danh sách: bỏ giá trị rỗng / null / `{}` / `[]` và
/// param không có tên (body rỗng `{}` từng hiện thành "={}").
Map<String, String> _visibleListParams(Map<String, String> params) => {
  for (final e in params.entries)
    if (e.key.trim().isNotEmpty && !_isBlankParam(e.value)) e.key: e.value,
};

/// Số ký tự tối đa của một giá trị trong dòng danh sách.
const int _listValueMax = 120;

/// Giá trị hiển thị trong dòng danh sách: quá dài thì giữ phần đầu và ghi
/// rõ còn bao nhiêu ký tự (không dùng "…"); xem đủ trong phần chi tiết.
String _listValue(String v, {int max = _listValueMax}) {
  final chars = v.characters;
  if (chars.length <= max) return v;
  final hidden = chars.length - max;
  return '${chars.take(max)} '
      '${LocaleKeys.apiParamMoreChars.trWith({'count': hidden})}';
}

/// Giá trị tối đa (ký tự) của một tham số trong dòng danh sách — đủ để nhận
/// ra, giá trị đầy đủ xem ở phần chi tiết.
const int _rowValueMax = 40;

/// Dòng tham số dưới tên API — gọn để danh sách hiện được nhiều API:
/// * gọi nhiều lần với tham số khác nhau: chỉ các tham số KHÁC thật
///   (`≠n key=giá trị`), không kèm giá trị của các lần khác (xem bảng so
///   sánh trong chi tiết);
/// * còn lại: tối đa 3 tham số, bỏ chữ ký / nonce (msToken, X-Bogus…);
/// * tối đa 2 dòng, giá trị dài thu gọn kèm "+N ký tự", không dùng "…".
Widget? _buildPayloadRow(BuildContext context, ApiLogItem log) {
  final info = _analyzeSiblingEndpoint(log);
  final allParams = _visibleListParams(_extractAllParamsMap(log));
  final diffColor = MonitorColors.diff;

  TextStyle mono(double size, Color color, [FontWeight w = FontWeight.w500]) =>
      TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: MonitorTextStyle.monoFallback,
        fontSize: size,
        color: color,
        fontWeight: w,
      );

  final spans = <InlineSpan>[];
  void gap() {
    if (spans.isNotEmpty) {
      spans.add(TextSpan(text: '   ', style: mono(12.5, diffColor)));
    }
  }

  final meaningful = info.hasMultipleCallsToEndpoint
      ? info.meaningfulDiffs
      : const <_ParamDiffEntry>[];
  String? badge;
  var badgeIsDiff = false;

  if (meaningful.isNotEmpty) {
    badge = '≠${meaningful.length}';
    badgeIsDiff = true;
    for (final d in meaningful.take(3)) {
      gap();
      spans
        ..add(TextSpan(text: '${d.key}=', style: mono(12.5, diffColor)))
        ..add(
          TextSpan(
            text: _listValue(d.currentValue, max: _rowValueMax),
            style: mono(
              12.5,
              d.isMissingInCurrent ? MonitorColors.statusError : diffColor,
              FontWeight.w700,
            ),
          ),
        );
    }
    final more = meaningful.length - 3;
    if (more > 0) {
      gap();
      spans.add(
        TextSpan(
          text: LocaleKeys.apiParamMoreDiffs.trWith({'count': more}),
          style: mono(12, diffColor, FontWeight.w700),
        ),
      );
    }
  } else {
    // Một lần gọi, hoặc các lần gọi giống nhau (chỉ khác chữ ký).
    final volatileKeys = {for (final e in info.volatileDiffs) e.key};
    final entries = [
      for (final e in allParams.entries)
        if (!volatileKeys.contains(e.key) &&
            !ParamVolatility.isSignatureKey(e.key))
          e,
    ];
    if (info.hasMultipleCallsToEndpoint) {
      final other = info.currentCallIndex == 1 ? 2 : 1;
      badge = LocaleKeys.apiParamSameAs.trWith({'index': other});
    }
    for (final e in entries.take(3)) {
      gap();
      spans
        ..add(
          TextSpan(
            text: '${e.key}=',
            style: mono(12.5, MonitorColors.secondaryText),
          ),
        )
        ..add(
          TextSpan(
            text: _listValue(e.value, max: _rowValueMax),
            style: mono(12.5, MonitorColors.primaryText),
          ),
        );
    }
    final more = entries.length - 3;
    if (more > 0) {
      gap();
      spans.add(
        TextSpan(text: '+$more', style: mono(12, MonitorColors.secondaryText)),
      );
    }
    if (spans.isEmpty) {
      if (badge == null) return null;
      spans.add(
        TextSpan(
          text: LocaleKeys.apiNoParams.tr,
          style: mono(12, MonitorColors.secondaryText.withValues(alpha: 0.65)),
        ),
      );
    }
  }

  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (badge != null)
        Padding(
          padding: const EdgeInsets.only(right: 6, top: 0.5),
          child: MonoText(
            badge,
            badgeIsDiff ? 12.5 : 12,
            color: badgeIsDiff ? diffColor : MonitorColors.secondaryText,
            weight: badgeIsDiff ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      Expanded(
        child: RichText(
          text: TextSpan(children: spans),
          maxLines: 2,
          // Quá 2 dòng: mờ dần ở cuối (không "…"); xem đủ ở chi tiết.
          overflow: TextOverflow.fade,
        ),
      ),
    ],
  );
}

Widget? _buildCompactPayloadRow(ApiLogItem log) {
  final allParams = _visibleListParams(_extractAllParamsMap(log));
  if (allParams.isNotEmpty) {
    // Khác biệt có ý nghĩa lên trước; chữ ký đổi mỗi lần gọi xếp sau cùng.
    final info = _analyzeSiblingEndpoint(log);
    final diffKeys = {for (final e in info.meaningfulDiffs) e.key};
    final volatileKeys = {for (final e in info.volatileDiffs) e.key};
    int rank(String k) => diffKeys.contains(k)
        ? 0
        : volatileKeys.contains(k)
        ? 2
        : 1;
    final entries = allParams.entries.toList();
    entries.sort((a, b) => rank(a.key).compareTo(rank(b.key)));

    final diffColor = MonitorColors.diff;
    final keyColor = MonitorColors.secondaryText;

    final visible = entries.take(3).toList();
    final List<InlineSpan> spans = [];
    for (int i = 0; i < visible.length; i++) {
      final entry = visible[i];
      final isDiff = diffKeys.contains(entry.key);
      spans.add(
        TextSpan(
          text:
              '${entry.key}=${_listValue(entry.value, max: ParamVolatility.isSignatureKey(entry.key) ? 12 : _listValueMax)}',
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12,
            color: isDiff ? diffColor : keyColor,
            fontWeight: isDiff ? FontWeight.w700 : FontWeight.normal,
          ),
        ),
      );
      if (i < visible.length - 1) {
        spans.add(
          TextSpan(
            text: ' · ',
            style: TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: MonitorTextStyle.monoFallback,
              fontSize: 12,
              color: MonitorColors.secondaryText.withValues(alpha: 0.4),
            ),
          ),
        );
      }
    }
    return RichText(text: TextSpan(children: spans));
  }

  final requestBody = log.requestBody;
  if (requestBody != null && !_isBlankParam(requestBody)) {
    final clean = requestBody.trim().replaceAll('\n', '').replaceAll(' ', '');
    // Thân yêu cầu có thể rất dài: tối đa 2 dòng, mờ dần ở cuối (không "…");
    // xem đủ ở phần chi tiết.
    return MonoText(
      LocaleKeys.apiBodyPrefix.trWith({
        'value': clean.length > 400 ? clean.substring(0, 400) : clean,
      }),
      11.5,
      color: MonitorColors.secondaryText.withValues(alpha: 0.7),
      maxLines: 2,
      overflow: TextOverflow.fade,
    );
  }

  return null;
}

class ApiLogTile extends StatefulWidget {
  final ApiLogItem log;
  final bool showOrder;
  final bool showScreenBadge;
  final int? lane;
  final bool compact;
  final bool showFullUrl;

  /// Vẽ đường kẻ phân cách (thụt lề kiểu iOS) dưới dòng. Tắt cho dòng cuối
  /// của một nhóm.
  final bool showDivider;

  /// Bỏ tên trang web khỏi dòng meta (danh sách đã có tiêu đề nhóm theo
  /// trang web).
  final bool hideWebPage;
  const ApiLogTile({
    super.key,
    required this.log,
    this.showOrder = true,
    this.showScreenBadge = false,
    this.lane,
    this.compact = false,
    this.showFullUrl = false,
    this.showDivider = true,
    this.hideWebPage = false,
  });

  @override
  State<ApiLogTile> createState() => _ApiLogTileState();
}

class _ApiLogTileState extends State<ApiLogTile> {
  bool _expanded = false;

  static const List<Color> _palette = [
    Color(0xFF4D9EFF), // blue
    Color(0xFF57D888), // green
    Color(0xFFE07B39), // orange
    Color(0xFF9B67EE), // purple
    Color(0xFF4DCFDE), // cyan
    Color(0xFFEE6B9E), // pink
  ];

  @override
  void didUpdateWidget(covariant ApiLogTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.log.id != widget.log.id) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final log = widget.log;
    final statusColor = _statusColor(log);
    final laneColor = widget.lane != null
        ? _palette[widget.lane! % _palette.length]
        : null;

    final isExpanded = _expanded;

    // Kiểu danh sách iOS (inset grouped): nền trắng, không viền màu, không
    // bóng; đường kẻ mảnh thụt lề ở dưới. Thanh màu bên trái chỉ còn cho
    // luồng (lane) để phân biệt màn hình trong Flow.
    //
    // Khi MỞ RỘNG: dòng API + phần chi tiết gộp thành MỘT khung (nền xám, bo
    // góc, viền màu nhấn, tách khỏi các dòng khác) để nhìn là biết tab /
    // params / JSON bên dưới thuộc đúng API này.
    final accent = MonitorColors.accent;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      margin: isExpanded
          ? const EdgeInsets.symmetric(horizontal: 6, vertical: 8)
          : (widget.compact
                ? const EdgeInsets.symmetric(vertical: 2)
                : EdgeInsets.zero),
      decoration: BoxDecoration(
        color: isExpanded
            ? MonitorColors.expandedDetailBg
            : MonitorColors.surface,
        borderRadius: isExpanded
            ? BorderRadius.circular(16)
            : (widget.compact ? BorderRadius.circular(10) : BorderRadius.zero),
        border: isExpanded
            ? Border.all(color: accent.withValues(alpha: 0.55), width: 1.5)
            : (widget.compact
                  ? Border.all(color: MonitorColors.divider, width: 0.5)
                  : null),
      ),
      clipBehavior: isExpanded ? Clip.antiAlias : Clip.none,
      foregroundDecoration: !isExpanded && !widget.compact && widget.showDivider
          ? _InsetDividerDecoration(
              color: MonitorColors.divider,
              inset: _CollapsedRow.contentInset,
            )
          : null,
      // Không dùng IntrinsicHeight (đo cả phần mở rộng 2 lần mỗi frame, và
      // vỡ với LayoutBuilder bên trong): thanh lane là viền trái của khung.
      child: Container(
        decoration: !widget.compact && laneColor != null
            ? BoxDecoration(
                border: Border(left: BorderSide(color: laneColor, width: 3)),
              )
            : null,
        child: Column(
          children: [
            widget.compact
                ? _CompactCollapsedRow(
                    log: log,
                    statusColor: statusColor,
                    expanded: _expanded,
                    showFullUrl: widget.showFullUrl,
                    onTap: () => setState(() => _expanded = !_expanded),
                  )
                : _CollapsedRow(
                    log: log,
                    statusColor: statusColor,
                    expanded: _expanded,
                    showOrder: widget.showOrder,
                    showScreenBadge: widget.showScreenBadge,
                    lane: widget.lane,
                    showFullUrl: widget.showFullUrl,
                    hideWebPage: widget.hideWebPage,
                    onTap: () => setState(() => _expanded = !_expanded),
                  ),
            if (_expanded)
              _ExpandedDetail(
                log: log,
                onCollapse: () => setState(() => _expanded = false),
              ),
          ],
        ),
      ),
    );
  }

  static Color _statusColor(ApiLogItem log) {
    if (!log.isSuccess) return MonitorColors.statusError;
    if (log.isSlow) return MonitorColors.statusSlow;
    return MonitorColors.secondaryText;
  }
}
