import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/main.dart';

void main() {
  testWidgets('studio screen shows app title', (tester) async {
    await tester.pumpWidget(const OpenObsApp());

    expect(find.text('OpenOBS Mobile'), findsOneWidget);
    expect(find.text('Studio belum terhubung ke core'), findsOneWidget);
  });
}
