import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/data/prototype_store.dart';
import 'package:take_a_shot_to_3d/features/generating/generating_page.dart';
import 'package:take_a_shot_to_3d/shared/widgets/photo_preview.dart';
import 'package:take_a_shot_to_3d/shared/widgets/studio_widgets.dart';

enum _PickTool { add, exclude }

class _PickerPin {
  const _PickerPin({
    required this.id,
    required this.x,
    required this.y,
    required this.positive,
  });

  final int id;
  final double x;
  final double y;
  final bool positive;
}

class PickerPage extends StatefulWidget {
  const PickerPage({
    super.key,
    this.photoBytes,
    this.maskBytes,
    this.maskOverlayBytes,
    this.initialName,
  });

  final Uint8List? photoBytes;
  final Uint8List? maskBytes;
  final Uint8List? maskOverlayBytes;
  final String? initialName;

  bool get hasPhoto => photoBytes != null && maskBytes != null;

  @override
  State<PickerPage> createState() => _PickerPageState();
}

class _PickerPageState extends State<PickerPage> {
  static const double _defaultPhotoAspect = 1171 / 1357;

  late final TextEditingController _nameController;
  double _photoAspect = _defaultPhotoAspect;

  bool _showAdvanced = false;
  bool _maskVisible = true;
  _PickTool _activeTool = _PickTool.add;
  int _nextPinId = 3;

  final List<_PickerPin> _pins = const [
    _PickerPin(id: 0, x: 0.445, y: 0.545, positive: true),
    _PickerPin(id: 1, x: 0.665, y: 0.675, positive: true),
    _PickerPin(id: 2, x: 0.845, y: 0.43, positive: false),
  ].toList();

  bool get _hasPositive => _pins.any((pin) => pin.positive);

