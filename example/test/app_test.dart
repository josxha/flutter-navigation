import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_example/main.dart';

void main() {
  testWidgets('shows the map', (tester) async {
    await tester.pumpWidget(const ExampleApp(map: Placeholder()));
    expect(find.byType(Placeholder), findsOne);
  });
}
