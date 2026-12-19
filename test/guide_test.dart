import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/guide_screen.dart';

void main() {
  testWidgets('guide lists YouTube, TikTok and local test', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GuideScreen()));

    expect(find.text('YouTube'), findsOneWidget);
    expect(find.text('TikTok'), findsOneWidget);
    expect(find.text('Tes lokal (MediaMTX)'), findsOneWidget);
  });
}
