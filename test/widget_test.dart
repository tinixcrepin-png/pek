import 'package:flutter_test/flutter_test.dart';
import 'package:external_brain/main.dart';

void main() {
  testWidgets('App builds smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ExternalBrainApp());

    // Verify that we have at least one widget (meaning it didn't crash on startup)
    expect(find.byType(ExternalBrainApp), findsOneWidget);
  });
}
