import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'package:take_a_shot_to_3d/features/viewer/glb_file_loader.dart';

/// 直接解析 POC 輸出的 GLB（POSITION + COLOR_0 + indices），
/// 正規化到原點、最大邊長 = 1，並計算平滑頂點法線。
class GlbMesh {
  GlbMesh({
    required this.positions,
    required this.baseR,
    required this.baseG,
    required this.baseB,
    required this.normals,
    required this.indices,
    required this.xExtent,
    required this.yExtent,
    required this.zExtent,
  });

  /// 正規化後、置中的頂點座標 [x0,y0,z0, ...]。
  final Float32List positions;

  /// 預先做 gamma 調整的頂點基礎色（0..1）。
  final Float32List baseR;
  final Float32List baseG;
  final Float32List baseB;

  /// 單位頂點法線。
  final Float32List normals;

  /// 三角面索引。
  final Uint32List indices;

  final double xExtent;
  final double yExtent;
  final double zExtent;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;
}

Future<GlbMesh> loadGlbMesh(String assetPath) async {
  final data = await rootBundle.load(assetPath);
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return parseGlbMesh(bytes);
}

Future<GlbMesh> loadGlbMeshFile(String filePath) async {
  final bytes = await readGlbFileBytes(filePath);
  return parseGlbMesh(bytes);
}

