import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/data/prototype_store.dart';
import 'package:take_a_shot_to_3d/features/generating/triposr_pipeline.dart';
import 'package:take_a_shot_to_3d/features/viewer/glb_mesh.dart';
import 'package:take_a_shot_to_3d/features/viewer/viewer_page.dart';
import 'package:take_a_shot_to_3d/shared/widgets/studio_widgets.dart';

class GeneratingPage extends StatefulWidget {
  const GeneratingPage({
    super.key,
    this.name = '沙灘狗',
    this.freeze = false,
    this.gridResolution,
    this.precision,
    this.photoBytes,
    this.maskBytes,
  });

  final String name;
  final bool freeze;
  final int? gridResolution;
  final String? precision;
  final Uint8List? photoBytes;
  final Uint8List? maskBytes;

  @override
  State<GeneratingPage> createState() => _GeneratingPageState();
}

class _GeneratingPageState extends State<GeneratingPage> {
  static const List<double> _stageCuts = [0.08, 0.45, 0.78, 1.0];

  static const List<String> _steps = ['前處理', '編碼', '解碼', '封裝'];

  late double _progress;
  bool _navigated = false;
  bool _running = false;
  TripoSRCancelToken? _cancelToken;
  String? _error;
  String _stageMessage = '';

  @override
  void initState() {
    super.initState();
    _progress = widget.freeze ? 0.62 : 0.0;
    if (!widget.freeze) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runGeneration();
      });
    }
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  Future<void> _runGeneration() async {
    if (_running || _navigated || !mounted) return;
    final store = PrototypeStore.instance;
    final grid = widget.gridResolution ?? store.resolution;
    final precision = widget.precision ?? store.precision;
    final token = TripoSRCancelToken();
    setState(() {
      _running = true;
      _error = null;
      _cancelToken = token;
      _progress = 0;
      _stageMessage = '';
    });
    try {
      if (kIsWeb) {
        await _runWebDemoGeneration(token, grid, precision);
        return;
      }
      final result = await const TripoSRPipeline().generate(
        photoBytes: widget.photoBytes,
        maskBytes: widget.maskBytes,
        gridResolution: grid,
        precision: precision,
        cancelToken: token,
        onProgress: (progress) {
          if (!mounted || token.isCancelled || _navigated) return;
          setState(() {
            _progress = progress.progress;
            _stageMessage = progress.message;
          });
        },
      );
      if (!mounted || token.isCancelled || _navigated) return;
      final item = LibraryItem(
        id: 'generated-${DateTime.now().millisecondsSinceEpoch}',
        name: widget.name,
        status: LibraryStatus.ready,
        progress: 1,
        favorite: false,
        modelPath: result.modelPath,
        sourceAsset: widget.photoBytes == null
            ? 'assets/images/dog_beach.jpg'
            : null,
        sourceBytes: widget.photoBytes,
        thumbAsset: widget.photoBytes == null
            ? 'assets/images/dog_thumb.jpg'
            : null,
        triangles: result.triangleCount,
        vertexCount: result.vertexCount,
        bytes: result.glbBytes.length,
        gridResolution: result.gridResolution,
        precision: result.precision,
        timeLabel: '剛剛',
      );
      store.insertItem(0, item);
      setState(() {
        _progress = 1;
        _running = false;
        _stageMessage = '完成';
      });
      _complete(item);
    } on TripoSRCancelledException {
      if (mounted && !_navigated) {
        setState(() {
          _running = false;
          _stageMessage = '';
        });
      }
    } catch (error) {
      if (!mounted || token.isCancelled || _navigated) return;
      setState(() {
        _running = false;
        _error = error is TripoSRException ? error.message : '$error';
        _stageMessage = '生成失敗';
      });
    }
  }

  Future<void> _runWebDemoGeneration(
    TripoSRCancelToken token,
    int grid,
    String precision,
  ) async {
    const totalMs = 9000;
    const messages = ['讀取照片與遮罩', '編碼主體特徵', '重建 3D 幾何', '封裝 GLB'];
    final watch = Stopwatch()..start();
    while (mounted && !token.isCancelled && !_navigated) {
      final t = (watch.elapsedMilliseconds / totalMs).clamp(0.0, 1.0);
      final index = t < 0.08
          ? 0
          : t < 0.45
          ? 1
          : t < 0.78
          ? 2
          : 3;
      setState(() {
        _progress = t;
        _stageMessage = messages[index];
      });
      if (t >= 1) break;
      await Future<void>.delayed(const Duration(milliseconds: 64));
    }
    if (!mounted || token.isCancelled || _navigated) return;
    final data = await rootBundle.load('assets/models/bird.glb');
    final glbBytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final mesh = parseGlbMesh(glbBytes);
    if (!mounted || token.isCancelled || _navigated) return;
    final item = LibraryItem(
      id: 'web-bird-${DateTime.now().millisecondsSinceEpoch}',
      name: widget.name,
      status: LibraryStatus.ready,
      progress: 1,
      favorite: false,
      modelAsset: 'assets/models/bird.glb',
      sourceAsset: 'assets/images/dog_beach.jpg',
      sourceBytes: widget.photoBytes,
      thumbAsset: 'assets/images/dog_thumb.jpg',
      triangles: mesh.triangleCount,
      vertexCount: mesh.vertexCount,
      bytes: glbBytes.length,
      gridResolution: grid,
      precision: precision,
      timeLabel: '剛剛',
    );
    PrototypeStore.instance.insertItem(0, item);
    setState(() {
      _progress = 1;
      _running = false;
      _stageMessage = '完成';
    });
    _complete(item);
  }

  void _complete(LibraryItem item) {
    if (_navigated || !mounted) return;
    _navigated = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            ViewerPage(args: ViewerArgs.fromItem(item), openDrawer: false),
      ),
    );
  }

  Future<void> _cancel() async {
    if (_error != null) {
      _navigated = true;
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        navigator.pushReplacementNamed('/picker');
      }
      return;
    }
    final confirmed = await showStudioConfirmDialog(
      context,
      title: '要取消這次生成嗎？',
      message: '目前的進度不會被保留；回到選取頁後可以重新開始。',
      confirmLabel: '取消生成',
      cancelLabel: '繼續生成',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _navigated = true;
    _cancelToken?.cancel();
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed('/picker');
    }
  }

  void _showInfo() {
    final store = PrototypeStore.instance;
    final grid = widget.gridResolution ?? store.resolution;
    final precision = widget.precision ?? store.precision;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('TripoSR ONNX · $precision · $grid³ · 全程離線 · 首次載入模型較久'),
        ),
      );
  }

  _StepProgress _stepState(double progress) {
    var start = 0.0;
    for (var i = 0; i < _stageCuts.length; i++) {
      final end = _stageCuts[i];
      if (progress < end) {
        final active = ((progress - start) / (end - start)).clamp(0.0, 1.0);
        return _StepProgress(
          doneCount: i,
          activeStep: i,
          activeProgress: active.toDouble(),
        );
      }
      start = end;
    }
    return const _StepProgress(doneCount: 4, activeStep: -1, activeProgress: 1);
  }

  String _stageLabel(_StepProgress state) {
    if (_stageMessage.isNotEmpty) return _stageMessage;
    return switch (state.activeStep) {
      0 => '影像前處理中',
      1 => 'TripoSR 編碼中',
      2 => '解碼中',
      3 => '建立網格中',
      _ => '完成',
    };
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final percent = (_progress * 100).clamp(0, 100).round();
    final stepState = _stepState(_progress);

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Transform.scale(
              scale: 1.12,
              child: ColorFiltered(
                colorFilter: const ColorFilter.mode(
                  Color(0x99040A07),
                  BlendMode.multiply,
                ),
                child: widget.photoBytes != null
                    ? Image.memory(
                        widget.photoBytes!,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -0.35),
                      )
                    : Image.asset(
                        'assets/images/dog_beach.jpg',
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -0.35),
                      ),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, 0.02),
                radius: 0.5,
                colors: [Color(0x47D8F25F), Color(0x00D8F25F)],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.32, 0.68, 1],
                colors: [
                  Color(0x730B1712),
                  Color(0x8C0B1712),
                  Color(0xD90B1712),
                  Color(0xF707100B),
                ],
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
                      icon: Icons.close_rounded,
                      size: 40,
                      iconSize: 18,
                      semanticLabel: _error != null ? '返回' : '取消生成',
                      onTap: _cancel,
                    ),
                    Expanded(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x1AF5F1E6),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0x2EF5F1E6)),
                          ),
                          child: const Text(
                            'STEP 3 / 4',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: AppColors.lime,
                              letterSpacing: 1.1,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                    CircleIconButton(
                      icon: Icons.info_outline_rounded,
                      size: 40,
                      iconSize: 18,
                      semanticLabel: '生成資訊',
                      onTap: _showInfo,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GENERATING · ${widget.precision ?? PrototypeStore.instance.precision}'
                        ' · ${widget.gridResolution ?? PrototypeStore.instance.resolution}³',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: AppColors.lime,
                          letterSpacing: 1.6,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '正在把你看到的，\n變成 '),
                            TextSpan(
                              text: '3D。',
                              style: TextStyle(color: AppColors.lime),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          color: AppColors.cream,
                          height: 1.12,
                          letterSpacing: -1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _error != null
                    ? _GenerationError(
                        message: _error!,
                        onRetry: _runGeneration,
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final orbitSize = math
                              .min(
                                300.0,
                                math.min(
                                  constraints.maxWidth - 32,
                                  constraints.maxHeight - 4,
                                ),
                              )
                              .clamp(0.0, 300.0)
                              .toDouble();
                          return Center(
                            child: SizedBox(
                              width: orbitSize,
                              height: orbitSize,
                              child: _GenerationOrbit(
                                size: orbitSize,
                                progress: _progress,
                                percent: percent,
                                stageLabel: _stageLabel(stepState),
                                photoBytes: widget.photoBytes,
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  decoration: BoxDecoration(
                    color: const Color(0x1AF5F1E6),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0x24F5F1E6)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40040A07),
                        blurRadius: 26,
                        offset: Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          for (var i = 0; i < _steps.length; i++)
                            Expanded(
                              child: _StepColumn(
                                title: _steps[i],
                                index: i,
                                state: stepState,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: Container(
                          height: 4,
                          color: const Color(0x1FF5F1E6),
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: _progress.clamp(0.0, 1.0),
                            child: Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [AppColors.lime, AppColors.orangeHot],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PressableScale(
                onTap: _cancel,
                pressedScale: 0.95,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x14F5F1E6),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0x29F5F1E6)),
                  ),
                  child: Text(
                    _error != null ? '返回' : '取消生成',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xBDF5F1E6),
                      height: 1,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 22 + bottomInset),
            ],
          ),
        ],
      ),
    );
  }
}

