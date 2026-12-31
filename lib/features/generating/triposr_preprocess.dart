import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

class TripoSRInput {
  const TripoSRInput({required this.tensor, required this.size});

  final Float32List tensor;
  final int size;
}

class _RgbaImage {
  const _RgbaImage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

Future<_RgbaImage> _loadRgbaBytes(Uint8List encoded, String label) async {
  final codec = await ui.instantiateImageCodec(encoded);
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) {
        throw StateError('無法讀取圖片像素：$label');
      }
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      return _RgbaImage(
        bytes: Uint8List.fromList(bytes),
        width: image.width,
        height: image.height,
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<_RgbaImage> _loadRgbaAsset(String assetPath) async {
  final data = await rootBundle.load(assetPath);
  final encoded = data.buffer.asUint8List(
    data.offsetInBytes,
    data.lengthInBytes,
  );
  return _loadRgbaBytes(encoded, assetPath);
}

Future<TripoSRInput> prepareTripoSRInputFromAssets({
  String photoAsset = 'assets/images/dog_beach.jpg',
  String maskAsset = 'assets/images/dog_mask.png',
  int size = 512,
  double fill = 0.85,
}) async {
  final photo = await _loadRgbaAsset(photoAsset);
  final mask = await _loadRgbaAsset(maskAsset);
  return _preprocessPair(photo, mask, size: size, fill: fill);
}

Future<TripoSRInput> prepareTripoSRInputFromBytes({
  required Uint8List photoBytes,
  required Uint8List maskBytes,
  int size = 512,
  double fill = 0.85,
}) async {
  final photo = await _loadRgbaBytes(photoBytes, 'selected photo');
  final mask = await _loadRgbaBytes(maskBytes, 'foreground mask');
  return _preprocessPair(photo, mask, size: size, fill: fill);
}

TripoSRInput _preprocessPair(
  _RgbaImage photo,
  _RgbaImage mask, {
  required int size,
  required double fill,
}) {
  if (photo.width != mask.width || photo.height != mask.height) {
    throw StateError(
      '照片與遮罩尺寸不一致：${photo.width}x${photo.height} vs '
      '${mask.width}x${mask.height}',
    );
  }
  return preprocessPhotoAndMask(
    photoRgba: photo.bytes,
    maskRgba: mask.bytes,
    width: photo.width,
    height: photo.height,
    size: size,
    fill: fill,
  );
}

TripoSRInput preprocessPhotoAndMask({
  required Uint8List photoRgba,
  required Uint8List maskRgba,
  required int width,
  required int height,
  int size = 512,
  double fill = 0.85,
}) {
  final pixels = width * height;
  if (photoRgba.length < pixels * 4 || maskRgba.length < pixels * 4) {
    throw ArgumentError('Unexpected RGBA buffer size');
  }

  var minX = width;
  var minY = height;
  var maxX = -1;
  var maxY = -1;
  for (var y = 0; y < height; y++) {
    final row = y * width;
    for (var x = 0; x < width; x++) {
      final alpha = maskRgba[(row + x) * 4];
      if (alpha == 0) continue;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
  if (maxX < minX || maxY < minY) {
    throw StateError('遮罩沒有選取到任何主體');
  }

  final fgWidth = maxX - minX + 1;
  final fgHeight = maxY - minY + 1;
  final side = fgWidth > fgHeight ? fgWidth : fgHeight;
  final ratio = fill > 0.94 ? 0.94 : fill;
  var newSide = (side / ratio).round();
  if (newSide < side + 2) newSide = side + 2;
  final scale = size / newSide;
  final centerX = (minX + maxX + 1) / 2.0;
  final centerY = (minY + maxY + 1) / 2.0;
  final half = size / 2.0;
  final plane = size * size;
  final tensor = Float32List(plane * 3);

  for (var oy = 0; oy < size; oy++) {
    final srcY = centerY + ((oy + 0.5) - half) / scale;
    final gy = srcY - 0.5;
    final y0 = gy.floor();
    final ty = gy - y0;
    final outRow = oy * size;
    for (var ox = 0; ox < size; ox++) {
      final srcX = centerX + ((ox + 0.5) - half) / scale;
      final gx = srcX - 0.5;
      final x0 = gx.floor();
      final tx = gx - x0;

      var r = 0.0;
      var g = 0.0;
      var b = 0.0;
      var alpha = 0.0;
      for (var dy = 0; dy <= 1; dy++) {
        final ny = y0 + dy;
        if (ny < 0 || ny >= height) continue;
        final wy = dy == 0 ? 1.0 - ty : ty;
        for (var dx = 0; dx <= 1; dx++) {
          final nx = x0 + dx;
          if (nx < 0 || nx >= width) continue;
          final wx = dx == 0 ? 1.0 - tx : tx;
          final w = wx * wy;
          if (w == 0) continue;
          final idx = (ny * width + nx) * 4;
          r += w * photoRgba[idx];
          g += w * photoRgba[idx + 1];
          b += w * photoRgba[idx + 2];
          alpha += w * maskRgba[idx];
        }
      }

      final a = (alpha / 255.0).clamp(0.0, 1.0).toDouble();
      final inv = 1.0 - a;
      final outIdx = outRow + ox;
      tensor[outIdx] = (r / 255.0) * a + 0.5 * inv;
      tensor[plane + outIdx] = (g / 255.0) * a + 0.5 * inv;
      tensor[plane * 2 + outIdx] = (b / 255.0) * a + 0.5 * inv;
    }
  }

  return TripoSRInput(tensor: tensor, size: size);
}
