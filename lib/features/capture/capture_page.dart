import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/features/capture/webcam_capture.dart';
import 'package:take_a_shot_to_3d/features/generating/triposr_pipeline.dart';
import 'package:take_a_shot_to_3d/features/segmentation/foreground_segmenter.dart';
import 'package:take_a_shot_to_3d/shared/widgets/studio_widgets.dart';

typedef OpenPickerWithPhoto = void Function({
  required Uint8List photoBytes,
  required Uint8List maskBytes,
  required Uint8List maskOverlayBytes,
});

class CapturePage extends StatefulWidget {
  const CapturePage({
    super.key,
    required this.onOpenPicker,
    required this.onOpenViewer,
  });

  final OpenPickerWithPhoto onOpenPicker;
  final VoidCallback onOpenViewer;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  bool _flashOn = false;
  bool _webcamRunning = false;
  bool _processing = false;
  Uint8List? _frameBytes;

  @override
  void initState() {
    super.initState();
    if (webcamSupported) _startWebcamPreview();
  }

  @override
  void dispose() {
    _webcamRunning = false;
    super.dispose();
  }

  Future<void> _startWebcamPreview() async {
    if (_webcamRunning) return;
    _webcamRunning = true;
    while (mounted && _webcamRunning) {
      final frame = await captureWebcamFrame();
      if (!mounted || !_webcamRunning) return;
      if (frame != null) {
        setState(() => _frameBytes = frame);
      }
      await Future<void>.delayed(const Duration(milliseconds: 180));
    }
  }

