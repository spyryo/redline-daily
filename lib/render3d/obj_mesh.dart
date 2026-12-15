import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

/// Minimal 3-vector maths (no extra package needed).
class V3 {
  const V3(this.x, this.y, this.z);
  final double x, y, z;
  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double s) => V3(x * s, y * s, z * s);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(x * x + y * y + z * z);
  V3 get unit {
    final l = length;
    return l == 0 ? this : this * (1 / l);
  }

  @override
  String toString() =>
      '(${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)}, ${z.toStringAsFixed(3)})';
}

/// A triangle mesh, normalised to fit a unit box centred on the origin,
/// with its feature edges precomputed for line-art rendering.
class Mesh {
  Mesh._(this.vertices, this.triangles, this.normals, this.edges);

  final List<V3> vertices;

  /// Vertex indices, three per triangle.
  final List<int> triangles;

  /// One unit normal per triangle (winding as given; the renderer is
  /// two-sided so inconsistent winding is harmless).
  final List<V3> normals;

  /// For each triangle, which of its edges (0: a-b, 1: b-c, 2: c-a) are
  /// feature edges, as a bit mask.
  final List<int> edges;

  int get triangleCount => triangles.length ~/ 3;

  /// Edges between faces that meet at more than this angle are drawn.
  static const featureAngleDegrees = 25.0;

  /// Parses `v` and `f` lines of a Wavefront OBJ. Polygons are fanned into
  /// triangles; `v/vt/vn` face syntax and negative indices are accepted.
  static Mesh parse(String src) {
    final raw = <V3>[];
    final tris = <int>[];
    for (final line in src.split('\n')) {
      final p = line.trim().split(RegExp(r'\s+'));
      if (p.isEmpty) continue;
      if (p[0] == 'v' && p.length >= 4) {
        raw.add(V3(double.parse(p[1]), double.parse(p[2]), double.parse(p[3])));
      } else if (p[0] == 'f' && p.length >= 4) {
        final idx = [
          for (final t in p.skip(1))
            () {
              final i = int.parse(t.split('/').first);
              return i < 0 ? raw.length + i : i - 1;
            }(),
        ];
        for (var k = 1; k + 1 < idx.length; k++) {
          tris
            ..add(idx[0])
            ..add(idx[k])
            ..add(idx[k + 1]);
        }
      }
    }
    if (raw.isEmpty) throw const FormatException('OBJ has no vertices');
    return _build(_normalise(raw), tris);
  }

  static List<V3> _normalise(List<V3> v) {
    var mn = v.first, mx = v.first;
    for (final p in v) {
      mn = V3(math.min(mn.x, p.x), math.min(mn.y, p.y), math.min(mn.z, p.z));
      mx = V3(math.max(mx.x, p.x), math.max(mx.y, p.y), math.max(mx.z, p.z));
    }
    final c = (mn + mx) * 0.5;
    final d = mx - mn;
    final s = math.max(d.x, math.max(d.y, d.z));
    return [for (final p in v) (p - c) * (s == 0 ? 1 : 1 / s)];
  }

  static Mesh _build(List<V3> v, List<int> t) {
    final n = t.length ~/ 3;
    final normals = <V3>[
      for (var i = 0; i < n; i++)
        (v[t[i * 3 + 1]] - v[t[i * 3]])
            .cross(v[t[i * 3 + 2]] - v[t[i * 3]])
            .unit,
    ];
    // Map each undirected edge to the faces using it.
    final faces = <int, List<int>>{};
    int key(int a, int b) => a < b ? a * 1000003 + b : b * 1000003 + a;
    for (var i = 0; i < n; i++) {
      for (var e = 0; e < 3; e++) {
        final a = t[i * 3 + e], b = t[i * 3 + (e + 1) % 3];
        (faces[key(a, b)] ??= []).add(i);
      }
    }
    final cosLimit = math.cos(featureAngleDegrees * math.pi / 180);
    final drawn = <int>{};
    final masks = List<int>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      for (var e = 0; e < 3; e++) {
        final a = t[i * 3 + e], b = t[i * 3 + (e + 1) % 3];
        final k = key(a, b);
        if (drawn.contains(k)) continue;
        final fs = faces[k]!;
        // |dot| makes the test independent of winding.
        final feature =
            fs.length != 2 ||
            normals[fs[0]].dot(normals[fs[1]]).abs() < cosLimit;
        if (feature) {
          masks[i] |= 1 << e;
          drawn.add(k);
        }
      }
    }
    return Mesh._(v, t, normals, masks);
  }

  static final _cache = <String, Future<Mesh>>{};
  static final _syncCache = <String, Mesh>{};

  /// Returns an already-loaded mesh synchronously so widgets avoid a blank
  /// first frame when revisiting a screen.
  static Mesh? cached(String name) => _syncCache[name];

  /// Loads and caches `assets/models/<name>.obj`.
  static Future<Mesh> asset(String name) => _cache.putIfAbsent(name, () async {
    final mesh = parse(await rootBundle.loadString('assets/models/$name.obj'));
    _syncCache[name] = mesh;
    return mesh;
  });
}
