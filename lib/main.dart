import 'package:material_ui/material_ui.dart';
import 'package:take_a_shot_to_3d/app/prototype_config.dart';
import 'package:take_a_shot_to_3d/app/root_shell.dart';
import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/features/generating/generating_page.dart';
import 'package:take_a_shot_to_3d/features/picker/picker_page.dart';
import 'package:take_a_shot_to_3d/features/viewer/viewer_page.dart';

void main() {
  PrototypeConfig.load();
  runApp(const TakeAShotApp());
}

class TakeAShotApp extends StatelessWidget {
  const TakeAShotApp({super.key});

  String _initialRoute() {
    return switch (PrototypeConfig.screen) {
      'picker' => '/picker',
      'generating' => '/generating',
      'viewer' => '/viewer',
      'library' => '/library',
      'settings' => '/settings',
      _ => '/capture',
    };
  }

  Route<dynamic> _routeFor(RouteSettings settings) {
    final name = settings.name ?? '/';
    final Widget page = switch (name) {
      '/' || '/capture' => const RootShell(initialIndex: 0),
      '/library' => const RootShell(initialIndex: 1),
      '/settings' => const RootShell(initialIndex: 2),
      '/picker' => const PickerPage(),
      '/generating' => GeneratingPage(freeze: PrototypeConfig.freeze),
      '/viewer' => ViewerPage(
        args: PrototypeConfig.viewerItem == 'avocado'
            ? ViewerArgs.avocado()
            : ViewerArgs.dog(),
        openDrawer: PrototypeConfig.openDrawer,
      ),
      _ => const RootShell(initialIndex: 0),
    };
    return MaterialPageRoute<void>(
      settings: RouteSettings(name: name),
      builder: (_) => page,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Take a Shot to 3D',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.studio(),
      themeMode: ThemeMode.light,
      initialRoute: _initialRoute(),
      onGenerateInitialRoutes: (initialRoute) => [
        _routeFor(RouteSettings(name: initialRoute)),
      ],
      onGenerateRoute: _routeFor,
    );
  }
}
