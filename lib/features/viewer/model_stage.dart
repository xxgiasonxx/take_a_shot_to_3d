import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';

import 'package:take_a_shot_to_3d/app/theme.dart';
import 'package:take_a_shot_to_3d/features/viewer/glb_mesh.dart';

/// 原型用的即時 3D 舞台：解析 POC 的 GLB，以頂點色 + 平滑法線光照
/// 透過 Canvas.drawVertices 繪製；支援拖曳旋轉、雙指縮放、雙擊重設。
/// 正式版檢視頁會換成 model_viewer_plus（`<model-viewer>` 載入同一份 GLB）。
class ModelStage extends StatefulWidget {
  const ModelStage({
    super.key,
    this.assetPath,
    this.filePath,
    this.autoRotate = true,
    this.initialYaw = 0.62,
    this.initialPitch = -0.05,
    this.initialZoom = 1.0,
  }) : assert(assetPath != null || filePath != null);

  final String? assetPath;
  final String? filePath;
  final bool autoRotate;
  final double initialYaw;
  final double initialPitch;
  final double initialZoom;

  @override
  State<ModelStage> createState() => ModelStageState();
}

class ModelStageState extends State<ModelStage>
    with SingleTickerProviderStateMixin {
  GlbMesh? _mesh;
  String? _error;
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  late double _yaw;
  late double _pitch;
  late double _zoom;
  double _baseZoom = 1;

  @override
  void initState() {
    super.initState();
    _resetViewState();
    _loadMesh();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didUpdateWidget(covariant ModelStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath ||
        oldWidget.filePath != widget.filePath) {
      _mesh = null;
      _error = null;
      _resetViewState();
      _loadMesh();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _resetViewState() {
    _yaw = widget.initialYaw;
    _pitch = widget.initialPitch;
    _zoom = widget.initialZoom;
    _baseZoom = widget.initialZoom;
  }

  Future<void> _loadMesh() async {
    final requestedAsset = widget.assetPath;
    final requestedFile = widget.filePath;
    try {
      final mesh = requestedFile != null
          ? await loadGlbMeshFile(requestedFile)
          : await loadGlbMesh(requestedAsset!);
      if (!mounted ||
          requestedAsset != widget.assetPath ||
          requestedFile != widget.filePath) {
        return;
      }
      setState(() {
        _mesh = mesh;
        _error = null;
      });
    } catch (error) {
      if (!mounted ||
          requestedAsset != widget.assetPath ||
          requestedFile != widget.filePath) {
        return;
      }
      setState(() => _error = '模型載入失敗');
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (!widget.autoRotate || _mesh == null) return;
    if (dt <= 0 || dt > 0.25) return;
    setState(() => _yaw += dt * 0.34);
  }

  void reset() {
    if (!mounted) return;
    setState(_resetViewState);
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;
    setState(() {
      _zoom = (_zoom - delta * 0.0015).clamp(0.62, 2.35).toDouble();
    });
  }

  @override
  Widget build(BuildContext context) {
    final mesh = _mesh;
    Widget child;
    if (mesh != null) {
      child = RepaintBoundary(
        child: CustomPaint(
          painter: _MeshPainter(
            mesh: mesh,
            yaw: _yaw,
            pitch: _pitch,
            zoom: _zoom,
          ),
          child: const SizedBox.expand(),
        ),
      );
    } else if (_error != null) {
      child = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.sync_problem_rounded,
              color: AppColors.onInkMuted,
              size: 30,
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AppColors.onInkMuted,
              ),
            ),
          ],
        ),
      );
    } else {
      child = Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: AppColors.lime.withValues(alpha: 0.9),
          ),
        ),
      );
    }

    return Listener(
      onPointerSignal: _handlePointerSignal,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: (_) => _baseZoom = _zoom,
        onScaleUpdate: (details) {
          setState(() {
            if (details.pointerCount <= 1) {
              _yaw += details.focalPointDelta.dx * 0.0075;
              _pitch = (_pitch + details.focalPointDelta.dy * 0.0055)
                  .clamp(-0.95, 0.95)
                  .toDouble();
            } else {
              _zoom = (_baseZoom * details.scale).clamp(0.62, 2.35).toDouble();
            }
          });
        },
        onDoubleTap: reset,
        child: child,
      ),
    );
  }
}

class _MeshPainter extends CustomPainter {
  _MeshPainter({
    required this.mesh,
    required this.yaw,
    required this.pitch,
    required this.zoom,
  });

  final GlbMesh? mesh;
  final double yaw;
  final double pitch;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final m = mesh;
    if (m == null || size.isEmpty) return;

