import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/src/domain/entities/overlay_state_entity.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_details_panel.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_pill_badge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // HUD được chèn qua MaterialApp.builder: nằm NGOÀI Navigator (không có
  // Overlay) và trong Stack/Positioned không giới hạn chiều rộng.
  testWidgets(
    'HUD dựng được ngoài Navigator, trong Positioned không giới hạn',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: const SizedBox(),
          builder: (context, child) => Stack(
            children: [
              child!,
              Positioned(
                top: 10,
                left: 10,
                child: FpsOverlayDetailsPanel(
                  onCollapse: () {},
                  onHide: () {},
                  onOpenDashboard: () {},
                  onClear: () {},
                  gridMode: GridMode.off,
                  onToggleGrid: () {},
                ),
              ),
              const Positioned(
                top: 400,
                left: 10,
                child: FpsOverlayPillBadge(),
              ),
            ],
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byType(FpsOverlayDetailsPanel), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    },
  );
}
