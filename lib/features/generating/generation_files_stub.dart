import 'dart:typed_data';

Future<String?> findModelDirectory() async => null;

Future<bool> fileExists(String path) async => false;

Future<String> saveGeneratedModel(
  Uint8List bytes, {
  String? directory,
}) async {
  throw UnsupportedError('Generated model files are unavailable on this platform');
}

int defaultIntraOpThreads() => 4;
