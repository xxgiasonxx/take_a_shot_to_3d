import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:take_a_shot_to_3d/features/generating/glb_writer.dart';
import 'package:take_a_shot_to_3d/features/generating/marching_tetrahedra.dart';
import 'package:take_a_shot_to_3d/features/generating/triposr_preprocess.dart';
import 'package:take_a_shot_to_3d/features/generating/triposr_sampler.dart';
import 'package:take_a_shot_to_3d/features/viewer/glb_mesh.dart';

class _DecodedImage {
  const _DecodedImage(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

Future<_DecodedImage> _decodeAsset(String asset) async {
  final data = await rootBundle.load(asset);
  final encoded = data.buffer.asUint8List(
    data.offsetInBytes,
    data.lengthInBytes,
  );
  final codec = await ui.instantiateImageCodec(encoded);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final bytes = byteData!.buffer.asUint8List();
  final result = _DecodedImage(
    Uint8List.fromList(bytes),
    image.width,
    image.height,
  );
  image.dispose();
  codec.dispose();
  return result;
}

ExtractedMesh _extractSphere({int grid = 17}) {
  final density = Float32List(grid * grid * grid);
  final center = (grid - 1) / 2.0;
  final n2 = grid * grid;
  for (var x = 0; x < grid; x++) {
    for (var y = 0; y < grid; y++) {
      for (var z = 0; z < grid; z++) {
        final dx = x - center;
        final dy = y - center;
        final dz = z - center;
        final dist2 = dx * dx + dy * dy + dz * dz;
        density[x * n2 + y * grid + z] = 30.0 - dist2 * 0.25;
      }
    }
  }
  return extractIsosurface(
    MarchingTetrahedraRequest(
      density: density,
      grid: grid,
      radius: 1.0,
      threshold: 25.0,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TriplaneSampler', () {
    test('maps scene codes into zero-padded planes', () {
      const n = 64;
      const c = 40;
      final codes = Float32List(3 * c * n * n);
      for (var p = 0; p < 3; p++) {
        for (var ch = 0; ch < c; ch++) {
          for (var y = 0; y < n; y++) {
            for (var x = 0; x < n; x++) {
              codes[((p * c + ch) * n + y) * n + x] =
                  p * 100000.0 + ch * 1000.0 + y * 10.0 + x;
            }
          }
        }
      }
      final sampler = TriplaneSampler.fromSceneCodes(codes);
      final planes = sampler.paddedPlanes;
      for (var p = 0; p < 3; p++) {
        final plane = planes[p];
        for (var ch = 0; ch < c; ch++) {
          for (var y = 0; y < n; y++) {
            for (var x = 0; x < n; x++) {
              final padded = plane[((y + 1) * 66 + (x + 1)) * c + ch];
              final source = codes[((p * c + ch) * n + y) * n + x];
              expect(padded, source);
            }
          }
        }
        expect(plane[0], 0.0);
        expect(plane[((0 * 66) + 1) * c], 0.0);
        expect(plane[((65 * 66) + 65) * c + c - 1], 0.0);
      }
    });

    test('bilinearly samples all three planes on a grid', () {
      const c = 40;
      const ps = 66;
      final planes = List<Float32List>.generate(3, (p) {
        final plane = Float32List(ps * ps * c);
        for (var y = 0; y < ps; y++) {
          for (var x = 0; x < ps; x++) {
            for (var ch = 0; ch < c; ch++) {
              plane[(y * ps + x) * c + ch] =
                  p * 100000.0 + ch * 100.0 + x * 3.0 + y * 7.0;
            }
          }
        }
        return plane;
      });
      final sampler = TriplaneSampler.fromPaddedPlanes(planes);
      const grid = 5;
      final features = sampler.sampleGridChunk(
        grid: grid,
        start: 0,
        count: grid * grid * grid,
      );
      final n2 = grid * grid;
      for (var flat = 0; flat < grid * grid * grid; flat++) {
        final ix = flat ~/ n2;
        final rem = flat - ix * n2;
        final iy = rem ~/ grid;
        final iz = rem - iy * grid;
        final xVal = -1.0 + 2.0 * ix / (grid - 1);
        final yVal = -1.0 + 2.0 * iy / (grid - 1);
        final zVal = -1.0 + 2.0 * iz / (grid - 1);
        final px = (xVal + 1.0) * 32.0 - 0.5;
        final py = (yVal + 1.0) * 32.0 - 0.5;
        final pz = (zVal + 1.0) * 32.0 - 0.5;
        for (var ch = 0; ch < c; ch++) {
          final outBase = flat * 120 + ch;
          expect(
            features[outBase],
            closeTo(ch * 100.0 + (px + 1.0) * 3.0 + (py + 1.0) * 7.0, 1e-3),
          );
          expect(
            features[outBase + c],
            closeTo(
              100000.0 + ch * 100.0 + (px + 1.0) * 3.0 + (pz + 1.0) * 7.0,
              1e-3,
            ),
          );
          expect(
            features[outBase + 2 * c],
            closeTo(
              200000.0 + ch * 100.0 + (py + 1.0) * 3.0 + (pz + 1.0) * 7.0,
              1e-3,
            ),
          );
        }
      }
    });
  });

  group('Marching tetrahedra', () {
    test('extracts a watertight outward-facing sphere', () {
      final mesh = _extractSphere();
      expect(mesh.vertexCount, greaterThan(100));
      expect(mesh.triangleCount, greaterThan(100));
      expect(mesh.indices.length % 3, 0);

      var minNorm = double.infinity;
      var maxNorm = -double.infinity;
      for (var i = 0; i < mesh.vertexCount; i++) {
        final x = mesh.positions[i * 3];
        final y = mesh.positions[i * 3 + 1];
        final z = mesh.positions[i * 3 + 2];
        final r = math.sqrt(x * x + y * y + z * z);
        minNorm = math.min(minNorm, r);
        maxNorm = math.max(maxNorm, r);
      }
      expect(minNorm, closeTo(0.56, 0.03));
      expect(maxNorm, closeTo(0.56, 0.03));

      final edgeCounts = <int, int>{};
      for (var i = 0; i < mesh.indices.length; i += 3) {
        final a = mesh.indices[i];
        final b = mesh.indices[i + 1];
        final c = mesh.indices[i + 2];
        for (final pair in [[a, b], [b, c], [c, a]]) {
          final lo = math.min(pair[0], pair[1]);
          final hi = math.max(pair[0], pair[1]);
          final key = lo * mesh.vertexCount + hi;
          edgeCounts[key] = (edgeCounts[key] ?? 0) + 1;
        }
      }
      expect(edgeCounts.values.every((count) => count == 2), isTrue);

      var outward = 0;
      var nonDegenerate = 0;
      for (var i = 0; i < mesh.indices.length; i += 3) {
        final a = mesh.indices[i] * 3;
        final b = mesh.indices[i + 1] * 3;
        final c = mesh.indices[i + 2] * 3;
        final ax = mesh.positions[a];
        final ay = mesh.positions[a + 1];
        final az = mesh.positions[a + 2];
        final ux = mesh.positions[b] - ax;
        final uy = mesh.positions[b + 1] - ay;
        final uz = mesh.positions[b + 2] - az;
        final vx = mesh.positions[c] - ax;
        final vy = mesh.positions[c + 1] - ay;
        final vz = mesh.positions[c + 2] - az;
        final nx = uy * vz - uz * vy;
        final ny = uz * vx - ux * vz;
        final nz = ux * vy - uy * vx;
        final cx = (mesh.positions[a] + mesh.positions[b] + mesh.positions[c]) /
            3.0;
        final cy =
            (mesh.positions[a + 1] +
                mesh.positions[b + 1] +
                mesh.positions[c + 1]) /
            3.0;
        final cz =
            (mesh.positions[a + 2] +
                mesh.positions[b + 2] +
                mesh.positions[c + 2]) /
            3.0;
        final nLen = math.sqrt(nx * nx + ny * ny + nz * nz);
        if (nLen < 1e-6) continue;
        nonDegenerate++;
        if (nx * cx + ny * cy + nz * cz > 0) outward++;
      }
      expect(outward / nonDegenerate, greaterThan(0.99));
    });
  });

  test('GLB writer round-trips through GlbMesh parser', () {
    final mesh = _extractSphere();
    final colors = Float32List(mesh.vertexCount * 3);
    for (var i = 0; i < mesh.vertexCount; i++) {
      colors[i * 3] = 0.25;
      colors[i * 3 + 1] = 0.5;
      colors[i * 3 + 2] = 0.75;
    }
    final glb = writeGlb(
      positions: mesh.positions,
      colors: colors,
      indices: mesh.indices,
    );
    expect(glb.length, greaterThan(100));
    final parsed = parseGlbMesh(glb);
    expect(parsed.triangleCount, mesh.triangleCount);
    expect(parsed.vertexCount, mesh.vertexCount);
    expect(parsed.xExtent, closeTo(1.0, 0.05));
    final out = Uint8List.sublistView(glb, 0, 4);
    expect(String.fromCharCodes(out), 'glTF');
  });

  test('preprocessing matches the POC 512 input', () async {
    final photo = await _decodeAsset('assets/images/dog_beach.jpg');
    final mask = await _decodeAsset('assets/images/dog_mask.png');
    final cutout = await _decodeAsset('assets/images/dog_cutout.png');
    expect(photo.width, mask.width);
    expect(photo.height, mask.height);
    final input = preprocessPhotoAndMask(
      photoRgba: photo.bytes,
      maskRgba: mask.bytes,
      width: photo.width,
      height: photo.height,
    );
    expect(input.size, 512);
    expect(input.tensor.length, 512 * 512 * 3);
    final plane = 512 * 512;
    var mse = 0.0;
    var maxDiff = 0.0;
    var expectedMean = 0.0;
    for (var i = 0; i < plane; i++) {
      for (var c = 0; c < 3; c++) {
        final expected = cutout.bytes[i * 4 + c] / 255.0;
        expectedMean += expected;
        final diff = input.tensor[c * plane + i] - expected;
        if (diff.abs() > maxDiff) maxDiff = diff.abs();
        mse += diff * diff;
      }
    }
    mse /= plane * 3;
    expectedMean /= plane * 3;
    expect(cutout.width, 512);
    expect(cutout.height, 512);
    expect(expectedMean, greaterThan(0.2));
    expect(maxDiff, lessThan(0.6));
    expect(mse, lessThan(0.002));
  });
}
