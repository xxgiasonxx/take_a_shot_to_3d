import 'dart:typed_data';

class ExtractedMesh {
  const ExtractedMesh({required this.positions, required this.indices});

  final Float32List positions;
  final Uint32List indices;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;
}

class MarchingTetrahedraRequest {
  const MarchingTetrahedraRequest({
    required this.density,
    required this.grid,
    required this.radius,
    required this.threshold,
  });

  final Float32List density;
  final int grid;
  final double radius;
  final double threshold;
}

ExtractedMesh extractIsosurfaceTask(MarchingTetrahedraRequest request) {
  return extractIsosurface(request);
}

ExtractedMesh extractIsosurface(MarchingTetrahedraRequest request) {
  final density = request.density;
  final n = request.grid;
  final radius = request.radius;
  final threshold = request.threshold;
  if (n < 2 || density.length != n * n * n) {
    throw ArgumentError('Invalid density volume for grid $n');
  }
  final n2 = n * n;
  final n3 = n2 * n;
  final spacing = 2.0 * radius / (n - 1);

  const offX = [0, 1, 0, 1, 0, 1, 0, 1];
  const offY = [0, 0, 1, 1, 0, 0, 1, 1];
  const offZ = [0, 0, 0, 0, 1, 1, 1, 1];
  final offsets = [0, n2, n, n2 + n, 1, n2 + 1, n + 1, n2 + n + 1];

  const tetrahedra = [
    [0, 1, 3, 7],
    [0, 1, 5, 7],
    [0, 2, 3, 7],
    [0, 2, 6, 7],
    [0, 4, 5, 7],
    [0, 4, 6, 7],
  ];

  final values = Float32List(8);
  final vertexByEdge = <int, int>{};
  final vertices = <double>[];
  final triangles = <int>[];

  int edgeVertex(int ix, int iy, int iz, int base, int a, int b) {
    final ga = base + offsets[a];
    final gb = base + offsets[b];
    final lo = ga < gb ? ga : gb;
    final hi = ga < gb ? gb : ga;
    final key = lo * n3 + hi;
    final existing = vertexByEdge[key];
    if (existing != null) return existing;

    final va = values[a];
    final vb = values[b];
    var t = (threshold - va) / (vb - va);
    if (t < 0.0) {
      t = 0.0;
    } else if (t > 1.0) {
      t = 1.0;
    }
    final dx = offX[b] - offX[a];
    final dy = offY[b] - offY[a];
    final dz = offZ[b] - offZ[a];
    final gx = ix + offX[a] + t * dx;
    final gy = iy + offY[a] + t * dy;
    final gz = iz + offZ[a] + t * dz;
    final id = vertices.length ~/ 3;
    vertices
      ..add(gx * spacing - radius)
      ..add(gy * spacing - radius)
      ..add(gz * spacing - radius);
    vertexByEdge[key] = id;
    return id;
  }

  void addTriangle(int a, int b, int c) {
    if (a == b || b == c || a == c) return;
    triangles
      ..add(a)
      ..add(b)
      ..add(c);
  }

  void addQuad(int a, int b, int c, int d) {
    addTriangle(a, b, c);
    addTriangle(a, c, d);
  }

  for (var ix = 0; ix < n - 1; ix++) {
    final baseX = ix * n2;
    for (var iy = 0; iy < n - 1; iy++) {
      final baseXY = baseX + iy * n;
      for (var iz = 0; iz < n - 1; iz++) {
        final base = baseXY + iz;
        var inside = 0;
        for (var c = 0; c < 8; c++) {
          final v = density[base + offsets[c]];
          values[c] = v;
          if (v >= threshold) inside++;
        }
        if (inside == 0 || inside == 8) continue;

        for (final tet in tetrahedra) {
          final i0 = tet[0];
          final i1 = tet[1];
          final i2 = tet[2];
          final i3 = tet[3];
          final b0 = values[i0] >= threshold;
          final b1 = values[i1] >= threshold;
          final b2 = values[i2] >= threshold;
          final b3 = values[i3] >= threshold;
          final count = (b0 ? 1 : 0) + (b1 ? 1 : 0) + (b2 ? 1 : 0) + (b3 ? 1 : 0);
          if (count == 0 || count == 4) continue;

          if (count == 1) {
            if (b0) {
              addTriangle(
                edgeVertex(ix, iy, iz, base, i0, i1),
                edgeVertex(ix, iy, iz, base, i0, i2),
                edgeVertex(ix, iy, iz, base, i0, i3),
              );
            } else if (b1) {
              addTriangle(
                edgeVertex(ix, iy, iz, base, i1, i0),
                edgeVertex(ix, iy, iz, base, i1, i2),
                edgeVertex(ix, iy, iz, base, i1, i3),
              );
            } else if (b2) {
              addTriangle(
                edgeVertex(ix, iy, iz, base, i2, i0),
                edgeVertex(ix, iy, iz, base, i2, i1),
                edgeVertex(ix, iy, iz, base, i2, i3),
              );
            } else {
              addTriangle(
                edgeVertex(ix, iy, iz, base, i3, i0),
                edgeVertex(ix, iy, iz, base, i3, i1),
                edgeVertex(ix, iy, iz, base, i3, i2),
              );
            }
          } else if (count == 3) {
            if (!b0) {
              addTriangle(
                edgeVertex(ix, iy, iz, base, i0, i1),
                edgeVertex(ix, iy, iz, base, i0, i2),
                edgeVertex(ix, iy, iz, base, i0, i3),
              );
            } else if (!b1) {
              addTriangle(
                edgeVertex(ix, iy, iz, base, i1, i0),
                edgeVertex(ix, iy, iz, base, i1, i2),
                edgeVertex(ix, iy, iz, base, i1, i3),
              );
            } else if (!b2) {
              addTriangle(
                edgeVertex(ix, iy, iz, base, i2, i0),
                edgeVertex(ix, iy, iz, base, i2, i1),
                edgeVertex(ix, iy, iz, base, i2, i3),
              );
            } else {
              addTriangle(
                edgeVertex(ix, iy, iz, base, i3, i0),
                edgeVertex(ix, iy, iz, base, i3, i1),
                edgeVertex(ix, iy, iz, base, i3, i2),
              );
            }
          } else if (b0 && b1) {
            _addTwoTwo(
              addQuad,
              edgeVertex(ix, iy, iz, base, i0, i2),
              edgeVertex(ix, iy, iz, base, i0, i3),
              edgeVertex(ix, iy, iz, base, i1, i2),
              edgeVertex(ix, iy, iz, base, i1, i3),
            );
          } else if (b0 && b2) {
            _addTwoTwo(
              addQuad,
              edgeVertex(ix, iy, iz, base, i0, i1),
              edgeVertex(ix, iy, iz, base, i0, i3),
              edgeVertex(ix, iy, iz, base, i2, i1),
              edgeVertex(ix, iy, iz, base, i2, i3),
            );
          } else if (b0 && b3) {
            _addTwoTwo(
              addQuad,
              edgeVertex(ix, iy, iz, base, i0, i1),
              edgeVertex(ix, iy, iz, base, i0, i2),
              edgeVertex(ix, iy, iz, base, i3, i1),
              edgeVertex(ix, iy, iz, base, i3, i2),
            );
          } else if (b1 && b2) {
            _addTwoTwo(
              addQuad,
              edgeVertex(ix, iy, iz, base, i1, i0),
              edgeVertex(ix, iy, iz, base, i1, i3),
              edgeVertex(ix, iy, iz, base, i2, i0),
              edgeVertex(ix, iy, iz, base, i2, i3),
            );
          } else if (b1 && b3) {
            _addTwoTwo(
              addQuad,
              edgeVertex(ix, iy, iz, base, i1, i0),
              edgeVertex(ix, iy, iz, base, i1, i2),
              edgeVertex(ix, iy, iz, base, i3, i0),
              edgeVertex(ix, iy, iz, base, i3, i2),
            );
          } else {
            _addTwoTwo(
              addQuad,
              edgeVertex(ix, iy, iz, base, i2, i0),
              edgeVertex(ix, iy, iz, base, i2, i1),
              edgeVertex(ix, iy, iz, base, i3, i0),
              edgeVertex(ix, iy, iz, base, i3, i1),
            );
          }
        }
      }
    }
  }

  final positions = Float32List.fromList(vertices);
  final inds = Uint32List.fromList(triangles);

  for (var t = 0; t + 2 < inds.length; t += 3) {
    final ia = inds[t] * 3;
    final ib = inds[t + 1] * 3;
    final ic = inds[t + 2] * 3;
    final ax = positions[ia];
    final ay = positions[ia + 1];
    final az = positions[ia + 2];
    final bx = positions[ib];
    final by = positions[ib + 1];
    final bz = positions[ib + 2];
    final cx = positions[ic];
    final cy = positions[ic + 1];
    final cz = positions[ic + 2];
    final ux = bx - ax;
    final uy = by - ay;
    final uz = bz - az;
    final vx = cx - ax;
    final vy = cy - ay;
    final vz = cz - az;
    final nx = uy * vz - uz * vy;
    final ny = uz * vx - ux * vz;
    final nz = ux * vy - uy * vx;

    final gxF = ((ax + bx + cx) / 3.0 + radius) / spacing;
    final gyF = ((ay + by + cy) / 3.0 + radius) / spacing;
    final gzF = ((az + bz + cz) / 3.0 + radius) / spacing;
    final gx = gxF.round().clamp(0, n - 1);
    final gy = gyF.round().clamp(0, n - 1);
    final gz = gzF.round().clamp(0, n - 1);
    final xm = gx > 0 ? gx - 1 : gx;
    final xp = gx < n - 1 ? gx + 1 : gx;
    final ym = gy > 0 ? gy - 1 : gy;
    final yp = gy < n - 1 ? gy + 1 : gy;
    final zm = gz > 0 ? gz - 1 : gz;
    final zp = gz < n - 1 ? gz + 1 : gz;
    final gradX =
        density[(xp * n + gy) * n + gz] - density[(xm * n + gy) * n + gz];
    final gradY =
        density[(gx * n + yp) * n + gz] - density[(gx * n + ym) * n + gz];
    final gradZ =
        density[(gx * n + gy) * n + zp] - density[(gx * n + gy) * n + zm];
    final dot = nx * gradX + ny * gradY + nz * gradZ;
    if (dot > 0) {
      final tmp = inds[t + 1];
      inds[t + 1] = inds[t + 2];
      inds[t + 2] = tmp;
    }
  }

  return ExtractedMesh(positions: positions, indices: inds);
}

void _addTwoTwo(
  void Function(int, int, int, int) addQuad,
  int a,
  int b,
  int c,
  int d,
) {
  addQuad(a, b, d, c);
}
