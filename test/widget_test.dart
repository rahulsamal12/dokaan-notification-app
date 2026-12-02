import 'package:flutter_test/flutter_test.dart';
import 'package:dokaan_order_app/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const DokaanOrderApp());
    expect(find.text('Dokaan Orders'), findsWidgets);
  });
}
