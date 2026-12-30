import 'dart:typed_data';

class TriplaneSampler {
  TriplaneSampler._(this._planes);

  static const int channels = 40;
  static const int planeSize = 64;
  static const int paddedSize = planeSize + 2;
  static const int featureCount = channels * 3;

  final List<Float32List> _planes;

  factory TriplaneSampler.fromPaddedPlanes(List<Float32List> planes) {
    if (planes.length != 3) {
      throw ArgumentError('Expected 3 triplanes, got ${planes.length}');
    }
    return TriplaneSampler._(planes);
  }

  factory TriplaneSampler.fromSceneCodes(Float32List sceneCodes) {
    const c = channels;
    const h = planeSize;
    const w = planeSize;
    const ps = paddedSize;
    final expected = 3 * c * h * w;
    if (sceneCodes.length != expected) {
      throw ArgumentError(
        'Expected $expected scene code values, got ${sceneCodes.length}',
      );
    }
    final planes = List<Float32List>.generate(
      3,
      (_) => Float32List(ps * ps * c),
    );
    for (var p = 0; p < 3; p++) {
      final out = planes[p];
      final planeBase = p * c * h * w;
      for (var ch = 0; ch < c; ch++) {
        final channelBase = planeBase + ch * h * w;
        for (var y = 0; y < h; y++) {
          final rowBase = channelBase + y * w;
          final outRowBase = ((y + 1) * ps + 1) * c + ch;
          for (var x = 0; x < w; x++) {
            out[outRowBase + x * c] = sceneCodes[rowBase + x];
          }
        }
      }
    }
    return TriplaneSampler._(planes);
  }

  List<Float32List> get paddedPlanes => _planes;

  Float32List sampleGridChunk({
    required int grid,
    required int start,
    required int count,
  }) {
    final out = Float32List(count * featureCount);
    final axisX0 = Int32List(grid);
    final axisF = Float32List(grid);
    for (var i = 0; i < grid; i++) {
      final value = grid == 1 ? 0.0 : -1.0 + 2.0 * i / (grid - 1);
      final p = (value + 1.0) * (planeSize / 2.0) - 0.5;
      final i0 = p.floor();
      axisX0[i] = i0;
      axisF[i] = p - i0;
    }
    final n2 = grid * grid;
    for (var k = 0; k < count; k++) {
      final flat = start + k;
      final ix = flat ~/ n2;
      final rem = flat - ix * n2;
      final iy = rem ~/ grid;
      final iz = rem - iy * grid;
      final outOffset = k * featureCount;
      _samplePlane(
        _planes[0],
        axisX0[ix],
        axisF[ix],
        axisX0[iy],
        axisF[iy],
        out,
        outOffset,
      );
      _samplePlane(
        _planes[1],
        axisX0[ix],
        axisF[ix],
        axisX0[iz],
        axisF[iz],
        out,
        outOffset + channels,
      );
      _samplePlane(
        _planes[2],
        axisX0[iy],
        axisF[iy],
        axisX0[iz],
        axisF[iz],
        out,
        outOffset + channels * 2,
      );
    }
    return out;
  }

  Float32List samplePoints(Float32List xyz) {
    final count = xyz.length ~/ 3;
    final out = Float32List(count * featureCount);
    for (var i = 0; i < count; i++) {
      final x = _clampUnit(xyz[i * 3]);
      final y = _clampUnit(xyz[i * 3 + 1]);
      final z = _clampUnit(xyz[i * 3 + 2]);
      final px = (x + 1.0) * (planeSize / 2.0) - 0.5;
      final py = (y + 1.0) * (planeSize / 2.0) - 0.5;
      final pz = (z + 1.0) * (planeSize / 2.0) - 0.5;
      final x0 = px.floor();
      final y0 = py.floor();
      final z0 = pz.floor();
      final fx = px - x0;
      final fy = py - y0;
      final fz = pz - z0;
      final outOffset = i * featureCount;
      _samplePlane(_planes[0], x0, fx, y0, fy, out, outOffset);
      _samplePlane(
        _planes[1],
        x0,
        fx,
        z0,
        fz,
        out,
        outOffset + channels,
      );
      _samplePlane(
        _planes[2],
        y0,
        fy,
        z0,
        fz,
        out,
        outOffset + channels * 2,
      );
    }
    return out;
  }

  static double _clampUnit(double value) {
    if (value < -1.0) return -1.0;
    if (value > 1.0) return 1.0;
    return value;
  }
}

void _samplePlane(
  Float32List plane,
  int x0,
  double fx,
  int y0,
  double fy,
  Float32List out,
  int outOffset,
) {
  const c = TriplaneSampler.channels;
  const ps = TriplaneSampler.paddedSize;
  final rowA = (y0 + 1) * ps;
  final rowB = rowA + ps;
  final colA = x0 + 1;
  final colB = colA + 1;
  final i00 = (rowA + colA) * c;
  final i10 = (rowA + colB) * c;
  final i01 = (rowB + colA) * c;
  final i11 = (rowB + colB) * c;
  final w00 = (1.0 - fx) * (1.0 - fy);
  final w10 = fx * (1.0 - fy);
  final w01 = (1.0 - fx) * fy;
  final w11 = fx * fy;
  for (var ch = 0; ch < c; ch++) {
    out[outOffset + ch] =
        w00 * plane[i00 + ch] +
        w10 * plane[i10 + ch] +
        w01 * plane[i01 + ch] +
        w11 * plane[i11 + ch];
  }
}

class GridSampleRequest {
  const GridSampleRequest({
    required this.planes,
    required this.grid,
    required this.start,
    required this.count,
  });

  final List<Float32List> planes;
  final int grid;
  final int start;
  final int count;
}

Float32List sampleGridChunkTask(GridSampleRequest request) {
  return TriplaneSampler.fromPaddedPlanes(request.planes).sampleGridChunk(
    grid: request.grid,
    start: request.start,
    count: request.count,
  );
}

class PointsSampleRequest {
  const PointsSampleRequest({required this.planes, required this.xyz});

  final List<Float32List> planes;
  final Float32List xyz;
}

Float32List samplePointsTask(PointsSampleRequest request) {
  return TriplaneSampler.fromPaddedPlanes(
    request.planes,
  ).samplePoints(request.xyz);
}