class _GenerationError extends StatelessWidget {
  const _GenerationError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Color(0x1FC9552E),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.error_outline_rounded,
                color: AppColors.orangeHot,
                size: 22,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '生成失敗',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.cream,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: Color(0xBDF5F1E6),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            PressableScale(
              onTap: onRetry,
              pressedScale: 0.95,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.lime,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  '重試',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                    height: 1,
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

class _GenerationOrbit extends StatelessWidget {
  const _GenerationOrbit({
    required this.size,
    required this.progress,
    required this.percent,
    required this.stageLabel,
    this.photoBytes,
  });

  final double size;
  final double progress;
  final int percent;
  final String stageLabel;
  final Uint8List? photoBytes;

  @override
  Widget build(BuildContext context) {
    final innerSize = size * 0.64;
    final modelSize = size * 0.6;
    return Stack(
      alignment: Alignment.center,
      children: [
        CustomPaint(
          size: Size.square(size),
          painter: _ProgressRingPainter(progress: progress),
        ),
        Container(
          width: innerSize,
          height: innerSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              center: Alignment(0, -0.3),
              colors: [Color(0x3DD8F25F), Color(0xA60B1712)],
              stops: [0, 0.72],
            ),
            border: Border.all(color: const Color(0x1FF5F1E6)),
          ),
        ),
        if (photoBytes != null)
          ClipOval(
            child: Image.memory(
              photoBytes!,
              width: modelSize,
              height: modelSize,
              fit: BoxFit.cover,
            ),
          )
        else
          Transform.rotate(
            angle: -0.12,
            child: Image.asset(
              'assets/images/dog_subject.png',
              width: modelSize,
              height: modelSize,
              fit: BoxFit.contain,
            ),
          ),
        Positioned(
          bottom: size * 0.02,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$percent',
                style: const TextStyle(
                  fontSize: 46,
                  fontWeight: FontWeight.w800,
                  color: AppColors.cream,
                  height: 0.95,
                  letterSpacing: -2.2,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  '%',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.lime,
                    height: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          top: size * 0.05,
          child: _OrbitChip(label: stageLabel, showDot: true),
        ),
        Positioned(
          right: 0,
          bottom: size * 0.18,
          child: const _OrbitChip(label: 'TripoSR 真 3D'),
        ),
      ],
    );
  }
}

class _OrbitChip extends StatelessWidget {
  const _OrbitChip({required this.label, this.showDot = false});

