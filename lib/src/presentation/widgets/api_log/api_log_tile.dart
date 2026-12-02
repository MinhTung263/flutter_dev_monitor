import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/entities/api_log_item.dart';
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
String _triggerLabel(ApiLogItem l) => apiTriggerLabel(l);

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

  const _ParamDiffEntry({
    required this.key,
    required this.currentValue,
    required this.otherValues,
    required this.allCallValues,
    this.isMissingInCurrent = false,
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

  return _SiblingEndpointInfo(
    siblings: siblingLogs,
    currentCallIndex: currentCallNumber,
    diffKeys: diffKeys,
    diffEntries: diffEntries,
    sameParams: sameParams,
    hasDiffCaller: callers.length > 1,
    hasDiffPhase: phases.length > 1,
  );
}

Set<String> _findDiffQueryKeys(ApiLogItem log) =>
    _analyzeSiblingEndpoint(log).diffKeys;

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

Widget? _buildPayloadRow(BuildContext context, ApiLogItem log) {
  final info = _analyzeSiblingEndpoint(log);
  final allParams = _visibleListParams(_extractAllParamsMap(log));
  final diffColor = MonitorColors.diff;
  final warnColor = MonitorColors.statusError;
  final keyColor = MonitorColors.secondaryText;
  final valColor = MonitorColors.primaryText;

  // Case 1: Duplicate endpoint on the same screen WITH request parameter diffs!
  if (info.hasMultipleCallsToEndpoint && info.hasParamDiffs) {
    final List<InlineSpan> spans = [];
    final visibleDiffs = info.diffEntries.take(3).toList();
    final remainingDiffs = info.diffEntries.length - visibleDiffs.length;

    for (int i = 0; i < visibleDiffs.length; i++) {
      final d = visibleDiffs[i];
      final curStr = d.currentValue;
      final otherSummary = d.otherValues.isNotEmpty
          ? d.otherValues
                .take(2)
                .map((o) => '#${o.callIndex}: ${o.value}')
                .join(', ')
          : '';

      spans.add(
        TextSpan(
          text: '${d.key}=',
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12.5,
            color: diffColor,
          ),
        ),
      );
      spans.add(
        TextSpan(
          text: curStr,
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12.5,
            color: d.isMissingInCurrent ? warnColor : diffColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      if (otherSummary.isNotEmpty) {
        spans.add(
          TextSpan(
            text: ' ($otherSummary)',
            style: TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: MonitorTextStyle.monoFallback,
              fontSize: 11.5,
              color: MonitorColors.secondaryText.withValues(alpha: 0.85),
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      }
      if (i < visibleDiffs.length - 1 ||
          remainingDiffs > 0 ||
          _visibleListParams(info.sameParams).isNotEmpty) {
        spans.add(
          TextSpan(
            text: '   ',
            style: TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: MonitorTextStyle.monoFallback,
              fontSize: 12.5,
              color: MonitorColors.secondaryText.withValues(alpha: 0.45),
            ),
          ),
        );
      }
    }
    if (remainingDiffs > 0) {
      spans.add(
        TextSpan(
          text: LocaleKeys.apiParamMoreDiffs.trWith({'count': remainingDiffs}),
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12.0,
            color: diffColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      if (_visibleListParams(info.sameParams).isNotEmpty) {
        spans.add(
          TextSpan(
            text: '   ',
            style: TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: MonitorTextStyle.monoFallback,
              fontSize: 12.5,
              color: MonitorColors.secondaryText.withValues(alpha: 0.45),
            ),
          ),
        );
      }
    }

    // Append unchanged params inline in subtle text so user sees full context calmly
    final sameEntries = _visibleListParams(
      info.sameParams,
    ).entries.take(2).toList();
    for (int i = 0; i < sameEntries.length; i++) {
      final e = sameEntries[i];
      spans.add(
        TextSpan(
          text: '${e.key}=${e.value}',
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12.0,
            color: MonitorColors.secondaryText.withValues(alpha: 0.70),
            fontWeight: FontWeight.w500,
          ),
        ),
      );
      if (i < sameEntries.length - 1) {
        spans.add(
          TextSpan(
            text: ' · ',
            style: TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: MonitorTextStyle.monoFallback,
              fontSize: 12.0,
              color: MonitorColors.secondaryText.withValues(alpha: 0.40),
            ),
          ),
        );
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 6, top: 0.5),
          child: MonoText(
            '≠${info.diffEntries.length}',
            12.5,
            color: diffColor,
            weight: FontWeight.w700,
          ),
        ),
        Expanded(
          child: RichText(text: TextSpan(children: spans)),
        ),
      ],
    );
  }

  // Case 2 & 3: Single call OR Duplicate endpoint with identical params (subtle, non-intrusive)
  if (allParams.isNotEmpty || info.hasMultipleCallsToEndpoint) {
    final entries = allParams.entries.toList();
    final maxPreview = 4;
    final visibleEntries = entries.take(maxPreview).toList();
    final remaining = entries.length - visibleEntries.length;

    final otherIndices = <int>[];
    if (info.hasMultipleCallsToEndpoint) {
      for (int i = 0; i < info.siblings.length; i++) {
        if (i + 1 != info.currentCallIndex) otherIndices.add(i + 1);
      }
    }
    final sameTag = otherIndices.isNotEmpty
        ? LocaleKeys.apiParamSameAs.trWith({'index': otherIndices.first})
        : '';

    final List<InlineSpan> spans = [];
    if (visibleEntries.isEmpty && sameTag.isNotEmpty) {
      spans.add(
        TextSpan(
          text: LocaleKeys.apiNoParams.tr,
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12.0,
            color: MonitorColors.secondaryText.withValues(alpha: 0.65),
          ),
        ),
      );
    }
    for (int i = 0; i < visibleEntries.length; i++) {
      final entry = visibleEntries[i];
      final valStr = entry.value;

      spans.add(
        TextSpan(
          text: '${entry.key}=',
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12.5,
            color: keyColor,
          ),
        ),
      );
      spans.add(
        TextSpan(
          text: valStr,
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12.5,
            color: valColor,
          ),
        ),
      );

      if (i < visibleEntries.length - 1 || remaining > 0) {
        spans.add(
          TextSpan(
            text: '   ',
            style: TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: MonitorTextStyle.monoFallback,
              fontSize: 12.5,
              color: MonitorColors.secondaryText.withValues(alpha: 0.45),
            ),
          ),
        );
      }
    }

    if (remaining > 0) {
      spans.add(
        TextSpan(
          text: '+$remaining',
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: MonitorTextStyle.monoFallback,
            fontSize: 12.0,
            color: MonitorColors.secondaryText,
          ),
        ),
      );
    }

    return Row(
      children: [
        if (sameTag.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: MonoText(
              sameTag,
              12,
              color: MonitorColors.secondaryText,
              weight: FontWeight.w600,
            ),
          ),
        Expanded(
          child: RichText(text: TextSpan(children: spans)),
        ),
      ],
    );
  }

  return null;
}

Widget? _buildCompactPayloadRow(ApiLogItem log) {
  final allParams = _visibleListParams(_extractAllParamsMap(log));
  if (allParams.isNotEmpty) {
    final diffKeys = _findDiffQueryKeys(log);
    final entries = allParams.entries.toList();
    entries.sort((a, b) {
      final aDiff = diffKeys.contains(a.key) ? 0 : 1;
      final bDiff = diffKeys.contains(b.key) ? 0 : 1;
      return aDiff.compareTo(bDiff);
    });

    final diffColor = MonitorColors.diff;
    final keyColor = MonitorColors.secondaryText;

    final visible = entries.take(3).toList();
    final List<InlineSpan> spans = [];
    for (int i = 0; i < visible.length; i++) {
      final entry = visible[i];
      final isDiff = diffKeys.contains(entry.key);
      spans.add(
        TextSpan(
          text: '${entry.key}=${entry.value}',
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
  const ApiLogTile({
    super.key,
    required this.log,
    this.showOrder = true,
    this.showScreenBadge = false,
    this.lane,
    this.compact = false,
    this.showFullUrl = false,
    this.showDivider = true,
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
