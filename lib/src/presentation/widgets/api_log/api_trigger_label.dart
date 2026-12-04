import '../../../core/l10n/monitor_strings.dart';
import '../../../domain/entities/api_log_item.dart';

/// Giai đoạn gọi API để hiển thị: Khởi tạo / Sẵn sàng / Thao tác #n.
/// "≈" đứng trước khi giai đoạn được đoán theo thời điểm gọi.
/// [withWebPage] = false: bỏ tên trang web (danh sách đã có tiêu đề nhóm
/// theo trang).
String apiTriggerLabel(ApiLogItem l, {bool withWebPage = true}) {
  if (l.isWeb) {
    final page = withWebPage ? l.webPageLabel : null;
    final tracker = l.trackerName;
    final base = page == null ? 'Web' : 'Web · $page';
    final web = switch (l.kind) {
      RequestKind.tracker =>
        'Web · ${LocaleKeys.apiTrackerLabel.trWith({'name': tracker ?? ''})}',
      RequestKind.staticFile => '$base · ${LocaleKeys.kindStatic.tr}',
      RequestKind.socket => '$base · ${LocaleKeys.kindSocket.tr}',
      RequestKind.page => '$base · ${LocaleKeys.kindPage.tr}',
      RequestKind.api => base,
    };
    return l.phase == ApiLogItem.phaseRefresh && l.refreshCycle > 0
        ? '$web · ${LocaleKeys.apiPhaseActionNumber.trWith({'number': l.refreshCycle})}'
        : web;
  }
  final guess = l.triggerInferred ? '≈ ' : '';
  switch (l.trigger) {
    case ApiTrigger.init:
      return '$guess${LocaleKeys.triggerInitShort.tr}';
    case ApiTrigger.ready:
      return '$guess${LocaleKeys.triggerReadyShort.tr}';
    case ApiTrigger.action:
      return l.refreshCycle > 0
          ? LocaleKeys.apiPhaseActionNumber.trWith({'number': l.refreshCycle})
          : LocaleKeys.apiPhaseAction.tr;
  }
}