  final String label;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0x2EF5F1E6),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x2EF5F1E6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40040A07),
            blurRadius: 16,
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

class _StepProgress {
  const _StepProgress({
    required this.doneCount,
    required this.activeStep,
    required this.activeProgress,
  });

  final int doneCount;
  final int activeStep;
  final double activeProgress;
}

class _StepColumn extends StatelessWidget {
  const _StepColumn({
    required this.title,
    required this.index,
    required this.state,
  });

  final String title;
  final int index;
  final _StepProgress state;

  @override
  Widget build(BuildContext context) {
    final done = index < state.doneCount;
    final active = index == state.activeStep;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done
                ? AppColors.lime
                : (active ? AppColors.orangeHot : Colors.transparent),
            border: Border.all(
              color: done || active
                  ? Colors.transparent
                  : const Color(0x29F5F1E6),
            ),
            boxShadow: active
                ? const [
                    BoxShadow(
                      color: Color(0x38C9552E),
                      blurRadius: 0,
                      spreadRadius: 4,
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: done
              ? const Icon(
                  Icons.check_rounded,
                  size: 15,
                  color: AppColors.forest,
                )
              : active
              ? SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    value: state.activeProgress,
                    strokeWidth: 2,
                    color: AppColors.cream,
                    backgroundColor: const Color(0x38F5F1E6),
                  ),
                )
              : Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0x80F5F1E6),
                    height: 1,
                  ),
                ),
        ),
        const SizedBox(height: 5),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w600,
            color: done || active ? AppColors.cream : const Color(0x85F5F1E6),
            height: 1.15,
          ),
        ),
      ],
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  const _ProgressRingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringInset = size.shortestSide * 0.06;
    final radius = size.shortestSide / 2 - ringInset;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final stroke = math.max(10.0, size.shortestSide * 0.085);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = const Color(0x1FF5F1E6),
    );

    final sweep = math.pi * 2 * progress.clamp(0.0, 1.0);
    if (sweep <= 0.001) return;

    const start = -math.pi / 2;
    final shader = const SweepGradient(
      startAngle: -math.pi / 2,
      endAngle: math.pi * 1.5,
      colors: [
        AppColors.lime,
        AppColors.lime,
        AppColors.cream,
        AppColors.orangeHot,
      ],
      stops: [0, 0.28, 0.72, 1],
    ).createShader(rect);

    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 6
        ..strokeCap = StrokeCap.round
        ..shader = shader
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16)
        ..color = const Color(0x66D8F25F),
    );
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = shader,
    );

    final tipAngle = start + sweep;
    final tip =
        center + Offset(math.cos(tipAngle), math.sin(tipAngle)) * radius;
    canvas.drawCircle(tip, stroke * 0.32, Paint()..color = AppColors.cream);
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
