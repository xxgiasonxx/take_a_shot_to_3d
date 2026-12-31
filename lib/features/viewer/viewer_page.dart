import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:take_a_shot_to_3d/app/prototype_config.dart';
import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/data/prototype_store.dart';
import 'package:take_a_shot_to_3d/features/viewer/model_stage.dart';
import 'package:take_a_shot_to_3d/shared/widgets/photo_preview.dart';
import 'package:take_a_shot_to_3d/shared/widgets/studio_widgets.dart';

class ViewerArgs {
  const ViewerArgs({
    required this.itemId,
    required this.name,
    this.modelAsset,
    this.modelPath,
    required this.sourceAsset,
    required this.thumbAsset,
    this.sourceBytes,
    required this.triangles,
    required this.vertexCount,
    required this.bytes,
    required this.gridResolution,
    required this.precision,
    required this.timeLabel,
    this.initialYaw = 0.62,
    this.initialPitch = -0.05,
    this.initialZoom = 1.0,
    this.favorite = false,
  });

  final String itemId;
  final String name;
  final String? modelAsset;
  final String? modelPath;
  final String sourceAsset;
  final String thumbAsset;
  final Uint8List? sourceBytes;
  final int triangles;
  final int vertexCount;
  final int bytes;
  final int gridResolution;
  final String precision;
  final String timeLabel;
  final double initialYaw;
  final double initialPitch;
  final double initialZoom;
  final bool favorite;

  factory ViewerArgs.dog({String? name}) {
    return ViewerArgs(
      itemId: 'dog-128',
      name: name ?? '沙灘狗',
      modelAsset: 'assets/models/dog.glb',
      sourceAsset: 'assets/images/dog_beach.jpg',
      thumbAsset: 'assets/images/dog_thumb.jpg',
      triangles: 22856,
      vertexCount: 11428,
      bytes: 458092,
      gridResolution: 128,
      precision: 'FP16',
      timeLabel: '剛剛',
      initialYaw: -0.65,
      initialPitch: 0.16,
      initialZoom: 1.0,
      favorite: true,
    );
  }

  factory ViewerArgs.avocado() {
    return ViewerArgs(
      itemId: 'avocado-128',
      name: '牛油果',
      modelAsset: 'assets/models/avocado.glb',
      sourceAsset: 'assets/images/avocado_cutout.png',
      thumbAsset: 'assets/images/avocado_thumb.jpg',
      triangles: 19984,
      vertexCount: 9994,
      bytes: 400684,
      gridResolution: 128,
      precision: 'FP16',
      timeLabel: '昨天',
      initialYaw: -0.65,
      initialPitch: 0.18,
      initialZoom: 1.08,
      favorite: false,
    );
  }

  factory ViewerArgs.fromItem(LibraryItem item) {
    if (item.modelPath != null) {
      return ViewerArgs(
        itemId: item.id,
        name: item.name,
        modelPath: item.modelPath,
        sourceAsset: item.sourceAsset ?? 'assets/images/dog_beach.jpg',
        thumbAsset: item.thumbAsset ?? 'assets/images/dog_thumb.jpg',
        sourceBytes: item.sourceBytes,
        triangles: item.triangles,
        vertexCount: item.vertexCount,
        bytes: item.bytes,
        gridResolution: item.gridResolution,
        precision: item.precision,
        timeLabel: item.timeLabel,
        initialYaw: -0.65,
        initialPitch: 0.16,
        initialZoom: 1.0,
        favorite: item.favorite,
      );
    }
    if (item.modelAsset != null) {
      final isAvocado = item.id == 'avocado-128';
      return ViewerArgs(
        itemId: item.id,
        name: item.name,
        modelAsset: item.modelAsset,
        sourceAsset: item.sourceAsset ?? 'assets/images/dog_beach.jpg',
        thumbAsset: item.thumbAsset ?? 'assets/images/dog_thumb.jpg',
        sourceBytes: item.sourceBytes,
        triangles: item.triangles,
        vertexCount: item.vertexCount,
        bytes: item.bytes,
        gridResolution: item.gridResolution,
        precision: item.precision,
        timeLabel: item.timeLabel,
        initialYaw: -0.65,
        initialPitch: isAvocado ? 0.18 : 0.16,
        initialZoom: isAvocado ? 1.08 : 1.0,
        favorite: item.favorite,
      );
    }
    if (item.id == 'avocado-128') return ViewerArgs.avocado();
    return ViewerArgs.dog(name: item.name);
  }
}

String _formatThousands(int value) {
  final raw = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final remaining = raw.length - i;
    if (i > 0 && remaining % 3 == 0) buffer.write(',');
    buffer.write(raw[i]);
  }
  return buffer.toString();
}

