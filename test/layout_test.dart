import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:take_a_shot_to_3d/app/prototype_config.dart';
import 'package:take_a_shot_to_3d/app/root_shell.dart';
import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/features/generating/generating_page.dart';
import 'package:take_a_shot_to_3d/features/picker/picker_page.dart';
import 'package:take_a_shot_to_3d/features/viewer/viewer_page.dart';

void main() {
  setUp(() => PrototypeConfig.autoRotate = false);
  tearDown(() => PrototypeConfig.autoRotate = true);

  const sizes = [
    Size(320, 568),
    Size(360, 640),
    Size(390, 844),
    Size(430, 932),
  ];
  final pages = <String, Widget Function()>{
    'root': () => const RootShell(),
    'picker': () => const PickerPage(),
    'generating': () => const GeneratingPage(freeze: true),
    'viewer': () => ViewerPage(args: ViewerArgs.dog()),
    'viewer-drawer': () => ViewerPage(args: ViewerArgs.dog(), openDrawer: true),
  };

  for (final entry in pages.entries) {
    for (final size in sizes) {
      testWidgets(
        '${entry.key} has no overflow at ${size.width}x${size.height}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            MaterialApp(theme: AppTheme.studio(), home: entry.value()),
          );
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
