import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/domain/entities/hardware_snapshot.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/dashboard/hardware_grid.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Thẻ RAM: RAM app chiếm bao nhiêu % RAM THẬT của máy, máy còn trống bao
  // nhiêu; iOS máy thật thêm giới hạn hệ điều hành cấp cho app.
  testWidgets('thẻ RAM: RAM app, % của máy, máy còn trống, giới hạn app', (
    t,
  ) async {
    MonitorController.instance.debugSetHardware(
      const HardwareSnapshot(
        ramUsed: 820,
        ramTotal: 3000,
        ramIsAppLimit: true,
        appDiskUsed: 100,
        diskTotal: 128,
        diskFree: 40,
        deviceRam: 8192,
        deviceRamFree: 2150,
      ),
    );
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MonitorHardwareGrid(currentScreen: 'x')),
      ),
    );
    expect(find.text('App RAM'), findsOneWidget);
    expect(find.text('820 MB'), findsOneWidget);
    expect(find.text('10% of 8.0 GB device'), findsOneWidget);
    expect(
      find.textContaining('device free 2.1 GB\napp limit 2.9 GB'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });
}
