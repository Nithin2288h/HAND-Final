import 'package:flutter_test/flutter_test.dart';
import 'package:reliefsync_pro/main.dart';

void main() {
  testWidgets('HAND app starts', (WidgetTester tester) async {
    await tester.pumpWidget(const HandApp());
    expect(find.text('HAND'), findsAny);
  });
}
