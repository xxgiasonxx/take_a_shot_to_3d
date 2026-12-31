import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:take_a_shot_to_3d/app/prototype_config.dart';
import 'package:take_a_shot_to_3d/app/root_shell.dart';
import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/data/prototype_store.dart';
import 'package:take_a_shot_to_3d/features/generating/generating_page.dart';
import 'package:take_a_shot_to_3d/features/library/library_page.dart';
import 'package:take_a_shot_to_3d/features/picker/picker_page.dart';
import 'package:take_a_shot_to_3d/features/viewer/viewer_page.dart';

Future<void> _pumpApp(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.studio(), home: home));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() => PrototypeConfig.autoRotate = false);
  tearDown(() => PrototypeConfig.autoRotate = true);

  testWidgets('bottom navigation keeps three tabs reachable', (tester) async {
    await _pumpApp(tester, const RootShell());
    expect(find.text('3D Studio'), findsOneWidget);

    await tester.tap(find.text('收藏庫'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('YOUR MODELS'), findsOneWidget);

    await tester.tap(find.text('設定'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('MAKE IT YOURS'), findsOneWidget);

    await tester.tap(find.text('拍攝'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('3D Studio'), findsOneWidget);
  });

  testWidgets('picker advanced settings and generate flow', (tester) async {
    addTearDown(() => PrototypeStore.instance.setResolution(128));
    await _pumpApp(tester, const PickerPage());
    expect(find.text('SUBJECT'), findsOneWidget);

    await tester.tap(find.text('進階設定'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('網格解析度'), findsOneWidget);

    await tester.tap(find.text('160'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(PrototypeStore.instance.resolution, 160);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('生成 3D'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('STEP 3 / 4'), findsOneWidget);
  });

  testWidgets('generating cancel asks for confirmation', (tester) async {
    await _pumpApp(tester, const GeneratingPage(freeze: true));
    expect(find.text('62'), findsOneWidget);
    expect(find.text('解碼中'), findsOneWidget);

    await tester.tap(find.text('取消生成'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('要取消這次生成嗎？'), findsOneWidget);

    await tester.tap(find.text('繼續生成'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('要取消這次生成嗎？'), findsNothing);
  });

  testWidgets('viewer opens and closes the info sheet', (tester) async {
    await _pumpApp(tester, ViewerPage(args: ViewerArgs.dog()));
    expect(find.text('沙灘狗'), findsOneWidget);
    expect(find.text('GLB · 458 KB'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.info_outline_rounded).last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('模型資訊'), findsOneWidget);
    expect(find.text('22,856'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('模型資訊'), findsNothing);
  });

  testWidgets('library search, sort, and opening a model work', (tester) async {
    await _pumpApp(tester, LibraryPage(onCapture: () {}));
    expect(find.text('LATEST · 3D'), findsOneWidget);
    expect(find.text('牛油果'), findsOneWidget);
    expect(find.text('海邊小石'), findsOneWidget);
    expect(find.text('舊照片'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '不存在');
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('找不到符合的模型'), findsOneWidget);
    await tester.tap(find.text('清除搜尋'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('牛油果'), findsOneWidget);

    await tester.tap(find.textContaining('最新優先'));
    await tester.pumpAndSettle();
    expect(find.text('排序方式'), findsOneWidget);
    await tester.tap(find.text('最愛優先'));
    await tester.pumpAndSettle();
    expect(find.textContaining('最愛優先'), findsOneWidget);

    await tester.tap(find.text('牛油果'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('GLB · 401 KB'), findsOneWidget);
  });

  testWidgets('library delete button removes an item and supports undo', (
    tester,
  ) async {
    await _pumpApp(tester, LibraryPage(onCapture: () {}));
    final deleteButton = find.byTooltip('刪除 牛油果').first;
    expect(deleteButton, findsOneWidget);

    await tester.tap(deleteButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已刪除「牛油果」'), findsOneWidget);
    expect(find.text('牛油果'), findsNothing);

    await tester.tap(find.text('復原'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('牛油果'), findsOneWidget);
  });
}
