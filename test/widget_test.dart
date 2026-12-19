import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('studio screen shows controls', (tester) async {
    // Tall surface so the lazy ListView builds every card in one pass.
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    expect(find.text('Open OBS'), findsOneWidget);
    expect(find.text('Mulai Rekam'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);
    expect(find.text('Rekam Layar (Screen Capture)'), findsOneWidget);
    expect(find.text('Simpan Rekaman ke File MP4'), findsOneWidget);
  });
}
