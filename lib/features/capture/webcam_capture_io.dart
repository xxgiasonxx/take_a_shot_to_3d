import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

bool get webcamSupported {
  if (!Platform.isLinux) return false;
  if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
  return File('/dev/video0').existsSync();
}

Future<Uint8List?>? _activeCapture;

Future<Uint8List?> captureWebcamFrame() {
  final active = _activeCapture;
  if (active != null) return active;
  late final Future<Uint8List?> future;
  future = _captureOnce().whenComplete(() {
    if (identical(_activeCapture, future)) _activeCapture = null;
  });
  _activeCapture = future;
  return future;
}

Future<Uint8List?> _captureOnce() async {
  if (!webcamSupported) return null;
  final process = await Process.start('ffmpeg', [
    '-hide_banner',
    '-loglevel',
    'error',
    '-f',
    'v4l2',
    '-input_format',
    'mjpeg',
    '-video_size',
    '640x480',
    '-i',
    '/dev/video0',
    '-frames:v',
    '1',
    '-f',
    'image2pipe',
    '-vcodec',
    'mjpeg',
    '-',
  ]);
  final stdoutFuture = process.stdout.fold<BytesBuilder>(
    BytesBuilder(copy: false),
    (builder, chunk) => builder..add(chunk),
  );
  final stderrFuture = process.stderr.drain<void>();
  int code;
  try {
    code = await process.exitCode.timeout(const Duration(seconds: 8));
  } on TimeoutException {
    process.kill(ProcessSignal.sigkill);
    await stderrFuture.catchError((_) {});
    await stdoutFuture.catchError((_) => BytesBuilder());
    return null;
  }
  await stderrFuture.catchError((_) {});
  final builder = await stdoutFuture;
  if (code != 0) return null;
  final bytes = builder.takeBytes();
  if (bytes.isEmpty) return null;
  return bytes;
}
