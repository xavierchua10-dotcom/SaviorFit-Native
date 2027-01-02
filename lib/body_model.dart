import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// The 3D body from the web app (model.glb), converted once to a small binary:
/// vertices, normals, triangles and one part id per vertex. The parts follow the grooves between the muscles, with a thin
/// line between two of them. Parts 0..11 are [zoneNames], part 12 + i is the line between the two zones in [edges] i.
class BodyMesh {
  BodyMesh._(this.nV, this.nF, this.pos, this.nrm, this.faces, this.zone, this.tzone, this.edges, this.anchors);
  final int nV;
  final int nF;
  final Float32List pos; // x,y,z per vertex (model is 1 unit tall, feet at y=0)
  final Float32List nrm; // unit normals
  final Uint16List faces;
  final Uint8List zone; // part per vertex
  final Uint8List tzone; // muscle zone per triangle (a line counts as the muscle next to it)
  final List<(int, int)> edges; // the second one is 11 when the line sits next to a bare place, like the knee
  final Map<String, List<List<double>>> anchors; // key -> [x,y,z,nx,ny,nz]

  /// Zone ids 0..11 in the file.
  static const zoneNames = ['Chest', 'Shoulders', 'Back', 'Biceps', 'Triceps', 'Forearms', 'Core', 'Glutes', 'Quads', 'Hamstrings', 'Calves', 'none'];

  static BodyMesh? _cache;

  static Future<BodyMesh> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.load('assets/body.bin');
    final buf = Uint8List.fromList(raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes));
    final bd = ByteData.view(buf.buffer);
    final nV = bd.getUint32(0, Endian.little);
    final nF = bd.getUint32(4, Endian.little);
    int al(int v) => (v + 3) & ~3;
    final pos = Float32List.view(buf.buffer, 8, nV * 3);
    final nOff = 8 + nV * 12;
    final n8 = Int8List.view(buf.buffer, nOff, nV * 3);
    final nrm = Float32List(nV * 3);
    for (int i = 0; i < nV * 3; i++) {
      nrm[i] = n8[i] / 127.0;
    }
    final fOff = al(nOff + nV * 3);
    final faces = Uint16List.view(buf.buffer, fOff, nF * 3);
    final zOff = al(fOff + nF * 6);
    final zone = Uint8List.view(buf.buffer, zOff, nV);
    final eOff = zOff + nV;
    final edges = [for (int i = 0; i < buf[eOff]; i++) (buf[eOff + 1 + i * 2], buf[eOff + 2 + i * 2])];
    final tzone = Uint8List(nF);
    for (int t = 0; t < nF; t++) {
      final z = zone[faces[t * 3]];
      tzone[t] = z < 12 ? z : edges[z - 12].$1;
    }
    final aj = jsonDecode(await rootBundle.loadString('assets/body_anchors.json')) as Map<String, dynamic>;
    final anchors = <String, List<List<double>>>{
      for (final e in aj.entries) e.key: [for (final a in e.value as List) [for (final v in a as List) (v as num).toDouble()]],
    };
    return _cache = BodyMesh._(nV, nF, pos, nrm, faces, zone, tzone, edges, anchors);
  }

  /// Colours of the lines, after the 12 zone colours: dark round a muscle that is lit, soft between two that are not,
  /// and gone next to a bare place. [lit] is 0..1 per zone.
  List<List<double>> withLines(List<List<double>> zones, List<double> lit) => [
        ...zones,
        for (final (a, b) in edges)
          () {
            final k = lit[a] > lit[b] ? lit[a] : lit[b], base = zones[b == 11 ? 11 : a], f = b == 11 ? 1.0 : .62;
            return [for (int j = 0; j < 3; j++) base[j] * f + (_line[j] - base[j] * f) * k];
          }(),
      ];
  static const _line = [33.0, 36.0, 43.0];
}
