import 'package:flutter_test/flutter_test.dart';
import 'package:cognitrix_mobile/main.dart';

void main() {
  testWidgets('Fresh Grade AI app starts successfully',
      (WidgetTester tester) async {
    await tester.pumpWidget(const FreshGradeApp());

    expect(find.byType(FreshGradeApp), findsOneWidget);
  });
}