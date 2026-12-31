import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:integration_test/integration_test.dart';

import 'package:take_a_shot_to_3d/features/generating/triposr_pipeline.dart';
import 'package:take_a_shot_to_3d/features/generating/triposr_sampler.dart';
import 'package:take_a_shot_to_3d/features/segmentation/foreground_segmenter.dart';
import 'package:take_a_shot_to_3d/features/viewer/glb_mesh.dart';

class _NpyFloat32 {
  const _NpyFloat32(this.data, this.shape);

  final Float32List data;
  final List<int> shape;
}

_NpyFloat32 _readNpy(String path) {
  final bytes = File(path).readAsBytesSync();
  if (bytes.length < 10 || bytes[0] != 0x93 || bytes[1] != 0x4E) {
    throw StateError('Not a npy file: $path');
  }
  final headerLen = bytes[8] | (bytes[9] << 8);
  final header = ascii.decode(bytes.sublist(10, 10 + headerLen));
  final shapeMatch = RegExp(r"'shape':\s*\(([^)]*)\)").firstMatch(header);
  if (shapeMatch == null) throw StateError('Missing shape in $path');
  final shape = shapeMatch
      .group(1)!
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .map(int.parse)
      .toList();
  final offset = 10 + headerLen;
  final count = (bytes.length - offset) ~/ 4;
  final data = Float32List(count);
  final view = ByteData.sublistView(bytes);
  for (var i = 0; i < count; i++) {
    data[i] = view.getFloat32(offset + i * 4, Endian.little);
  }
  return _NpyFloat32(data, shape);
}

String _findPocOut() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    final candidate = '${dir.path}/poc/triposr_onnx/out';
    if (Directory(candidate).existsSync()) return candidate;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError(
    'Cannot locate poc/triposr_onnx/out from ${Directory.current.path}',
  );
}

String _findModels() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    final candidate = '${dir.path}/poc/triposr_onnx/.cache/models';
    if (Directory(candidate).existsSync()) return candidate;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('Cannot locate local model directory');
}

Future<Float32List> _loadCutoutChw() async {
  final data = await rootBundle.load('assets/images/dog_cutout.png');
  final encoded = data.buffer.asUint8List(
    data.offsetInBytes,
    data.lengthInBytes,
  );
  final codec = await ui.instantiateImageCodec(encoded);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final rgba = byteData!.buffer.asUint8List();
  expect(image.width, 512);
  expect(image.height, 512);
  const plane = 512 * 512;
  final tensor = Float32List(plane * 3);
  for (var i = 0; i < plane; i++) {
    tensor[i] = rgba[i * 4] / 255.0;
    tensor[plane + i] = rgba[i * 4 + 1] / 255.0;
    tensor[plane * 2 + i] = rgba[i * 4 + 2] / 255.0;
  }
  image.dispose();
  codec.dispose();
  return tensor;
}

