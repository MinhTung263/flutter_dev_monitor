import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/domain/entities/hardware_snapshot.dart';
import 'package:flutter_dev_monitor/src/domain/services/thermal_tracker.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/dashboard/hardware_grid.dart';
import 'package:flutter_test/flutter_test.dart';

HardwareSnapshot _snap(
  ThermalLevel level, {
  double? temp,
  bool simulator = false,
}) => HardwareSnapshot(
  ramUsed: 500,
  ramTotal: 8192,
  appDiskUsed: 100,
  diskTotal: 128,
  diskFree: 40,
  deviceRam: 8192,
  thermal: level,
  batteryTempC: temp,
  isSimulator: simulator,
);

void main() {
  group('ThermalTracker', () {
    test('ánh xạ mức nóng iOS / Android', () {
      expect(ThermalTracker.fromIos(0), ThermalLevel.normal);
      expect(ThermalTracker.fromIos(2), ThermalLevel.serious);
      expect(ThermalTracker.fromIos(null), ThermalLevel.unknown);
      expect(ThermalTracker.fromAndroid(-1), ThermalLevel.unknown);
      expect(ThermalTracker.fromAndroid(0), ThermalLevel.normal);
      expect(ThermalTracker.fromAndroid(2), ThermalLevel.fair);
      expect(ThermalTracker.fromAndroid(3), ThermalLevel.serious);
      expect(ThermalTracker.fromAndroid(6), ThermalLevel.critical);
    });

    test('ghi mức nóng nhất theo màn, lần đầu bị nóng', () {
      final t = ThermalTracker();
      final t0 = DateTime(2026, 1, 1, 10);
      t
        ..record(
          level: ThermalLevel.normal,
          batteryTempC: 33,
          isSimulator: false,
          screen: 'Home',
          at: t0,
        )
        ..record(
          level: ThermalLevel.serious,
          batteryTempC: 43.5,
          isSimulator: false,
          screen: 'Camera',
          at: t0.add(const Duration(minutes: 5)),
        )
        ..record(
          level: ThermalLevel.fair,
          batteryTempC: 41,
          isSimulator: false,
          screen: 'Home',
          at: t0.add(const Duration(minutes: 6)),
        );
      expect(t.level, ThermalLevel.fair);
      expect(t.peak, ThermalLevel.serious);
      expect(t.peakBatteryTempC, 43.5);
      expect(t.hottestScreen?.key, 'Camera');
      expect(t.firstHotScreen, 'Camera');
      expect(t.firstHotAt, t0.add(const Duration(minutes: 5)));
    });

    test('simulator: không ghi số liệu giả', () {
      final t = ThermalTracker()
        ..record(
          level: ThermalLevel.critical,
          isSimulator: true,
          screen: 'Home',
        );
      expect(t.peak, ThermalLevel.unknown);
      expect(t.hottestScreen, isNull);
      expect(t.firstHotAt, isNull);
    });
  });

  testWidgets('dòng Nhiệt máy: mức + °C pin; simulator ghi rõ', (t) async {
    final c = MonitorController.instance..clearAll();
    c.debugSetHardware(_snap(ThermalLevel.fair, temp: 41.5));
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MonitorHardwareGrid(currentScreen: 'x')),
      ),
    );
    expect(find.text('Device heat'), findsOneWidget);
    expect(find.text('Warm · battery 41.5°C'), findsOneWidget);

    c.debugSetHardware(_snap(ThermalLevel.normal, simulator: true));
    await t.pump();
    expect(find.text('Not measurable on a simulator'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
