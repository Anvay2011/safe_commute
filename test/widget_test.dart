import 'package:flutter_test/flutter_test.dart';

import 'package:safecommute/main.dart';

void main() {
  testWidgets('App builds', (WidgetTester tester) async {
    await tester.pumpWidget(const SafeCommuteApp());
    expect(find.text('Location Access'), findsOneWidget);
  });
}
