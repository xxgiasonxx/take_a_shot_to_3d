import 'package:flutter_test/flutter_test.dart';
import 'package:take_a_shot_to_3d/main.dart';

void main() {
  testWidgets('renders the capture shell with bottom navigation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const TakeAShotApp());
    await tester.pump();

    expect(find.text('拍攝'), findsOneWidget);
    expect(find.text('收藏庫'), findsOneWidget);
    expect(find.text('設定'), findsOneWidget);
    expect(find.text('照片 → 3D'), findsOneWidget);
  });
}