class ViewerPage extends StatefulWidget {
  const ViewerPage({
    super.key,
    this.args = const ViewerArgs(
      itemId: 'dog-128',
      name: '沙灘狗',
      modelAsset: 'assets/models/dog.glb',
      sourceAsset: 'assets/images/dog_beach.jpg',
      thumbAsset: 'assets/images/dog_thumb.jpg',
      triangles: 22856,
      vertexCount: 11428,
      bytes: 458092,
      gridResolution: 128,
      precision: 'FP16',
      timeLabel: '剛剛',
      favorite: true,
    ),
    this.openDrawer = false,
  });

  final ViewerArgs args;
  final bool openDrawer;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  final GlobalKey<ModelStageState> _stageKey = GlobalKey<ModelStageState>();
  late bool _autoRotate;
  late bool _favorite;
  late String _localName;
  bool _showInfo = false;

  @override
  void initState() {
    super.initState();
    _autoRotate = PrototypeConfig.autoRotate;
    _favorite = widget.args.favorite;
    _localName = widget.args.name;
    _showInfo = widget.openDrawer;
  }

  PrototypeStore get _store => PrototypeStore.instance;

  String _displayName(LibraryItem? item) => item?.name ?? _localName;

  void _handleBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    } else {
      navigator.pushReplacementNamed('/');
    }
  }

  void _toggleFavorite(LibraryItem? item) {
    HapticFeedback.selectionClick();
    if (item != null) {
      _store.toggleFavorite(item.id);
    } else {
      setState(() => _favorite = !_favorite);
    }
  }

  void _resetView() {
    HapticFeedback.selectionClick();
    _stageKey.currentState?.reset();
  }

  Future<void> _rename(String currentName) async {
    final controller = TextEditingController(text: currentName);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: AppColors.paper,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 26),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: const BorderSide(color: AppColors.borderPaper),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '重新命名',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onPaper,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderPaperStrong),
                  ),
                  alignment: Alignment.center,
                  child: TextField(
                    controller: controller,
                    autofocus: true,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.onPaper,
                    ),
                    cursorColor: AppColors.terracotta,
                    maxLength: 24,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      counterText: '',
                      hintText: '模型名稱',
                      hintStyle: TextStyle(color: AppColors.onPaperFaint),
                    ),
                    onSubmitted: (value) =>
                        Navigator.of(dialogContext).pop(value),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: SecondaryButton(
                        label: '取消',
                        height: 46,
                        onTap: () => Navigator.of(dialogContext).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PrimaryButton(
                        label: '儲存',
                        height: 46,
                        onTap: () =>
                            Navigator.of(dialogContext).pop(controller.text),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    controller.dispose();
    if (!mounted || result == null) return;
    final trimmed = result.trim();
    if (trimmed.isEmpty) return;
    final item = _store.byId(widget.args.itemId);
    if (item != null) {
      _store.rename(item.id, trimmed);
    }
    setState(() => _localName = trimmed);
  }

  Future<void> _share(LibraryItem? item) async {
    final name = _displayName(item);
    final bytes = item?.bytes ?? widget.args.bytes;
    await showStudioSheet<void>(
      context,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '分享模型',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.onPaper,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borderPaper),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.terracotta,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.view_in_ar_rounded,
                      color: AppColors.onInk,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$name.glb',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.onPaper,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'GLB · ${formatBytes(bytes)}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.onPaperMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: '分享 .glb 檔',
              icon: Icons.ios_share_rounded,
              onTap: () {
                Navigator.of(sheetContext).pop();
                HapticFeedback.lightImpact();
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(
                      content: Text('原型示意：正式版會以 share_plus 匯出 .glb'),
                    ),
                  );
              },
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: '儲存到檔案',
              icon: Icons.folder_outlined,
              onTap: () {
                Navigator.of(sheetContext).pop();
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(content: Text('已將 .glb 加入匯出佇列（原型示意）')),
                  );
              },
            ),
          ],
        );
      },
    );
  }

  void _handleEdit() {
    HapticFeedback.selectionClick();
    Navigator.of(context).pushReplacementNamed('/picker');
  }

  void _handleAr() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('AR 檢視為 Beta，將於後續版本提供')));
  }

  Future<void> _handleDelete(LibraryItem? item) async {
    final name = _displayName(item);
    final confirmed = await showStudioConfirmDialog(
      context,
      title: '刪除「$name」？',
      message: '將從本機移除這個 3D 模型，無法復原。',
      confirmLabel: '刪除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (item != null) _store.remove(item.id);
    HapticFeedback.mediumImpact();
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    } else {
      navigator.pushReplacementNamed('/');
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已刪除「$name」')));
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final item = store.byId(widget.args.itemId);
        final name = _displayName(item);
        final favorite = item?.favorite ?? _favorite;
        final bytes = item?.bytes ?? widget.args.bytes;

        return Scaffold(
          backgroundColor: AppColors.inkDeep,
          body: Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF0B1811), Color(0xFF040906)],
                  ),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(0, -0.06),
                        radius: 0.66,
                        colors: [Color(0x42D8F25F), Color(0x003D5F4D)],
                      ),
                    ),
                  ),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(0.82, -0.78),
                        radius: 0.62,
                        colors: [Color(0x47DB5C2E), Color(0x00DB5C2E)],
                      ),
                    ),
                  ),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _DotGridPainter()),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: topInset + 62,
                bottom: 128 + bottomInset,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    IgnorePointer(
                      child: Container(
                        width: 300,
                        height: 300,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [Color(0x57D8F25F), Color(0x00D8F25F)],
                            stops: [0, 0.68],
                          ),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: Align(
                        alignment: const Alignment(0, 0.22),
                        child: Container(
                          width: 232,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: const Color(0x1AD8F25F),
                            border: Border.all(color: const Color(0x4DD8F25F)),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33D8F25F),
                                blurRadius: 32,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: ModelStage(
                        key: _stageKey,
                        assetPath: widget.args.modelPath != null
                            ? null
                            : (widget.args.modelAsset ??
                                  'assets/models/dog.glb'),
                        filePath: widget.args.modelPath,
                        autoRotate: _autoRotate,
                        initialYaw: widget.args.initialYaw,
                        initialPitch: widget.args.initialPitch,
                        initialZoom: widget.args.initialZoom,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 250,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x00070D0A),
                          Color(0xD9070D0A),
                          Color(0xFA070D0A),
                        ],
                        stops: [0, 0.72, 1],
                      ),
                    ),
                  ),
                ),
              ),
              if (MediaQuery.sizeOf(context).height >= 700) ...[
                Positioned(
                  top: topInset + 132,
                  left: 14,
                  child: IgnorePointer(
                    child: _GlassChip(
                      label:
                          '${(widget.args.triangles / 1000).toStringAsFixed(1)}k tris',
                      showDot: true,
                    ),
                  ),
                ),
                Positioned(
                  top: topInset + 310,
                  right: 10,
                  child: const IgnorePointer(
                    child: _GlassChip(label: '即時 GLB'),
                  ),
                ),
                Positioned(
                  left: 26,
                  bottom: 176 + bottomInset,
                  child: IgnorePointer(
                    child: _GlassChip(label: formatBytes(bytes)),
                  ),
                ),
              ],
              Positioned(
                top: topInset + 10,
                left: 16,
                right: 16,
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
                      child: Center(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _rename(name),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.onInk,
                                        letterSpacing: 0.2,
                                        height: 1.15,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.edit_rounded,
                                    size: 11,
                                    color: AppColors.onInkMuted,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'GLB · ${formatBytes(bytes)}',
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0x80F5F1E6),
                                  letterSpacing: 0.5,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    CircleIconButton(
                      icon: favorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      active: favorite,
                      size: 40,
                      iconSize: 18,
                      semanticLabel: '最愛',
                      onTap: () => _toggleFavorite(item),
                    ),
                    const SizedBox(width: 7),
                    CircleIconButton(
                      icon: Icons.info_outline_rounded,
                      size: 40,
                      iconSize: 18,
                      semanticLabel: '模型資訊',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _showInfo = true);
                      },
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 12,
                bottom: 128 + bottomInset,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SquareTool(
                      icon: Icons.threesixty_rounded,
                      active: _autoRotate,
                      semanticLabel: '自動旋轉',
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _autoRotate = !_autoRotate);
                      },
                    ),
                    const SizedBox(height: 8),
                    _SquareTool(
                      icon: Icons.center_focus_strong_rounded,
                      semanticLabel: '重設視角',
                      onTap: _resetView,
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 16 + bottomInset,
                child: _ViewerActionBar(
                  onShare: () => _share(item),
                  onEdit: _handleEdit,
                  onAr: _handleAr,
                  onDelete: () => _handleDelete(item),
                ),
              ),
              if (_showInfo) ...[
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _showInfo = false),
                    child: const ColoredBox(color: Color(0xA6070D0A)),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _InfoSheet(
                    args: widget.args,
                    name: name,
                    bytes: bytes,
                    bottomInset: bottomInset,
                    onClose: () => setState(() => _showInfo = false),
                    onRename: () {
                      setState(() => _showInfo = false);
                      _rename(name);
                    },
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ViewerActionBar extends StatelessWidget {
  const _ViewerActionBar({
    required this.onShare,
    required this.onEdit,
    required this.onAr,
    required this.onDelete,
  });

  final VoidCallback onShare;
  final VoidCallback onEdit;
  final VoidCallback onAr;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 12),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0x140B1712)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x61040A07),
            blurRadius: 36,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _ActionItem(
              icon: Icons.ios_share_rounded,
              label: '分享',
              onTap: onShare,
            ),
          ),
          Expanded(
            child: _ActionItem(
              icon: Icons.tune_rounded,
              label: '編輯',
              onTap: onEdit,
            ),
          ),
          Expanded(
            child: _ActionItem(
              icon: Icons.view_in_ar_rounded,
              label: 'AR',
              onTap: onAr,
            ),
          ),
          Expanded(
            child: _ActionItem(
              icon: Icons.delete_outline_rounded,
              label: '刪除',
              color: AppColors.terracottaDeep,
              onTap: onDelete,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionItem extends StatelessWidget {
  const _ActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final danger = color != null;
    return PressableScale(
      onTap: onTap,
      pressedScale: 0.93,
      child: SizedBox(
        height: 62,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: danger ? const Color(0x24C9552E) : AppColors.cream2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: danger
                      ? const Color(0x1FC9552E)
                      : const Color(0x0F0B1712),
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 17,
                color: danger ? color : AppColors.forest,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w600,
                color: color ?? AppColors.onPaperMuted,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SquareTool extends StatelessWidget {
  const _SquareTool({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      pressedScale: 0.92,
      child: Semantics(
        button: true,
        label: semanticLabel,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: active ? AppColors.lime : const Color(0x1AF5F1E6),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? Colors.transparent : const Color(0x24F5F1E6),
            ),
            boxShadow: active
                ? const [
                    BoxShadow(
                      color: Color(0x38D8F25F),
                      blurRadius: 20,
                      offset: Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 17,
            color: active ? AppColors.forest : const Color(0xC2F5F1E6),
          ),
        ),
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.label, this.showDot = false});

  final String label;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x2EF5F1E6),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x2EF5F1E6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40040A07),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: AppColors.lime,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: AppColors.cream,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 22.0;
    final fadeCenter = Offset(size.width / 2, size.height * 0.48);
    final maxDistance = size.longestSide * 0.48;
    final paint = Paint();
    for (var y = spacing; y < size.height; y += spacing) {
      for (var x = spacing; x < size.width; x += spacing) {
        final distance = (Offset(x, y) - fadeCenter).distance;
        final fade = (1 - distance / maxDistance).clamp(0.0, 1.0);
        if (fade <= 0.02) continue;
        paint.color = Color.fromRGBO(245, 241, 230, 0.16 * fade);
        canvas.drawCircle(Offset(x, y), 1.1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) => false;
}

class _InfoSheet extends StatelessWidget {
  const _InfoSheet({
    required this.args,
    required this.name,
    required this.bytes,
    required this.bottomInset,
    required this.onClose,
    required this.onRename,
  });

  final ViewerArgs args;
  final String name;
  final int bytes;
  final double bottomInset;
  final VoidCallback onClose;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
        boxShadow: [
          BoxShadow(
            color: Color(0x70040A07),
            blurRadius: 44,
            offset: Offset(0, -16),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(18, 10, 18, 18 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0x290B1712),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '模型資訊',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.onPaper,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              CircleIconButton(
                icon: Icons.close_rounded,
                tone: CircleTone.paper,
                size: 34,
                iconSize: 16,
                semanticLabel: '關閉資訊',
                onTap: onClose,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderPaper),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: PhotoPreview(
                    assetPath: args.sourceAsset,
                    bytes: args.sourceBytes,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onPaper,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        PressableScale(
                          onTap: onRename,
                          child: const Padding(
                            padding: EdgeInsets.all(3),
                            child: Icon(
                              Icons.edit_rounded,
                              size: 13,
                              color: AppColors.onPaperMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'TripoSR · ${args.precision} · ${args.gridResolution}³',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.onPaperMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderPaper),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _InfoStat(
                        label: '三角面',
                        value: _formatThousands(args.triangles),
                      ),
                    ),
                    Expanded(
                      child: _InfoStat(
                        label: '頂點',
                        value: _formatThousands(args.vertexCount),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(height: 1, color: AppColors.borderPaper),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _InfoStat(
                        label: '檔案大小',
                        value: formatBytes(bytes),
                      ),
                    ),
                    Expanded(
                      child: _InfoStat(label: '建立時間', value: args.timeLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoStat extends StatelessWidget {
  const _InfoStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AppColors.onPaperMuted,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.onPaper,
            height: 1.25,
          ),
        ),
      ],
    );
  }
}