  bool get _hasSelection => widget.hasPhoto || _hasPositive;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.initialName ?? (widget.hasPhoto ? '我的 3D 模型' : '沙灘狗'),
    );
    if (widget.hasPhoto) {
      _pins.clear();
      _maskVisible = true;
      _resolvePhotoAspect();
    }
  }

  Future<void> _resolvePhotoAspect() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.photoBytes!);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;
      frame.image.dispose();
      codec.dispose();
      if (!mounted || width <= 0 || height <= 0) return;
      setState(() => _photoAspect = width / height);
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _handleBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed('/');
    }
  }

  void _showTips() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('點一下照片加入主體；選「排除」再點背景可微調邊緣。')),
      );
  }

  void _addPinAt(Offset local, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final fx = (local.dx / size.width).clamp(0.04, 0.96).toDouble();
    final fy = (local.dy / size.height).clamp(0.04, 0.96).toDouble();
    HapticFeedback.selectionClick();
    setState(() {
      _pins.add(
        _PickerPin(
          id: _nextPinId++,
          x: fx,
          y: fy,
          positive: _activeTool == _PickTool.add,
        ),
      );
      if (_activeTool == _PickTool.add) _maskVisible = true;
    });
  }

  void _undo() {
    if (_pins.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pins.removeLast();
      if (!_hasPositive) _maskVisible = false;
    });
  }

  void _clear() {
    if (_pins.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pins.clear();
      _maskVisible = false;
    });
  }

  void _setTool(_PickTool tool) {
    HapticFeedback.selectionClick();
    setState(() => _activeTool = tool);
  }

  void _startGenerating() {
    if (!_hasSelection) return;
    HapticFeedback.mediumImpact();
    final name = _nameController.text.trim().isEmpty
        ? '未命名 3D 模型'
        : _nameController.text.trim();
    final store = PrototypeStore.instance;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GeneratingPage(
          name: name,
          gridResolution: store.resolution,
          precision: store.precision,
          photoBytes: widget.photoBytes,
          maskBytes: widget.maskBytes,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = PrototypeStore.instance;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 700;
              final cardMaxHeight = (constraints.maxHeight * 0.68)
                  .clamp(260.0, 520.0)
                  .toDouble();
              return Stack(
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 17, sigmaY: 17),
                    child: Transform.scale(
                      scale: 1.12,
                      child: ColorFiltered(
                        colorFilter: const ColorFilter.mode(
                          Color(0xB3040A07),
                          BlendMode.multiply,
                        ),
                        child: PhotoPreview(
                          assetPath: 'assets/images/dog_beach.jpg',
                          bytes: widget.photoBytes,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(0, -0.3),
                        radius: 0.62,
                        colors: [Color(0x2ED8F25F), Color(0x00D8F25F)],
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x3314261C), Color(0xAD0B1712)],
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      SizedBox(height: topInset + 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            CircleIconButton(
                              icon: Icons.arrow_back_ios_new_rounded,
                              iconSize: 16,
                              size: 40,
                              semanticLabel: '返回',
                              onTap: _handleBack,
                            ),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Text(
                                    'STEP 2 / 4',
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.lime,
                                      letterSpacing: 1.4,
                                      height: 1.2,
                                    ),
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    '選取物件',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.onInk,
                                      letterSpacing: 0.2,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            CircleIconButton(
                              icon: Icons.info_outline_rounded,
                              iconSize: 18,
                              size: 40,
                              semanticLabel: '選取提示',
                              onTap: _showTips,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                          child: LayoutBuilder(
                            builder: (context, stageConstraints) {
                              final maxWidth = stageConstraints.maxWidth;
                              final maxHeight = stageConstraints.maxHeight;
                              var width = maxWidth;
                              var height = width / _photoAspect;
                              if (height > maxHeight) {
                                height = maxHeight;
                                width = height * _photoAspect;
                              }
                              return Center(
                                child: SizedBox(
                                  width: width,
                                  height: height,
                                  child: _PhotoStage(
                                    size: Size(width, height),
                                    pins: _pins,
                                    photoBytes: widget.photoBytes,
                                    maskOverlayBytes: widget.maskOverlayBytes,
                                    maskVisible: widget.hasPhoto
                                        ? true
                                        : (_maskVisible && _hasPositive),
                                    showChips: !compact,
                                    onTap: (local) =>
                                        _addPinAt(local, Size(width, height)),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          12,
                          0,
                          12,
                          12 + bottomInset,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: cardMaxHeight),
                          child: _PickerBottomCard(
                            store: store,
                            nameController: _nameController,
                            showAdvanced: _showAdvanced,
                            hasSelection: _hasSelection,
                            activeTool: _activeTool,
                            canUndo: _pins.isNotEmpty,
                            canClear: _pins.isNotEmpty,
                            onTool: _setTool,
                            onUndo: _undo,
                            onClear: _clear,
                            onToggleAdvanced: () {
                              HapticFeedback.selectionClick();
                              setState(() => _showAdvanced = !_showAdvanced);
                            },
                            onGenerate: _hasSelection ? _startGenerating : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _PhotoStage extends StatelessWidget {
  const _PhotoStage({
    required this.size,
    required this.pins,
    required this.photoBytes,
    required this.maskOverlayBytes,
    required this.maskVisible,
    required this.showChips,
    required this.onTap,
  });

  final Size size;
  final List<_PickerPin> pins;
  final Uint8List? photoBytes;
  final Uint8List? maskOverlayBytes;
  final bool maskVisible;
  final bool showChips;
  final ValueChanged<Offset> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x73040A07),
            blurRadius: 40,
            offset: Offset(0, 20),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => onTap(details.localPosition),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PhotoPreview(
                assetPath: 'assets/images/dog_beach.jpg',
                bytes: photoBytes,
                fit: BoxFit.cover,
              ),
              if (maskVisible) ...[
                if (maskOverlayBytes != null)
                  Image.memory(maskOverlayBytes!, fit: BoxFit.cover)
                else if (photoBytes == null) ...[
                  Image.asset(
                    'assets/images/dog_mask_fill.png',
                    fit: BoxFit.cover,
                  ),
                  Image.asset(
                    'assets/images/dog_mask_edge.png',
                    fit: BoxFit.cover,
                  ),
                ],
              ],
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x40040A07),
                      Color(0x00FFFFFF),
                      Color(0x33040A07),
                    ],
                    stops: [0, 0.3, 1],
                  ),
                ),
              ),
              if (showChips && maskVisible)
                const Positioned(
                  left: 12,
                  top: 12,
                  child: _GlassChip(label: '主體已選取 98%'),
                ),
              if (showChips)
                const Positioned(
                  right: 12,
                  bottom: 12,
                  child: _GlassChip(label: '邊緣清晰'),
                ),
              for (final pin in pins)
                Positioned(
                  left: pin.x * size.width - 18,
                  top: pin.y * size.height - 18,
                  child: _PinMarker(
                    key: ValueKey<int>(pin.id),
                    positive: pin.positive,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.label});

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
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.lime,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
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

class _PinMarker extends StatelessWidget {
  const _PinMarker({super.key, required this.positive});

  final bool positive;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.55, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutBack,
      builder: (context, value, child) {
        return Transform.scale(scale: value, child: child);
      },
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: positive ? AppColors.orangeHot : AppColors.forest3,
          border: Border.all(
            color: positive ? const Color(0xCCF5F1E6) : const Color(0x66F5F1E6),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x52040A07),
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
            BoxShadow(color: Color(0x47F5F1E6), blurRadius: 0, spreadRadius: 4),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(
          positive ? Icons.add_rounded : Icons.remove_rounded,
          size: 20,
          color: positive ? AppColors.cream : AppColors.lime,
        ),
      ),
    );
  }
}

class _PickerBottomCard extends StatelessWidget {
  const _PickerBottomCard({
    required this.store,
    required this.nameController,
    required this.showAdvanced,
    required this.hasSelection,
    required this.activeTool,
    required this.canUndo,
    required this.canClear,
    required this.onTool,
    required this.onUndo,
    required this.onClear,
    required this.onToggleAdvanced,
    required this.onGenerate,
  });

  final PrototypeStore store;
  final TextEditingController nameController;
  final bool showAdvanced;
  final bool hasSelection;
  final _PickTool activeTool;
  final bool canUndo;
  final bool canClear;
  final ValueChanged<_PickTool> onTool;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback onToggleAdvanced;
  final VoidCallback? onGenerate;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.all(Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Color(0x61040A07),
            blurRadius: 44,
            offset: Offset(0, -18),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0x290B1712),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'SUBJECT',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: AppColors.orangeDeep,
                                letterSpacing: 1.6,
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AnimatedBuilder(
                              animation: nameController,
                              builder: (context, _) {
                                final name = nameController.text.trim();
                                return Text(
                                  name.isEmpty ? '未命名 3D 模型' : name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.onPaper,
                                    letterSpacing: -0.7,
                                    height: 1.1,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      StudioChip(
                        label: hasSelection ? '98% 完成' : '待選取',
                        highlight: hasSelection,
                        color: hasSelection ? null : AppColors.cream2,
                        borderColor: hasSelection
                            ? null
                            : AppColors.borderPaper,
                        fontSize: 9.5,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    hasSelection ? '保留主體，其餘透明。可加點或減點微調邊緣。' : '點一下照片中的物件開始選取。',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w400,
                      color: AppColors.onPaperMuted,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _ToolTile(
                          icon: Icons.add_rounded,
                          label: '加入',
                          active: activeTool == _PickTool.add,
                          onTap: () => onTool(_PickTool.add),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ToolTile(
                          icon: Icons.remove_rounded,
                          label: '排除',
                          active: activeTool == _PickTool.exclude,
                          onTap: () => onTool(_PickTool.exclude),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ToolTile(
                          icon: Icons.undo_rounded,
                          label: '復原',
                          enabled: canUndo,
                          onTap: canUndo ? onUndo : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ToolTile(
                          icon: Icons.restart_alt_rounded,
                          label: '清除',
                          enabled: canClear,
                          onTap: canClear ? onClear : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  PressableScale(
                    onTap: onToggleAdvanced,
                    pressedScale: 0.98,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: Color(0x140B1712)),
                          bottom: BorderSide(color: Color(0x140B1712)),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Text(
                            '進階設定',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '解析度 ${store.resolution} · 精度 ${store.precision}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: AppColors.onPaperMuted,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            showAdvanced
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 16,
                            color: AppColors.onPaperMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: showAdvanced
                        ? Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      '網格解析度',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.onPaperMuted,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${store.resolution}³',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.orangeDeep,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 7),
                                StudioSegmented<int>(
                                  options: const [
                                    SegOption(64, '64'),
                                    SegOption(96, '96'),
                                    SegOption(128, '128'),
                                    SegOption(160, '160'),
                                  ],
                                  value: store.resolution,
                                  height: 38,
                                  onChanged: store.setResolution,
                                ),
                                const SizedBox(height: 11),
                                const Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '模型精度',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.onPaperMuted,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 7),
                                StudioSegmented<String>(
                                  options: const [
                                    SegOption('FP16', 'FP16 · 高畫質'),
                                    SegOption('INT8', 'INT8 · 輕量'),
                                  ],
                                  value: store.precision,
                                  height: 38,
                                  onChanged: store.setPrecision,
                                ),
                                const SizedBox(height: 11),
                                Container(
                                  height: 46,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.card,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: AppColors.borderPaperStrong,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.drive_file_rename_outline_rounded,
                                        size: 16,
                                        color: AppColors.onPaperMuted,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: nameController,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: AppColors.onPaper,
                                          ),
                                          cursorColor: AppColors.orange,
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            border: InputBorder.none,
                                            hintText: '模型名稱',
                                            hintStyle: TextStyle(
                                              color: AppColors.onPaperFaint,
                                              fontSize: 13,
                                            ),
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: '生成 3D',
            trailing: const FusionArrowDisc(),
            height: 50,
            onTap: onGenerate,
          ),
        ],
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.label,
    this.active = false,
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: PressableScale(
        onTap: enabled ? onTap : null,
        pressedScale: 0.94,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 7),
          decoration: BoxDecoration(
            color: active ? AppColors.forest : const Color(0x0E0B1712),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: active ? AppColors.forest : const Color(0x140B1712),
            ),
            boxShadow: active
                ? const [
                    BoxShadow(
                      color: Color(0x310B1712),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Opacity(
            opacity: enabled ? 1 : 0.42,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: active ? AppColors.lime : AppColors.cream,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: active
                          ? Colors.transparent
                          : const Color(0x140B1712),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 16, color: AppColors.forest),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: active
                        ? const Color(0xB8F5F1E6)
                        : AppColors.onPaperMuted,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
