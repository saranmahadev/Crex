import 'package:crex/app/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app opens on the home screen', (tester) async {
    await tester.pumpWidget(const CrexApp());

    expect(find.text('Crex'), findsOneWidget);
    expect(find.text('Welcome to Crex'), findsOneWidget);
  });
}
