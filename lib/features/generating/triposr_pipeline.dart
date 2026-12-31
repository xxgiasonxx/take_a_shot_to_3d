import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'package:take_a_shot_to_3d/features/generating/generation_files.dart';
import 'package:take_a_shot_to_3d/features/generating/glb_writer.dart';
import 'package:take_a_shot_to_3d/features/generating/marching_tetrahedra.dart';
import 'package:take_a_shot_to_3d/features/generating/triposr_preprocess.dart';
import 'package:take_a_shot_to_3d/features/generating/triposr_sampler.dart';

enum TripoSRStage { preprocess, encode, decode, mesh, export }

class TripoSRProgress {
  const TripoSRProgress({
    required this.stage,
    required this.progress,
    required this.message,
  });

  final TripoSRStage stage;
  final double progress;
  final String message;
}

class TripoSRCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
  }
}

class TripoSRCancelledException implements Exception {
  const TripoSRCancelledException();

  @override
  String toString() => '已取消生成';
}

class TripoSRException implements Exception {
  const TripoSRException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TripoSRResult {
  const TripoSRResult({
    required this.glbBytes,
    required this.modelPath,
    required this.vertexCount,
    required this.triangleCount,
    required this.gridResolution,
    required this.precision,
    required this.elapsed,
    required this.timings,
  });

  final Uint8List glbBytes;
  final String? modelPath;
  final int vertexCount;
  final int triangleCount;
  final int gridResolution;
  final String precision;
  final Duration elapsed;
  final Map<String, double> timings;
}

class TripoSRPipeline {
  const TripoSRPipeline({
    this.modelDirectory,
    this.radius = 0.87,
    this.densityThreshold = 25.0,
    this.chunkSize = 65536,
  });

  final String? modelDirectory;
  final double radius;
  final double densityThreshold;
  final int chunkSize;

