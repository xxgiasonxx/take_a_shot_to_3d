import 'package:flutter/foundation.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;

import 'package:take_a_shot_to_3d/features/generating/generation_files.dart';
import 'package:take_a_shot_to_3d/features/generating/triposr_pipeline.dart';

class ForegroundMask {
  const ForegroundMask({
    required this.maskPng,
    required this.overlayPng,
    required this.width,
    required this.height,
    required this.foregroundFraction,
  });

  final Uint8List maskPng;
  final Uint8List overlayPng;
  final int width;
  final int height;
  final double foregroundFraction;
}

class ForegroundSegmenter {
  const ForegroundSegmenter({this.modelDirectory, this.inputSize = 320});

  final String? modelDirectory;
  final int inputSize;

  Future<ForegroundMask> segment(Uint8List encodedImage) async {
    if (kIsWeb) {
      throw const TripoSRException('Web 版尚未接上 3D 推論，請使用 Android 或 Linux 桌面版。');
    }
    final decoded = img.decodeImage(encodedImage);
    if (decoded == null) {
      throw const TripoSRException('無法讀取這張照片，請換一張再試。');
    }
    final oriented = img.bakeOrientation(decoded);
    final width = oriented.width;
    final height = oriented.height;

    final modelPath = await _resolveModelPath();
    final resized = img.copyResize(
      oriented,
      width: inputSize,
      height: inputSize,
      interpolation: img.Interpolation.linear,
    );
    final plane = inputSize * inputSize;
    final tensor = Float32List(plane * 3);
    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final pixel = resized.getPixel(x, y);
        final offset = y * inputSize + x;
        tensor[offset] = (pixel.r / 255.0 - 0.485) / 0.229;
        tensor[plane + offset] = (pixel.g / 255.0 - 0.456) / 0.224;
        tensor[plane * 2 + offset] = (pixel.b / 255.0 - 0.406) / 0.225;
      }
    }

    final ort = OnnxRuntime();
    final session = await ort.createSession(
      modelPath,
      options: OrtSessionOptions(
        intraOpNumThreads: defaultIntraOpThreads(),
        interOpNumThreads: 1,
        providers: [OrtProvider.CPU],
      ),
    );
    Float32List logits;
    try {
      final inputValue = await OrtValue.fromList(tensor, [
        1,
        3,
        inputSize,
        inputSize,
      ]);
      Map<String, OrtValue> outputs;
      try {
        outputs = await session.run({session.inputNames.first: inputValue});
      } finally {
        await inputValue.dispose();
      }
      try {
        final flat = await outputs.values.first.asFlattenedList();
        if (flat is Float32List) {
          logits = flat;
        } else {
          logits = Float32List(flat.length);
          for (var i = 0; i < flat.length; i++) {
            logits[i] = (flat[i] as num).toDouble();
          }
        }
      } finally {
        for (final output in outputs.values) {
          await output.dispose();
        }
      }
    } finally {
      await session.close();
    }
    if (logits.length < plane) {
      throw const TripoSRException('前景分割模型輸出格式不符。');
    }

    var minValue = double.infinity;
    var maxValue = double.negativeInfinity;
    for (var i = 0; i < plane; i++) {
      final value = logits[i];
      if (value < minValue) minValue = value;
      if (value > maxValue) maxValue = value;
    }
    final range = maxValue - minValue;
    if (range <= 1e-8) {
      throw const TripoSRException('找不到明顯主體，請換一張背景較單純的照片。');
    }

    final smallMask = img.Image(width: inputSize, height: inputSize);
    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final normalized = ((logits[y * inputSize + x] - minValue) / range)
            .clamp(0.0, 1.0)
            .toDouble();
        final value = (normalized * 255).round();
        smallMask.setPixelRgb(x, y, value, value, value);
      }
    }
    final fullMask = img.copyResize(
      smallMask,
      width: width,
      height: height,
      interpolation: img.Interpolation.linear,
    );

    final maskImage = img.Image(width: width, height: height);
    final overlayImage = img.Image(
      width: width,
      height: height,
      numChannels: 4,
    );
    final rawMask = Uint8List(width * height);
    var foregroundPixels = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final gray = fullMask.getPixel(x, y).r / 255.0;
        final alpha = ((gray - 0.35) / 0.30).clamp(0.0, 1.0).toDouble();
        rawMask[y * width + x] = (alpha * 255).round();
        if (alpha > 0.5) foregroundPixels++;
        final maskValue = (alpha * 255).round();
        maskImage.setPixelRgb(x, y, maskValue, maskValue, maskValue);
      }
    }

    final fraction = foregroundPixels / (width * height);
    if (fraction < 0.002) {
      throw const TripoSRException('找不到明顯主體，請換一張背景較單純的照片。');
    }

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final index = y * width + x;
        final value = rawMask[index];
        var edge = false;
        if (value > 127) {
          final left = x > 0 ? rawMask[index - 1] : 0;
          final right = x + 1 < width ? rawMask[index + 1] : 0;
          final up = y > 0 ? rawMask[index - width] : 0;
          final down = y + 1 < height ? rawMask[index + width] : 0;
          edge = left < 128 || right < 128 || up < 128 || down < 128;
        }
        final overlayAlpha = edge
            ? 0.88
            : (value / 255.0 * 0.34).clamp(0.0, 1.0).toDouble();
        overlayImage.setPixelRgba(
          x,
          y,
          216,
          242,
          95,
          (overlayAlpha * 255).round(),
        );
      }
    }

    return ForegroundMask(
      maskPng: Uint8List.fromList(img.encodePng(maskImage)),
      overlayPng: Uint8List.fromList(img.encodePng(overlayImage)),
      width: width,
      height: height,
      foregroundFraction: fraction,
    );
  }

  Future<String> _resolveModelPath() async {
    final dir = modelDirectory ?? await findModelDirectory();
    if (dir == null) {
      throw const TripoSRException('找不到模型資料夾，請先放入 TripoSR 與分割模型。');
    }
    final path = '$dir/u2netp.onnx';
    if (!await fileExists(path)) {
      throw const TripoSRException(
        '找不到前景分割模型 u2netp.onnx，請執行 tool/push_android_models.sh 或放入模型資料夾。',
      );
    }
    return path;
  }
}