  Future<Uint8List?> _captureCameraBytes() async {
    if (webcamSupported) {
      final latest = _frameBytes;
      if (latest != null) return latest;
      return captureWebcamFrame();
    }
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 92,
      );
      if (picked == null) return null;
      return await picked.readAsBytes();
    } catch (_) {
      _showPrototypeToast('無法開啟相機，請改用相簿選圖');
      return null;
    }
  }

  Future<void> _handleShutter() async {
    if (_processing) return;
    HapticFeedback.lightImpact();
    final photoBytes = await _captureCameraBytes();
    if (!mounted || photoBytes == null) return;
    final usePhoto = await showStudioSheet<bool>(
      context,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '使用這張照片？',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.onPaper,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(
                height: 236,
                width: double.infinity,
                child: Image.memory(
                  photoBytes,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.1),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: '重拍',
                    icon: Icons.refresh_rounded,
                    height: 52,
                    onTap: () => Navigator.of(sheetContext).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: '使用這張',
                    trailing: const FusionArrowDisc(),
                    height: 52,
                    onTap: () => Navigator.of(sheetContext).pop(true),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
    if (!mounted || usePhoto != true) return;
    await _processPhoto(photoBytes);
  }

  Future<void> _handleGallery() async {
    if (_processing) return;
    HapticFeedback.selectionClick();
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 92,
      );
      if (!mounted || picked == null) return;
      final photoBytes = await picked.readAsBytes();
      await _processPhoto(photoBytes, sourceName: picked.name);
    } catch (error) {
      if (!mounted) return;
      _showPrototypeToast('無法讀取照片：$error');
    }
  }

  Future<void> _processPhoto(
    Uint8List photoBytes, {
    String? sourceName,
  }) async {
    if (_processing) return;
    setState(() => _processing = true);
    try {
      final mask = kIsWeb
          ? await _segmentWebDemo(sourceName)
          : await const ForegroundSegmenter().segment(photoBytes);
      if (!mounted) return;
      setState(() => _processing = false);
      widget.onOpenPicker(
        photoBytes: photoBytes,
        maskBytes: mask.maskPng,
        maskOverlayBytes: mask.overlayPng,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _processing = false);
      _showPrototypeToast('$error');
    }
  }

  Future<ForegroundMask> _segmentWebDemo(String? sourceName) async {
    final name = (sourceName ?? '').toLowerCase();
    if (!name.endsWith('images.jpg')) {
      throw const TripoSRException(
        'Web 示範請選擇 images.jpg；正式推論請使用 Android／Linux 桌面版。',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 1800));
    final mask = await rootBundle.load('assets/images/bird_mask.png');
    final overlay = await rootBundle.load('assets/images/bird_overlay.png');
    return ForegroundMask(
      maskPng: mask.buffer.asUint8List(mask.offsetInBytes, mask.lengthInBytes),
      overlayPng: overlay.buffer.asUint8List(
        overlay.offsetInBytes,
        overlay.lengthInBytes,
      ),
      width: 516,
      height: 387,
      foregroundFraction: 0.292,
    );
  }

  void _showPrototypeToast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final roomy = constraints.maxHeight >= 720;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (_frameBytes != null)
                Image.memory(
                  _frameBytes!,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                )
              else
                Image.asset(
                  'assets/images/dog_beach.jpg',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.2),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.2, 0.48, 0.7, 1],
                    colors: [
                      Color(0x99040A07),
                      Color(0x0D040A07),
                      Color(0x05040A07),
                      Color(0x9E040A07),
                      Color(0xF2070D0A),
                    ],
                  ),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.9, -0.85),
                    radius: 0.72,
                    colors: [Color(0x52DB5C2E), Color(0x00DB5C2E)],
                  ),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-0.85, 0.1),
                    radius: 0.75,
                    colors: [Color(0x22D8F25F), Color(0x00D8F25F)],
                  ),
                ),
              ),
              Positioned(
                left: 34,
                right: 34,
                top: topInset + 160,
                bottom: 326 + bottomInset,
                child: const IgnorePointer(
                  child: CustomPaint(painter: ViewfinderCornersPainter()),
                ),
              ),
              if (roomy) ...[
                Positioned(
                  top: topInset + 258,
                  left: 20,
                  child: const _GlassSignalChip(label: '主體偵測 98%'),
                ),
                Positioned(
                  top: topInset + 352,
                  right: 22,
                  child: Transform.rotate(
                    angle: 0.05,
                    child: const _GlassSignalChip(label: '光影良好'),
                  ),
                ),
              ],
              Positioned(
                top: topInset + 14,
                left: 18,
                right: 18,
                child: Row(
                  children: [
                    const _BrandMark(),
                    const Spacer(),
                    CircleIconButton(
                      icon: _flashOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                      active: _flashOn,
                      size: 38,
                      iconSize: 18,
                      semanticLabel: '閃光燈',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _flashOn = !_flashOn);
                      },
                    ),
                    const SizedBox(width: 8),
                    CircleIconButton(
                      icon: Icons.cameraswitch_rounded,
                      size: 38,
                      iconSize: 18,
                      semanticLabel: '翻轉相機',
                      onTap: () => _showPrototypeToast('原型示意：相機翻轉於正式版啟用'),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 84 + bottomInset,
                child: _CaptureControlBoard(
                  onOpenGallery: _handleGallery,
                  onOpenViewer: widget.onOpenViewer,
                  onShutter: _handleShutter,
                ),
              ),
              if (_processing)
                Positioned.fill(
                  child: ColoredBox(
                    color: const Color(0xCC040A07),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          SizedBox(
                            width: 34,
                            height: 34,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: AppColors.lime,
                            ),
                          ),
                          SizedBox(height: 16),
                          Text(
                            '正在分析主體…',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _GlassSignalChip extends StatelessWidget {
  const _GlassSignalChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x2EF5F1E6),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x38F5F1E6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x30040A07),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: AppColors.lime,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.lime.withValues(alpha: 0.35),
                  blurRadius: 0,
                  spreadRadius: 3,
                ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.onInk,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            boxShadow: const [
              BoxShadow(
                color: Color(0x52040A07),
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Image.asset('assets/icon/app_icon.png', fit: BoxFit.cover),
          ),
        ),
        const SizedBox(width: 9),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: const [
            Text(
              '3D Studio',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.onInk,
                letterSpacing: -0.1,
                height: 1.05,
              ),
            ),
            SizedBox(height: 3),
            Text(
              '照片 → 3D',
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w700,
                color: Color(0xA8F5F1E6),
                letterSpacing: 1.0,
                height: 1.1,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CaptureControlBoard extends StatelessWidget {
  const _CaptureControlBoard({
    required this.onOpenGallery,
    required this.onOpenViewer,
    required this.onShutter,
  });

  final VoidCallback onOpenGallery;
  final VoidCallback onOpenViewer;
  final VoidCallback onShutter;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 17, 20, 14),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(31),
        border: Border.all(color: const Color(0x140B1712)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x61040A07),
            blurRadius: 44,
            offset: Offset(0, 20),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'PHOTO → 3D',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: AppColors.orangeDeep,
              letterSpacing: 1.6,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 7),
          const Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '把這一刻，\n變成 '),
                TextSpan(
                  text: '3D。',
                  style: TextStyle(color: AppColors.orange),
                ),
              ],
            ),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: AppColors.forest,
              height: 1.06,
              letterSpacing: -1.2,
            ),
          ),
          const SizedBox(height: 13),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _BoardSideButton(
                    icon: Icons.image_outlined,
                    label: '相簿',
                    onTap: onOpenGallery,
                  ),
                ),
              ),
              _ShutterButton(onTap: onShutter),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _RecentThumb(onTap: onOpenViewer),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '對準主體・自動去背・約 12 秒',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: Color(0x7A0B1712),
              letterSpacing: 0.2,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}

class _BoardSideButton extends StatelessWidget {
  const _BoardSideButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: label,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.cream2,
            border: Border.all(color: const Color(0x140B1712)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x120B1712),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, size: 20, color: AppColors.forest),
        ),
      ),
    );
  }
}

class _RecentThumb extends StatelessWidget {
  const _RecentThumb({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.parchment, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x260B1712),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: ClipOval(
          child: Image.asset('assets/images/dog_thumb.jpg', fit: BoxFit.cover),
        ),
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      pressedScale: 0.92,
      child: Semantics(
        button: true,
        label: '拍照',
        child: Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.orangeHot,
            boxShadow: [
              const BoxShadow(
                color: AppColors.lime,
                blurRadius: 0,
                spreadRadius: 4,
              ),
              BoxShadow(
                color: AppColors.orange.withValues(alpha: 0.42),
                blurRadius: 26,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Container(
            width: 50,
            height: 50,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.cream,
            ),
          ),
        ),
      ),
    );
  }
}