  Future<TripoSRResult> generate({
    String photoAsset = 'assets/images/dog_beach.jpg',
    String maskAsset = 'assets/images/dog_mask.png',
    Uint8List? photoBytes,
    Uint8List? maskBytes,
    required int gridResolution,
    required String precision,
    required void Function(TripoSRProgress) onProgress,
    TripoSRCancelToken? cancelToken,
    bool save = true,
    String? outputDirectory,
  }) async {
    if (kIsWeb) {
      throw const TripoSRException('Web 版尚未接上 3D 推論，請使用 Android 或 Linux 桌面版。');
    }
    final totalWatch = Stopwatch()..start();
    final timings = <String, double>{};
    final token = cancelToken ?? TripoSRCancelToken();

    void checkCancelled() {
      if (token.isCancelled) throw const TripoSRCancelledException();
    }

    void report(TripoSRStage stage, double progress, String message) {
      checkCancelled();
      onProgress(
        TripoSRProgress(
          stage: stage,
          progress: progress.clamp(0.0, 1.0).toDouble(),
          message: message,
        ),
      );
    }

    OrtSession? encoder;
    OrtSession? decoder;
    try {
      report(TripoSRStage.preprocess, 0.01, '讀取照片與遮罩');
      final modelDir = modelDirectory ?? await findModelDirectory();
      if (modelDir == null) {
        throw const TripoSRException(
          '找不到 TripoSR ONNX 模型。\n'
          '桌面：確認 poc/triposr_onnx/.cache/models 內有模型，'
          '或設定 TAKE_A_SHOT_MODELS_DIR。\n'
          'Android：將模型放到 App 檔案目錄的 models/（開發時可用 '
          'tool/push_android_models.sh 推到外部目錄；見 README）。',
        );
      }
      final normalizedPrecision = precision.toUpperCase();
      final String encoderPath;
      if (normalizedPrecision == 'INT8') {
        final singleInt8 = '$modelDir/triposr_encoder_int8_single.onnx';
        final externalInt8 = '$modelDir/triposr_encoder_int8.onnx';
        if (await fileExists(singleInt8)) {
          encoderPath = singleInt8;
        } else if (await fileExists(externalInt8)) {
          encoderPath = externalInt8;
        } else {
          throw TripoSRException('找不到 INT8 編碼器權重：$modelDir');
        }
      } else {
        encoderPath = '$modelDir/triposr_encoder_fp16_single.onnx';
        if (!await fileExists(encoderPath)) {
          throw TripoSRException('找不到 FP16 編碼器權重：$encoderPath');
        }
      }
      final decoderPath = '$modelDir/triposr_decoder_single.onnx';
      if (!await fileExists(decoderPath)) {
        throw TripoSRException('找不到解碼器權重：$decoderPath');
      }
      debugPrint(
        '[TripoSR] models: encoder=$encoderPath decoder=$decoderPath '
        'grid=$gridResolution precision=$normalizedPrecision',
      );

      final preprocessWatch = Stopwatch()..start();
      final input = (photoBytes != null && maskBytes != null)
          ? await prepareTripoSRInputFromBytes(
              photoBytes: photoBytes,
              maskBytes: maskBytes,
            )
          : await prepareTripoSRInputFromAssets(
              photoAsset: photoAsset,
              maskAsset: maskAsset,
            );
      preprocessWatch.stop();
      timings['preprocess'] = preprocessWatch.elapsedMicroseconds / 1e6;
      report(TripoSRStage.preprocess, 0.08, '前處理完成');
      checkCancelled();

      final ort = OnnxRuntime();
      final options = OrtSessionOptions(
        intraOpNumThreads: defaultIntraOpThreads(),
        interOpNumThreads: 1,
        providers: [OrtProvider.CPU],
      );

      report(TripoSRStage.encode, 0.1, '載入 TripoSR 編碼器');
      final loadEncoderWatch = Stopwatch()..start();
      encoder = await ort.createSession(encoderPath, options: options);
      loadEncoderWatch.stop();
      timings['load_encoder'] = loadEncoderWatch.elapsedMicroseconds / 1e6;
      debugPrint(
        '[TripoSR] encoder inputs=${encoder.inputNames} '
        'outputs=${encoder.outputNames} load=${timings['load_encoder']!.toStringAsFixed(2)}s',
      );

      report(TripoSRStage.encode, 0.12, 'TripoSR 編碼中');
      final encoderWatch = Stopwatch()..start();
      final inputTensor = await OrtValue.fromList(input.tensor, [
        1,
        3,
        input.size,
        input.size,
      ]);
      Map<String, OrtValue> encoderOutputs;
      try {
        encoderOutputs = await encoder.run({
          encoder.inputNames.first: inputTensor,
        });
      } finally {
        await inputTensor.dispose();
      }
      final encoderOutput = encoderOutputs.values.first;
      final List<dynamic> flatSceneCodes;
      try {
        flatSceneCodes = await encoderOutput.asFlattenedList();
      } finally {
        for (final value in encoderOutputs.values) {
          await value.dispose();
        }
      }
      final sceneCodes = _asFloat32List(flatSceneCodes);
      encoderWatch.stop();
      timings['run_encoder'] = encoderWatch.elapsedMicroseconds / 1e6;
      await encoder.close();
      encoder = null;

      const expectedSceneCodes = 3 * 40 * 64 * 64;
      if (sceneCodes.length != expectedSceneCodes) {
        throw TripoSRException(
          '編碼器輸出大小不符：${sceneCodes.length}（預期 $expectedSceneCodes）',
        );
      }
      var minCode = double.infinity;
      var maxCode = -double.infinity;
      var sumCode = 0.0;
      for (final value in sceneCodes) {
        if (value < minCode) minCode = value;
        if (value > maxCode) maxCode = value;
        sumCode += value;
      }
      debugPrint(
        '[TripoSR] scene codes min=${minCode.toStringAsFixed(4)} '
        'max=${maxCode.toStringAsFixed(4)} '
        'mean=${(sumCode / sceneCodes.length).toStringAsFixed(4)} '
        'run=${timings['run_encoder']!.toStringAsFixed(2)}s',
      );
      report(TripoSRStage.encode, 0.45, '編碼完成');
      checkCancelled();

      final sampler = TriplaneSampler.fromSceneCodes(sceneCodes);
      final planes = sampler.paddedPlanes;

      report(TripoSRStage.decode, 0.46, '載入解碼器');
      decoder = await ort.createSession(decoderPath, options: options);
      final decoderInputName = decoder.inputNames.first;
      final decoderOutputName = decoder.outputNames.first;

      final n = gridResolution;
      if (n < 16 || n > 192) {
        throw TripoSRException('不支援的網格解析度：$n');
      }
      final totalPoints = n * n * n;
      final volume = Float32List(totalPoints);
      final effectiveChunk = math.min(chunkSize, totalPoints);
      final densityWatch = Stopwatch()..start();
      var processed = 0;
      while (processed < totalPoints) {
        checkCancelled();
        final count = math.min(effectiveChunk, totalPoints - processed);
        final features = await compute(
          sampleGridChunkTask,
          GridSampleRequest(
            planes: planes,
            grid: n,
            start: processed,
            count: count,
          ),
          debugLabel: 'triposr-triplane',
        );
        final raw = await _runDecoderChunk(
          decoder: decoder,
          inputName: decoderInputName,
          outputName: decoderOutputName,
          features: features,
          count: count,
        );
        for (var i = 0; i < count; i++) {
          var logDensity = raw[i * 4] - 1.0;
          if (logDensity < -50.0) {
            logDensity = -50.0;
          } else if (logDensity > 50.0) {
            logDensity = 50.0;
          }
          volume[processed + i] = math.exp(logDensity);
        }
        processed += count;
        report(
          TripoSRStage.decode,
          0.46 + 0.32 * (processed / totalPoints),
          '解碼密度場',
        );
      }
      densityWatch.stop();
      timings['density_grid'] = densityWatch.elapsedMicroseconds / 1e6;

      var maxDensity = 0.0;
      var aboveThreshold = 0;
      for (final value in volume) {
        if (value > maxDensity) maxDensity = value;
        if (value > densityThreshold) aboveThreshold++;
      }
      debugPrint(
        '[TripoSR] density max=${maxDensity.toStringAsFixed(2)} '
        'occupied=${(aboveThreshold / totalPoints * 100).toStringAsFixed(3)}% '
        'time=${timings['density_grid']!.toStringAsFixed(2)}s',
      );
      if (maxDensity < densityThreshold) {
        throw TripoSRException(
          '模型沒有產生有效表面（density max ${maxDensity.toStringAsFixed(2)}）',
        );
      }
      report(TripoSRStage.mesh, 0.78, '建立網格中');
      checkCancelled();

      final meshWatch = Stopwatch()..start();
      final mesh = await compute(
        extractIsosurfaceTask,
        MarchingTetrahedraRequest(
          density: volume,
          grid: n,
          radius: radius,
          threshold: densityThreshold,
        ),
        debugLabel: 'triposr-mesh',
      );
      meshWatch.stop();
      timings['mesh'] = meshWatch.elapsedMicroseconds / 1e6;
      if (mesh.indices.isEmpty) {
        throw const TripoSRException('等值面沒有產生任何三角面');
      }
      debugPrint(
        '[TripoSR] mesh vertices=${mesh.vertexCount} '
        'triangles=${mesh.triangleCount} time=${timings['mesh']!.toStringAsFixed(2)}s',
      );
      report(TripoSRStage.mesh, 0.88, '網格頂點上色中');
      checkCancelled();

      final colorWatch = Stopwatch()..start();
      final normalized = Float32List(mesh.positions.length);
      for (var i = 0; i < mesh.positions.length; i++) {
        normalized[i] = mesh.positions[i] / radius;
      }
      final colors = Float32List(mesh.vertexCount * 3);
      const colorChunkSize = 16384;
      var colorProcessed = 0;
      while (colorProcessed < mesh.vertexCount) {
        checkCancelled();
        final count = math.min(
          colorChunkSize,
          mesh.vertexCount - colorProcessed,
        );
        final xyz = Float32List.sublistView(
          normalized,
          colorProcessed * 3,
          (colorProcessed + count) * 3,
        );
        final features = await compute(
          samplePointsTask,
          PointsSampleRequest(planes: planes, xyz: xyz),
          debugLabel: 'triposr-color',
        );
        final raw = await _runDecoderChunk(
          decoder: decoder,
          inputName: decoderInputName,
          outputName: decoderOutputName,
          features: features,
          count: count,
        );
        for (var i = 0; i < count; i++) {
          final outIndex = (colorProcessed + i) * 3;
          colors[outIndex] = _sigmoid(raw[i * 4 + 1]);
          colors[outIndex + 1] = _sigmoid(raw[i * 4 + 2]);
          colors[outIndex + 2] = _sigmoid(raw[i * 4 + 3]);
        }
        colorProcessed += count;
        report(
          TripoSRStage.mesh,
          0.88 + 0.06 * (colorProcessed / mesh.vertexCount),
          '頂點上色中',
        );
      }
      colorWatch.stop();
      timings['vertex_colors'] = colorWatch.elapsedMicroseconds / 1e6;
      await decoder.close();
      decoder = null;

      report(TripoSRStage.export, 0.94, '封裝 GLB 中');
      checkCancelled();
      final exportWatch = Stopwatch()..start();
      final glbBytes = writeGlb(
        positions: mesh.positions,
        colors: colors,
        indices: mesh.indices,
      );
      String? savedPath;
      if (save) {
        savedPath = await saveGeneratedModel(
          glbBytes,
          directory: outputDirectory,
        );
        debugPrint('[TripoSR] saved GLB: $savedPath');
      }
      exportWatch.stop();
      timings['export'] = exportWatch.elapsedMicroseconds / 1e6;
      totalWatch.stop();
      debugPrint(
        '[TripoSR] done in ${totalWatch.elapsedMilliseconds}ms '
        'glb=${glbBytes.length} bytes '
        'timings=${timings.map((key, value) => MapEntry(key, double.parse(value.toStringAsFixed(2))))}',
      );
      report(TripoSRStage.export, 1.0, '完成');

      return TripoSRResult(
        glbBytes: glbBytes,
        modelPath: savedPath,
        vertexCount: mesh.vertexCount,
        triangleCount: mesh.triangleCount,
        gridResolution: n,
        precision: normalizedPrecision,
        elapsed: totalWatch.elapsed,
        timings: timings,
      );
    } on TripoSRCancelledException {
      rethrow;
    } on TripoSRException {
      rethrow;
    } catch (error) {
      throw TripoSRException('生成失敗：$error');
    } finally {
      if (encoder != null) {
        try {
          await encoder.close();
        } catch (_) {}
      }
      if (decoder != null) {
        try {
          await decoder.close();
        } catch (_) {}
      }
    }
  }