GlbMesh parseGlbMesh(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);

  if (bytes.lengthInBytes < 20 ||
      view.getUint32(0, Endian.little) != 0x46546C67) {
    throw const FormatException('不是有效的 GLB 檔');
  }

  Map<String, dynamic>? json;
  Uint8List? binary;
  var offset = 12;
  while (offset + 8 <= bytes.lengthInBytes) {
    final chunkLength = view.getUint32(offset, Endian.little);
    final chunkType = view.getUint32(offset + 4, Endian.little);
    final start = offset + 8;
    final end = start + chunkLength;
    if (end > bytes.lengthInBytes) break;
    if (chunkType == 0x4E4F534A) {
      json = jsonDecode(
        utf8.decode(bytes.sublist(start, end)),
      ) as Map<String, dynamic>;
    } else if (chunkType == 0x004E4942) {
      binary = bytes.sublist(start, end);
    }
    offset = end;
  }

  if (json == null || binary == null) {
    throw const FormatException('GLB 缺少 JSON 或 BIN chunk');
  }

  final meshes = (json['meshes'] as List<dynamic>? ?? const []);
  if (meshes.isEmpty) throw const FormatException('GLB 沒有 mesh');
  final mesh = meshes.first as Map<String, dynamic>;
  final primitives = (mesh['primitives'] as List<dynamic>? ?? const []);
  if (primitives.isEmpty) throw const FormatException('GLB mesh 沒有 primitive');
  final primitive = primitives.first as Map<String, dynamic>;
  final attributes =
      primitive['attributes'] as Map<String, dynamic>? ?? const {};
  if (!attributes.containsKey('POSITION')) {
    throw const FormatException('GLB 缺少 POSITION');
  }

  final accessors = (json['accessors'] as List<dynamic>? ?? const []);
  final bufferViews = (json['bufferViews'] as List<dynamic>? ?? const []);
  final binView = ByteData.sublistView(binary);

  Map<String, dynamic> accessorAt(Object? index) {
    final i = (index as num).toInt();
    return accessors[i] as Map<String, dynamic>;
  }

  Map<String, dynamic> bufferViewAt(Object? index) {
    final i = (index as num).toInt();
    return bufferViews[i] as Map<String, dynamic>;
  }

  int accessorOffset(Map<String, dynamic> accessor) {
    final bv = bufferViewAt(accessor['bufferView']);
    final viewOffset = (bv['byteOffset'] as num?)?.toInt() ?? 0;
    final accOffset = (accessor['byteOffset'] as num?)?.toInt() ?? 0;
    return viewOffset + accOffset;
  }

  int accessorStride(
    Map<String, dynamic> accessor,
    int componentSize,
    int arity,
  ) {
    final bv = bufferViewAt(accessor['bufferView']);
    final stride = (bv['byteStride'] as num?)?.toInt() ?? 0;
    return stride > 0 ? stride : componentSize * arity;
  }

  final positionAccessor = accessorAt(attributes['POSITION']);
  final positionCount = (positionAccessor['count'] as num).toInt();
  final positionOffset = accessorOffset(positionAccessor);
  final positionStride = accessorStride(positionAccessor, 4, 3);

  final raw = Float32List(positionCount * 3);
  var minX = double.infinity, minY = double.infinity, minZ = double.infinity;
  var maxX = -double.infinity, maxY = -double.infinity, maxZ = -double.infinity;
  for (var i = 0; i < positionCount; i++) {
    final base = positionOffset + i * positionStride;
    final x = binView.getFloat32(base, Endian.little);
    final y = binView.getFloat32(base + 4, Endian.little);
    final z = binView.getFloat32(base + 8, Endian.little);
    raw[i * 3] = x;
    raw[i * 3 + 1] = y;
    raw[i * 3 + 2] = z;
    minX = math.min(minX, x);
    minY = math.min(minY, y);
    minZ = math.min(minZ, z);
    maxX = math.max(maxX, x);
    maxY = math.max(maxY, y);
    maxZ = math.max(maxZ, z);
  }

  final cx = (minX + maxX) / 2;
  final cy = (minY + maxY) / 2;
  final cz = (minZ + maxZ) / 2;
  final maxExtent = math.max(math.max(maxX - minX, maxY - minY), maxZ - minZ);
  final scale = maxExtent > 0 ? 1.0 / maxExtent : 1.0;

  final positions = Float32List(positionCount * 3);
  for (var i = 0; i < positionCount; i++) {
    positions[i * 3] = (raw[i * 3] - cx) * scale;
    positions[i * 3 + 1] = (raw[i * 3 + 1] - cy) * scale;
    positions[i * 3 + 2] = (raw[i * 3 + 2] - cz) * scale;
  }

  final baseR = Float32List(positionCount);
  final baseG = Float32List(positionCount);
  final baseB = Float32List(positionCount);
  for (var i = 0; i < positionCount; i++) {
    baseR[i] = 0.82;
    baseG[i] = 0.82;
    baseB[i] = 0.82;
  }

  if (attributes.containsKey('COLOR_0')) {
    final colorAccessor = accessorAt(attributes['COLOR_0']);
    final colorCount = (colorAccessor['count'] as num).toInt();
    final componentType = (colorAccessor['componentType'] as num).toInt();
    final normalized = colorAccessor['normalized'] == true;
    final type = colorAccessor['type'] as String? ?? 'VEC4';
    final arity = type == 'VEC3' ? 3 : 4;
    final componentSize = componentType == 5126 ? 4 : 1;
    final colorOffset = accessorOffset(colorAccessor);
    final colorStride = accessorStride(colorAccessor, componentSize, arity);
    final count = math.min(colorCount, positionCount);

    double readComponent(ByteData data, int offset) {
      switch (componentType) {
        case 5126:
          return data.getFloat32(offset, Endian.little);
        case 5121:
          final v = data.getUint8(offset) / 255.0;
          return normalized ? v : data.getUint8(offset).toDouble();
        case 5123:
          final v = data.getUint16(offset, Endian.little) / 65535.0;
          return normalized
              ? v
              : data.getUint16(offset, Endian.little).toDouble();
        default:
          return 1.0;
      }
    }

    for (var i = 0; i < count; i++) {
      final base = colorOffset + i * colorStride;
      final r = readComponent(binView, base);
      final g = readComponent(binView, base + componentSize);
      final b = readComponent(binView, base + componentSize * 2);
      final lr = math.pow(r.clamp(0.0, 1.0), 0.9).toDouble();
      final lg = math.pow(g.clamp(0.0, 1.0), 0.9).toDouble();
      final lb = math.pow(b.clamp(0.0, 1.0), 0.9).toDouble();
      baseR[i] = lr;
      baseG[i] = lg;
      baseB[i] = lb;
    }
  }

  final Uint32List indices;
  if (primitive['indices'] != null) {
    final indexAccessor = accessorAt(primitive['indices']);
    final indexCount = (indexAccessor['count'] as num).toInt();
    final componentType = (indexAccessor['componentType'] as num).toInt();
    final indexOffset = accessorOffset(indexAccessor);
    final componentSize = componentType == 5125
        ? 4
        : componentType == 5123
        ? 2
        : 1;
    final indexStride = accessorStride(indexAccessor, componentSize, 1);
    indices = Uint32List(indexCount);
    for (var i = 0; i < indexCount; i++) {
      final base = indexOffset + i * indexStride;
      indices[i] = switch (componentType) {
        5125 => binView.getUint32(base, Endian.little),
        5123 => binView.getUint16(base, Endian.little),
        5121 => binView.getUint8(base),
        _ => 0,
      };
    }
  } else {
    indices = Uint32List(positionCount);
    for (var i = 0; i < positionCount; i++) {
      indices[i] = i;
    }
  }

  final normals = Float32List(positionCount * 3);
  for (var t = 0; t + 2 < indices.length; t += 3) {
    final i0 = indices[t] * 3;
    final i1 = indices[t + 1] * 3;
    final i2 = indices[t + 2] * 3;
    final ax = positions[i1] - positions[i0];
    final ay = positions[i1 + 1] - positions[i0 + 1];
    final az = positions[i1 + 2] - positions[i0 + 2];
    final bx = positions[i2] - positions[i0];
    final by = positions[i2 + 1] - positions[i0 + 1];
    final bz = positions[i2 + 2] - positions[i0 + 2];
    final nx = ay * bz - az * by;
    final ny = az * bx - ax * bz;
    final nz = ax * by - ay * bx;
    normals[i0] += nx;
    normals[i0 + 1] += ny;
    normals[i0 + 2] += nz;
    normals[i1] += nx;
    normals[i1 + 1] += ny;
    normals[i1 + 2] += nz;
    normals[i2] += nx;
    normals[i2 + 1] += ny;
    normals[i2 + 2] += nz;
  }
  for (var i = 0; i < positionCount; i++) {
    final base = i * 3;
    final len = math.sqrt(
      normals[base] * normals[base] +
          normals[base + 1] * normals[base + 1] +
          normals[base + 2] * normals[base + 2],
    );
    if (len > 1e-9) {
      normals[base] /= len;
      normals[base + 1] /= len;
      normals[base + 2] /= len;
    } else {
      normals[base] = 0;
      normals[base + 1] = 1;
      normals[base + 2] = 0;
    }
  }

  return GlbMesh(
    positions: positions,
    baseR: baseR,
    baseG: baseG,
    baseB: baseB,
    normals: normals,
    indices: indices,
    xExtent: (maxX - minX) * scale,
    yExtent: (maxY - minY) * scale,
    zExtent: (maxZ - minZ) * scale,
  );
}
