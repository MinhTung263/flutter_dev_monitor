import 'package:flutter/material.dart';

import '../../../core/l10n/monitor_strings.dart';
import '../../../domain/services/thermal_tracker.dart';
import '../../theme/monitor_theme.dart';

/// Tên và màu hiển thị của mức nóng (xanh → vàng → cam → đỏ).
extension ThermalLevelUi on ThermalLevel {
  String get label => switch (this) {
    ThermalLevel.unknown => LocaleKeys.thermalUnknown.tr,
    ThermalLevel.normal => LocaleKeys.thermalNormal.tr,
    ThermalLevel.fair => LocaleKeys.thermalFair.tr,
    ThermalLevel.serious => LocaleKeys.thermalSerious.tr,
    ThermalLevel.critical => LocaleKeys.thermalCritical.tr,
  };

  Color get color => switch (this) {
    ThermalLevel.unknown => MonitorColors.tertiaryText,
    ThermalLevel.normal => MonitorColors.statusSuccess,
    ThermalLevel.fair => MonitorColors.systemYellow,
    ThermalLevel.serious => MonitorColors.statusSlow,
    ThermalLevel.critical => MonitorColors.statusError,
  };
}

/// Một dòng mô tả nhiệt hiện tại: "Ấm · pin 41.5°C" / "Không đo được trên
/// simulator".
String thermalSummary(ThermalTracker t) {
  if (t.isSimulator) return LocaleKeys.thermalSimulator.tr;
  final temp = t.batteryTempC;
  return temp == null
      ? t.level.label
      : '${t.level.label} · '
            '${LocaleKeys.thermalBattery.trWith({'value': temp.toStringAsFixed(1)})}';
}
