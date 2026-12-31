import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/features/capture/capture_page.dart';
import 'package:take_a_shot_to_3d/features/library/library_page.dart';
import 'package:take_a_shot_to_3d/features/picker/picker_page.dart';
import 'package:take_a_shot_to_3d/features/settings/settings_page.dart';
import 'package:take_a_shot_to_3d/features/viewer/viewer_page.dart';
import 'package:take_a_shot_to_3d/shared/widgets/studio_widgets.dart';

class RootShell extends StatefulWidget {
  const RootShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, 2);
  }

  void _selectTab(int index) {
    if (_index == index) {
      HapticFeedback.selectionClick();
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _index = index);
  }

  void _openPicker({
    required Uint8List photoBytes,
    required Uint8List maskBytes,
    required Uint8List maskOverlayBytes,
  }) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PickerPage(
          photoBytes: photoBytes,
          maskBytes: maskBytes,
          maskOverlayBytes: maskOverlayBytes,
          initialName: kIsWeb ? '藍色小鳥' : '我的 3D 模型',
        ),
      ),
    );
  }

  void _openRecentViewer() {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ViewerPage(args: ViewerArgs.dog()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _index != 0) setState(() => _index = 0);
      },
      child: Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: Stack(
          fit: StackFit.expand,
          children: [
            IndexedStack(
              index: _index,
              children: [
                CapturePage(
                  onOpenPicker: _openPicker,
                  onOpenViewer: _openRecentViewer,
                ),
                LibraryPage(onCapture: () => _selectTab(0)),
                const SettingsPage(),
              ],
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 14 + bottomInset,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    height: 56,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: const Color(0xEB09120E),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0x1FF5F1E6)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x52040A07),
                          blurRadius: 32,
                          offset: Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _NavTab(
                            icon: Icons.photo_camera_outlined,
                            activeIcon: Icons.photo_camera_rounded,
                            label: '拍攝',
                            selected: _index == 0,
                            onTap: () => _selectTab(0),
                          ),
                        ),
                        Expanded(
                          child: _NavTab(
                            icon: Icons.grid_view_outlined,
                            activeIcon: Icons.grid_view_rounded,
                            label: '收藏庫',
                            selected: _index == 1,
                            onTap: () => _selectTab(1),
                          ),
                        ),
                        Expanded(
                          child: _NavTab(
                            icon: Icons.tune_rounded,
                            activeIcon: Icons.tune_rounded,
                            label: '設定',
                            selected: _index == 2,
                            onTap: () => _selectTab(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      pressedScale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        height: 46,
        decoration: BoxDecoration(
          color: selected ? AppColors.lime : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x40D8F25F),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 18,
              color: selected ? AppColors.forest : AppColors.onInkMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.forest : AppColors.onInkMuted,
                height: 1.15,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
