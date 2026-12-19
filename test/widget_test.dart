import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('studio screen shows controls', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    expect(find.text('Open OBS'), findsOneWidget);
    expect(find.text('Mulai Rekam'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);

    // ListView builds lazily; scroll each target into view before asserting.
    await tester.scrollUntilVisible(find.byType(TextField).first, 300);
    await tester.scrollUntilVisible(find.text('Rekam Layar (Screen Capture)'), 300);
    expect(find.text('Simpan Rekaman ke File MP4'), findsOneWidget);
  });
}
