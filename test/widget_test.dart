import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/main.dart';

void main() {
  testWidgets('studio screen shows controls', (tester) async {
    await tester.pumpWidget(const OpenObsApp());

    expect(find.text('OpenOBS Mobile'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Rekam layar (bukan kamera)'), findsOneWidget);
    expect(find.text('Rekam juga ke MP4'), findsOneWidget);
    expect(find.text('Filter mic'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
  });
}
