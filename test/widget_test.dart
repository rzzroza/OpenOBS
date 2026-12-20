import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('studio screen shows controls', (tester) async {
    // Narrow phone width (portrait layout) but tall, so the lazy
    // ListView builds every card in one pass.
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    expect(find.text('Open OBS'), findsOneWidget);
    // Idle: only the primary CTA is visible; Stop appears once running.
    expect(find.text('Mulai Rekam'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
    expect(find.text('16:9'), findsOneWidget);

    // Advanced settings are collapsed by default.
    expect(find.text('Rekam Layar (Screen Capture)'), findsNothing);
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsWidgets);
    expect(find.text('Rekam Layar (Screen Capture)'), findsOneWidget);
    expect(find.text('Simpan Rekaman ke File MP4'), findsOneWidget);
  });
}
