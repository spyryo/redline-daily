import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redline_daily/render3d/model_view.dart';
import 'package:redline_daily/render3d/obj_mesh.dart';

const cube = '''
# unit cube, quads, offset and scaled on purpose
v 0 0 0
v 4 0 0
v 4 4 0
v 0 4 0
v 0 0 4
v 4 0 4
v 4 4 4
v 0 4 4
f 1 4 3 2
f 5 6 7 8
f 1 2 6 5
f 2 3 7 6
f 3 4 8 7
f 4 1 5 8
''';

int edgeCount(Mesh m) =>
    m.edges.fold(0, (a, b) => a + (b & 1) + (b >> 1 & 1) + (b >> 2 & 1));

void main() {
  test('quads become triangles and the mesh is normalised', () {
    final m = Mesh.parse(cube);
    expect(m.triangleCount, 12);
    final xs = m.vertices.map((v) => v.x);
    expect(xs.reduce((a, b) => a < b ? a : b), closeTo(-0.5, 1e-9));
    expect(xs.reduce((a, b) => a > b ? a : b), closeTo(0.5, 1e-9));
  });

  test('a cube shows its 12 edges and no triangulation diagonals', () {
    expect(edgeCount(Mesh.parse(cube)), 12);
  });

  test('v/vt/vn faces and negative indices', () {
    final m = Mesh.parse(
      'v 0 0 0\nv 1 0 0\nv 0 1 0\nvt 0 0\nvn 0 0 1\nf -3/1/1 -2/1/1 -1/1/1\n',
    );
    expect(m.triangleCount, 1);
    expect(edgeCount(m), 3); // open edges are always drawn
    expect(() => Mesh.parse('# nothing'), throwsFormatException);
  });

  test('every shipped model parses within its triangle budget', () {
    const budgets = {
      'skull': 500,
      'rank_d': 120,
      'rank_c': 120,
      'rank_b': 160,
      'rank_a': 260,
      'rank_s': 400,
      'rank_sss': 580,
      'trophy': 300,
      'flame': 200,
      'hourglass': 180,
      'calendar_block': 160,
    };
    budgets.forEach((name, max) {
      final m = Mesh.parse(File('assets/models/$name.obj').readAsStringSync());
      expect(m.triangleCount, inInclusiveRange(1, max), reason: name);
      expect(edgeCount(m), greaterThan(0), reason: name);
    });
  });

  test('painter draws both modes without errors', () {
    final m = Mesh.parse(cube);
    for (final mode in RenderMode.values) {
      final rec = ui.PictureRecorder();
      MeshPainter(
        mesh: m,
        yaw: 0.5,
        pitch: 0.2,
        mode: mode,
        color: const Color(0xFFFF6A00),
        fill: const Color(0xFF000000),
      ).paint(Canvas(rec), const Size(100, 100));
      rec.endRecording();
    }
    // Projection keeps a unit model inside the box.
    final r = MeshPainter(
      mesh: m,
      yaw: 0.7,
      pitch: 0.3,
      mode: RenderMode.flat,
      color: const Color(0xFF000000),
      fill: const Color(0xFF000000),
    ).rotated();
    for (final p in MeshPainter.project(r, const Size(100, 100))) {
      expect(p.dx, inInclusiveRange(0, 100));
      expect(p.dy, inInclusiveRange(0, 100));
    }
  });
}