    final n = m.vertexCount;
    final cy = math.cos(yaw);
    final sy = math.sin(yaw);
    final cp = math.cos(pitch);
    final sp = math.sin(pitch);

    const camDist = 2.25;
    final focal = math.min(size.width, size.height) * 1.6 * zoom;
    final center = Offset(size.width / 2 - 10, size.height * 0.46);

    final points = List<Offset>.filled(n, Offset.zero);
    final depth = Float32List(n);
    final colors = List<Color>.filled(n, const Color(0x00000000));

    // 主光（相機右上方）＋補光（左側）＋暖色輪廓光。
    const lx = 0.34, ly = 0.62, lz = 0.71;
    const fx = -0.79, fy = 0.12, fz = 0.60;

    for (var i = 0; i < n; i++) {
      final base = i * 3;
      final x = m.positions[base];
      final y = m.positions[base + 1];
      final z = m.positions[base + 2];

      final x1 = x * cy + z * sy;
      final z1 = -x * sy + z * cy;
      final y2 = y * cp - z1 * sp;
      final z2 = y * sp + z1 * cp;
      final persp = focal / (camDist - z2);
      points[i] = Offset(center.dx + x1 * persp, center.dy - y2 * persp);
      depth[i] = z2;

      final nx0 = m.normals[base];
      final ny0 = m.normals[base + 1];
      final nz0 = m.normals[base + 2];
      final nx1 = nx0 * cy + nz0 * sy;
      final nz1 = -nx0 * sy + nz0 * cy;
      final ny2 = ny0 * cp - nz1 * sp;
      final nz2 = ny0 * sp + nz1 * cp;

      var diff = nx1 * lx + ny2 * ly + nz2 * lz;
      if (diff < 0) diff = 0;
      var fill = nx1 * fx + ny2 * fy + nz2 * fz;
      if (fill < 0) fill = 0;
      final facing = nz2.abs().clamp(0.0, 1.0);
      final rim = math.pow(1 - facing, 2.4).toDouble() * 0.16;
      final shade = 0.37 + 0.72 * diff + 0.17 * fill;

      final r = (m.baseR[i] * shade + rim * 0.22 + 0.012).clamp(0.0, 1.0);
      final g = (m.baseG[i] * shade + rim * 0.34 + 0.014).clamp(0.0, 1.0);
      final b = (m.baseB[i] * shade + rim * 0.12 + 0.016).clamp(0.0, 1.0);
      colors[i] = Color.fromARGB(
        255,
        (r * 255).round(),
        (g * 255).round(),
        (b * 255).round(),
      );
    }

    // 柔和落地陰影。
    final projHeight = m.yExtent * focal / camDist;
    final projWidth = m.xExtent * focal / camDist;
    final shadowCenter = Offset(
      center.dx,
      center.dy + projHeight * 0.5 + projHeight * 0.08,
    );
    final shadowRect = Rect.fromCenter(
      center: shadowCenter,
      width: projWidth * 0.84,
      height: projWidth * 0.2,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..color = const Color(0x88000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );

    // 由遠到近排序三角面（畫家演算法），再用 drawVertices 一次繪製。
    final triCount = m.indices.length ~/ 3;
    final faceDepth = Float32List(triCount);
    final order = List<int>.generate(triCount, (i) => i);
    for (var t = 0; t < triCount; t++) {
      final a = m.indices[t * 3];
      final b = m.indices[t * 3 + 1];
      final c = m.indices[t * 3 + 2];
      faceDepth[t] = (depth[a] + depth[b] + depth[c]) / 3;
    }
    order.sort((a, b) {
      final cmp = faceDepth[a].compareTo(faceDepth[b]);
      return cmp != 0 ? cmp : a.compareTo(b);
    });
    final sorted = Uint32List(triCount * 3);
    for (var i = 0; i < triCount; i++) {
      final source = order[i] * 3;
      final dest = i * 3;
      sorted[dest] = m.indices[source];
      sorted[dest + 1] = m.indices[source + 1];
      sorted[dest + 2] = m.indices[source + 2];
    }

    final vertices = ui.Vertices(
      ui.VertexMode.triangles,
      points,
      colors: colors,
      indices: sorted,
    );
    canvas.drawVertices(
      vertices,
      BlendMode.srcOver,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _MeshPainter oldDelegate) {
    return oldDelegate.mesh != mesh ||
        oldDelegate.yaw != yaw ||
        oldDelegate.pitch != pitch ||
        oldDelegate.zoom != zoom;
  }
}