Future<Float32List> _runEncoder(String encoderPath, Float32List input) async {
  final ort = OnnxRuntime();
  final session = await ort.createSession(
    encoderPath,
    options: OrtSessionOptions(
      intraOpNumThreads: 8,
      interOpNumThreads: 1,
      providers: [OrtProvider.CPU],
    ),
  );
  final inputValue = await OrtValue.fromList(input, [1, 3, 512, 512]);
  Map<String, OrtValue> outputs;
  try {
    outputs = await session.run({session.inputNames.first: inputValue});
  } finally {
    await inputValue.dispose();
  }
  final output = outputs.values.first;
  final List<dynamic> flat;
  try {
    flat = await output.asFlattenedList();
  } finally {
    for (final value in outputs.values) {
      await value.dispose();
    }
    await session.close();
  }
  if (flat is Float32List) return flat;
  final out = Float32List(flat.length);
  for (var i = 0; i < flat.length; i++) {
    out[i] = (flat[i] as num).toDouble();
  }
  return out;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('encoder matches POC scene codes', (tester) async {
    final models = _findModels();
    final pocSceneCodes = _readNpy('${_findPocOut()}/scene_codes_fp16.npy');
    expect(pocSceneCodes.shape, [1, 3, 40, 64, 64]);
    final input = await _loadCutoutChw();
    final sceneCodes = await _runEncoder(
      '$models/triposr_encoder_fp16_single.onnx',
      input,
    );
    expect(sceneCodes.length, pocSceneCodes.data.length);
    var maxAbs = 0.0;
    var meanAbs = 0.0;
    var maxRef = 0.0;
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < sceneCodes.length; i++) {
      final a = sceneCodes[i];
      final b = pocSceneCodes.data[i];
      final diff = (a - b).abs();
      maxAbs = math.max(maxAbs, diff);
      meanAbs += diff;
      maxRef = math.max(maxRef, b.abs());
      dot += a * b;
      normA += a * a;
      normB += b * b;
    }
    meanAbs /= sceneCodes.length;
    final cosine = dot / (math.sqrt(normA) * math.sqrt(normB));
    // ignore: avoid_print
    print(
      'VERIFY encoder: maxAbs=$maxAbs meanAbs=$meanAbs '
      'maxRef=$maxRef cosine=$cosine',
    );
    expect(cosine, greaterThan(0.9999));
    expect(meanAbs, lessThan(1.0));
  });

  testWidgets('triplane sampling and decoder match POC density grid', (
    tester,
  ) async {
    final models = _findModels();
    final pocOut = _findPocOut();
    final sceneCodes = _readNpy('$pocOut/scene_codes_fp16.npy');
    final pocDensity = _readNpy('$pocOut/density_fp16_res128.npy');
    expect(pocDensity.shape, [128, 128, 128]);
    const n = 128;
    const total = n * n * n;
    final sampler = TriplaneSampler.fromSceneCodes(sceneCodes.data);
    final ort = OnnxRuntime();
    final decoder = await ort.createSession(
      '$models/triposr_decoder_single.onnx',
      options: OrtSessionOptions(
        intraOpNumThreads: 8,
        interOpNumThreads: 1,
        providers: [OrtProvider.CPU],
      ),
    );
    final volume = Float32List(total);
    const chunk = 65536;
    for (var start = 0; start < total; start += chunk) {
      final count = math.min(chunk, total - start);
      final features = sampler.sampleGridChunk(
        grid: n,
        start: start,
        count: count,
      );
      final input = await OrtValue.fromList(features, [1, count, 120]);
      Map<String, OrtValue> outputs;
      try {
        outputs = await decoder.run({decoder.inputNames.first: input});
      } finally {
        await input.dispose();
      }
      final output = outputs.values.first;
      final List<dynamic> flat;
      try {
        flat = await output.asFlattenedList();
      } finally {
        for (final value in outputs.values) {
          await value.dispose();
        }
      }
      for (var i = 0; i < count; i++) {
        final raw = (flat[i * 4] as num).toDouble() - 1.0;
        volume[start + i] = math.exp(raw.clamp(-50.0, 50.0).toDouble());
      }
    }
    await decoder.close();

    var maxAbs = 0.0;
    var meanAbs = 0.0;
    var maxRef = 0.0;
    var mismatchedOccupancy = 0;
    var refOccupied = 0;
    for (var i = 0; i < total; i++) {
      final a = volume[i];
      final b = pocDensity.data[i];
      final diff = (a - b).abs();
      if (diff > maxAbs) maxAbs = diff;
      meanAbs += diff;
      if (b.abs() > maxRef) maxRef = b.abs();
      final aIn = a > 25.0;
      final bIn = b > 25.0;
      if (bIn) refOccupied++;
      if (aIn != bIn) mismatchedOccupancy++;
    }
    meanAbs /= total;
    final occupancyDelta = mismatchedOccupancy / math.max(1, refOccupied);
    // ignore: avoid_print
    print(
      'VERIFY density: maxAbs=$maxAbs meanAbs=$meanAbs maxRef=$maxRef '
      'mismatchedOccupancy=$mismatchedOccupancy/$refOccupied '
      'occupancyDelta=$occupancyDelta',
    );
    expect(meanAbs, lessThan(0.01));
    expect(maxAbs, lessThan(1.0));
    expect(occupancyDelta, lessThan(0.001));
  });

  testWidgets('INT8 encoder tradeoff vs POC FP16', (tester) async {
    final models = _findModels();
    final pocSceneCodes = _readNpy('${_findPocOut()}/scene_codes_fp16.npy');
    final input = await _loadCutoutChw();
    final watch = Stopwatch()..start();
    final int8Codes = await _runEncoder(
      '$models/triposr_encoder_int8.onnx',
      input,
    );
    watch.stop();
    expect(int8Codes.length, pocSceneCodes.data.length);
    var sqErr = 0.0;
    var refSq = 0.0;
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < int8Codes.length; i++) {
      final a = int8Codes[i];
      final b = pocSceneCodes.data[i];
      final diff = a - b;
      sqErr += diff * diff;
      refSq += b * b;
      dot += a * b;
      normA += a * a;
      normB += b * b;
    }
    final relRmsePct = math.sqrt(sqErr / refSq) * 100.0;
    final cosine = dot / (math.sqrt(normA) * math.sqrt(normB));
    // ignore: avoid_print
    print(
      'VERIFY int8 encoder: relRmse=${relRmsePct.toStringAsFixed(2)}% '
      'cosine=$cosine run=${watch.elapsedMilliseconds}ms',
    );
    expect(cosine, greaterThan(0.99));

    final progress = <double>[];
    final pipelineWatch = Stopwatch()..start();
    final result = await TripoSRPipeline(modelDirectory: models).generate(
      photoAsset: 'assets/images/dog_beach.jpg',
      maskAsset: 'assets/images/dog_mask.png',
      gridResolution: 128,
      precision: 'INT8',
      onProgress: (value) => progress.add(value.progress),
      save: false,
    );
    pipelineWatch.stop();
    expect(result.vertexCount, greaterThan(5000));
    expect(result.triangleCount, greaterThan(10000));
    final mesh = parseGlbMesh(result.glbBytes);
    expect(mesh.vertexCount, result.vertexCount);
    expect(progress.last, 1.0);
    // ignore: avoid_print
    print(
      'VERIFY int8 pipeline: vertices=${result.vertexCount} '
      'triangles=${result.triangleCount} glb=${result.glbBytes.length} '
      'elapsed=${pipelineWatch.elapsedMilliseconds}ms timings=${result.timings}',
    );
  });

  testWidgets('full TripoSR pipeline produces a valid GLB', (tester) async {
    final models = _findModels();
    final progress = <double>[];
    final result = await TripoSRPipeline(modelDirectory: models).generate(
      photoAsset: 'assets/images/dog_beach.jpg',
      maskAsset: 'assets/images/dog_mask.png',
      gridResolution: 128,
      precision: 'FP16',
      onProgress: (value) => progress.add(value.progress),
      save: false,
    );
    expect(result.vertexCount, greaterThan(5000));
    expect(result.triangleCount, greaterThan(10000));
    expect(result.modelPath, isNull);
    final mesh = parseGlbMesh(result.glbBytes);
    expect(mesh.vertexCount, result.vertexCount);
    expect(mesh.triangleCount, result.triangleCount);
    expect(progress.last, 1.0);
    var monotonic = true;
    for (var i = 1; i < progress.length; i++) {
      if (progress[i] < progress[i - 1]) monotonic = false;
    }
    expect(monotonic, isTrue);
    // ignore: avoid_print
    print(
      'VERIFY pipeline: vertices=${result.vertexCount} '
      'triangles=${result.triangleCount} glb=${result.glbBytes.length} '
      'elapsed=${result.elapsed.inMilliseconds}ms timings=${result.timings}',
    );
  });

  testWidgets('photo bytes segmentation feeds real TripoSR pipeline', (
    tester,
  ) async {
    final models = _findModels();
    final photoBytes = File('assets/images/dog_beach.jpg').readAsBytesSync();
    final segmentWatch = Stopwatch()..start();
    final mask = await ForegroundSegmenter(modelDirectory: models)
        .segment(photoBytes);
    segmentWatch.stop();
    expect(mask.width, 1171);
    expect(mask.height, 1357);
    expect(mask.foregroundFraction, greaterThan(0.02));
    expect(mask.maskPng.length, greaterThan(1000));
    expect(mask.overlayPng.length, greaterThan(1000));
    // ignore: avoid_print
    print(
      'VERIFY segmentation: ${mask.width}x${mask.height} '
      'fg=${(mask.foregroundFraction * 100).toStringAsFixed(2)}% '
      'elapsed=${segmentWatch.elapsedMilliseconds}ms '
      'maskPng=${mask.maskPng.length}',
    );

    final progress = <double>[];
    final result = await TripoSRPipeline(modelDirectory: models).generate(
      photoBytes: photoBytes,
      maskBytes: mask.maskPng,
      gridResolution: 128,
      precision: 'INT8',
      onProgress: (value) => progress.add(value.progress),
      save: false,
    );
    expect(result.vertexCount, greaterThan(5000));
    expect(result.triangleCount, greaterThan(10000));
    final mesh = parseGlbMesh(result.glbBytes);
    expect(mesh.vertexCount, result.vertexCount);
    expect(progress.last, 1.0);
    // ignore: avoid_print
    print(
      'VERIFY photo-bytes pipeline: vertices=${result.vertexCount} '
      'triangles=${result.triangleCount} glb=${result.glbBytes.length} '
      'elapsed=${result.elapsed.inMilliseconds}ms timings=${result.timings}',
    );
  });
}