  Future<Float32List> _runDecoderChunk({
    required OrtSession decoder,
    required String inputName,
    required String outputName,
    required Float32List features,
    required int count,
  }) async {
    final input = await OrtValue.fromList(features, [1, count, 120]);
    Map<String, OrtValue> outputs;
    try {
      outputs = await decoder.run({inputName: input});
    } finally {
      await input.dispose();
    }
    final output = outputs[outputName] ?? outputs.values.first;
    final List<dynamic> flat;
    try {
      flat = await output.asFlattenedList();
    } finally {
      for (final value in outputs.values) {
        await value.dispose();
      }
    }
    final raw = _asFloat32List(flat);
    if (raw.length < count * 4) {
      throw TripoSRException('解碼器輸出大小不符：${raw.length}（預期 ${count * 4}）');
    }
    return raw;
  }

  static Float32List _asFloat32List(List<dynamic> data) {
    if (data is Float32List) return data;
    final out = Float32List(data.length);
    for (var i = 0; i < data.length; i++) {
      out[i] = (data[i] as num).toDouble();
    }
    return out;
  }

  static double _sigmoid(double value) {
    var x = value;
    if (x < -50.0) {
      x = -50.0;
    } else if (x > 50.0) {
      x = 50.0;
    }
    return 1.0 / (1.0 + math.exp(-x));
  }
}
