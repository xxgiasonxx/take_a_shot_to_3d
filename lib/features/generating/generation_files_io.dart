import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<String?> findModelDirectory() async {
  final candidates = <String>[];
  final envDir = Platform.environment['TAKE_A_SHOT_MODELS_DIR'];
  if (envDir != null && envDir.trim().isNotEmpty) {
    candidates.add(envDir.trim());
  }
  try {
    final support = await getApplicationSupportDirectory();
    candidates.add('${support.path}/models');
  } catch (_) {}
  try {
    final documents = await getApplicationDocumentsDirectory();
    candidates.add('${documents.path}/models');
  } catch (_) {}
  if (Platform.isAndroid) {
    try {
      final external = await getExternalStorageDirectory();
      if (external != null) candidates.add('${external.path}/models');
    } catch (_) {}
  }
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    candidates.add('${dir.path}/poc/triposr_onnx/.cache/models');
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  for (final candidate in candidates) {
    if (_hasRequiredModels(candidate)) return candidate;
  }
  return null;
}

bool _hasRequiredModels(String directory) {
  if (!Directory(directory).existsSync()) return false;
  final decoder = File('$directory/triposr_decoder_single.onnx');
  if (!decoder.existsSync()) return false;
  return File('$directory/triposr_encoder_fp16_single.onnx').existsSync() ||
      File('$directory/triposr_encoder_int8_single.onnx').existsSync() ||
      File('$directory/triposr_encoder_int8.onnx').existsSync();
}

Future<bool> fileExists(String path) async => File(path).exists();

Future<String> saveGeneratedModel(
  Uint8List bytes, {
  String? directory,
}) async {
  final envDir = Platform.environment['TAKE_A_SHOT_OUTPUT_DIR'];
  final Directory base;
  if (directory != null && directory.trim().isNotEmpty) {
    base = Directory(directory.trim());
  } else if (envDir != null && envDir.trim().isNotEmpty) {
    base = Directory(envDir.trim());
  } else {
    final support = await getApplicationSupportDirectory();
    base = Directory('${support.path}/generated');
  }
  await base.create(recursive: true);
  final name = 'model_${DateTime.now().millisecondsSinceEpoch}.glb';
  final file = File('${base.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

int defaultIntraOpThreads() {
  return math.min(8, math.max(2, Platform.numberOfProcessors));
}
