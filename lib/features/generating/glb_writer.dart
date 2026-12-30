import 'dart:convert';
import 'dart:typed_data';

Uint8List writeGlb({
  required Float32List positions,
  required Float32List colors,
  required Uint32List indices,
}) {
  final vertexCount = positions.length ~/ 3;
  if (vertexCount == 0 || indices.isEmpty) {
    throw ArgumentError('Cannot write an empty GLB');
  }
  if (colors.length < vertexCount * 3) {
    throw ArgumentError('Color buffer is shorter than vertex buffer');
  }

  final gltfPositions = Float32List(vertexCount * 3);
  final gltfColors = Float32List(vertexCount * 4);
  var minX = double.infinity;
  var minY = double.infinity;
  var minZ = double.infinity;
  var maxX = -double.infinity;
  var maxY = -double.infinity;
  var maxZ = -double.infinity;

  for (var i = 0; i < vertexCount; i++) {
    final px = positions[i * 3];
    final py = positions[i * 3 + 1];
    final pz = positions[i * 3 + 2];
    final x = -py;
    final y = pz;
    final z = -px;
    gltfPositions[i * 3] = x;
    gltfPositions[i * 3 + 1] = y;
    gltfPositions[i * 3 + 2] = z;
    if (x < minX) minX = x;
    if (y < minY) minY = y;
    if (z < minZ) minZ = z;
    if (x > maxX) maxX = x;
    if (y > maxY) maxY = y;
    if (z > maxZ) maxZ = z;

    gltfColors[i * 4] = colors[i * 3];
    gltfColors[i * 4 + 1] = colors[i * 3 + 1];
    gltfColors[i * 4 + 2] = colors[i * 3 + 2];
    gltfColors[i * 4 + 3] = 1.0;
  }

  final useUint16 = vertexCount <= 65535;
  final indexBytes = useUint16
      ? Uint16List.fromList(indices).buffer.asUint8List()
      : Uint32List.fromList(indices).buffer.asUint8List();
  final positionBytes = gltfPositions.buffer.asUint8List();
  final colorBytes = gltfColors.buffer.asUint8List();

  final bin = BytesBuilder(copy: false);
  final positionOffset = bin.length;
  bin.add(positionBytes);
  final colorOffset = bin.length;
  bin.add(colorBytes);
  final indexOffset = bin.length;
  bin.add(indexBytes);
  while (bin.length % 4 != 0) {
    bin.addByte(0);
  }
  final binBytes = bin.toBytes();

  final json = <String, dynamic>{
    'asset': {'version': '2.0', 'generator': 'Take a Shot to 3D'},
    'scene': 0,
    'scenes': [
      {
        'nodes': [0],
      },
    ],
    'nodes': [
      {'mesh': 0},
    ],
    'materials': [
      {
        'pbrMetallicRoughness': {
          'baseColorFactor': [1.0, 1.0, 1.0, 1.0],
          'metallicFactor': 0.0,
          'roughnessFactor': 0.9,
        },
        'doubleSided': false,
      },
    ],
    'meshes': [
      {
        'primitives': [
          {
            'attributes': {'POSITION': 0, 'COLOR_0': 1},
            'indices': 2,
            'material': 0,
            'mode': 4,
          },
        ],
      },
    ],
    'accessors': [
      {
        'bufferView': 0,
        'componentType': 5126,
        'count': vertexCount,
        'type': 'VEC3',
        'min': [minX, minY, minZ],
        'max': [maxX, maxY, maxZ],
      },
      {
        'bufferView': 1,
        'componentType': 5126,
        'count': vertexCount,
        'type': 'VEC4',
      },
      {
        'bufferView': 2,
        'componentType': useUint16 ? 5123 : 5125,
        'count': indices.length,
        'type': 'SCALAR',
      },
    ],
    'bufferViews': [
      {
        'buffer': 0,
        'byteOffset': positionOffset,
        'byteLength': positionBytes.length,
        'target': 34962,
      },
      {
        'buffer': 0,
        'byteOffset': colorOffset,
        'byteLength': colorBytes.length,
        'target': 34962,
      },
      {
        'buffer': 0,
        'byteOffset': indexOffset,
        'byteLength': indexBytes.length,
        'target': 34963,
      },
    ],
    'buffers': [
      {'byteLength': binBytes.length},
    ],
  };

  final jsonBytes = utf8.encode(jsonEncode(json));
  final jsonPad = (4 - jsonBytes.length % 4) % 4;
  final jsonChunkLength = jsonBytes.length + jsonPad;

  final totalLength = 12 + 8 + jsonChunkLength + 8 + binBytes.length;
  final out = Uint8List(totalLength);
  final view = ByteData.sublistView(out);
  view.setUint32(0, 0x46546C67, Endian.little);
  view.setUint32(4, 2, Endian.little);
  view.setUint32(8, totalLength, Endian.little);

  var cursor = 12;
  view.setUint32(cursor, jsonChunkLength, Endian.little);
  view.setUint32(cursor + 4, 0x4E4F534A, Endian.little);
  out.setRange(cursor + 8, cursor + 8 + jsonBytes.length, jsonBytes);
  for (var i = 0; i < jsonPad; i++) {
    out[cursor + 8 + jsonBytes.length + i] = 0x20;
  }
  cursor += 8 + jsonChunkLength;

  view.setUint32(cursor, binBytes.length, Endian.little);
  view.setUint32(cursor + 4, 0x004E4942, Endian.little);
  out.setRange(cursor + 8, cursor + 8 + binBytes.length, binBytes);
  return out;
}
