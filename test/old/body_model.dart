import 'dart:convert';
import 'dart:typed_data';

import 'dart:io';
import 'package:flutter/services.dart';

/// The 3D body from the web app (model.glb), converted once to a small binary:
/// vertices, normals, triangles and one muscle-zone id per vertex.
class BodyMesh {
  BodyMesh._(this.nV, this.nF, this.pos, this.nrm, this.faces, this.zone, this.tzone, this.tmix, this.anchors);
  final int nV;
  final int nF;
  final Float32List pos; // x,y,z per vertex (model is 1 unit tall, feet at y=0)
  final Float32List nrm; // unit normals
  final Uint16List faces;
  final Uint8List zone; // per vertex
  final Uint8List tzone; // per triangle: zone with most corners
  final Uint8List tmix; // 1 = corners belong to different zones (zone border)
  final Map<String, List<List<double>>> anchors; // key -> [x,y,z,nx,ny,nz]

  /// Zone ids 0..11 in the file.
  static const zoneNames = ['Chest', 'Shoulders', 'Back', 'Biceps', 'Triceps', 'Forearms', 'Core', 'Glutes', 'Quads', 'Hamstrings', 'Calves', 'none'];

  static BodyMesh? _cache;

  static Future<BodyMesh> load() async {
    if (_cache != null) return _cache!;
    final raw = ByteData.sublistView(File('test/old/body.bin').readAsBytesSync());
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
    // the file marks a patch on the inside of one foot as hamstring; that is not a muscle
    for (int i = 0; i < nV; i++) {
      if (zone[i] == 9 && pos[i * 3 + 1] < .1) zone[i] = 11;
    }
    final tzone = Uint8List(nF);
    final tmix = Uint8List(nF);
    for (int t = 0; t < nF; t++) {
      final z0 = zone[faces[t * 3]], z1 = zone[faces[t * 3 + 1]], z2 = zone[faces[t * 3 + 2]];
      tzone[t] = (z0 == z1 || z0 == z2) ? z0 : (z1 == z2 ? z1 : z0);
      tmix[t] = (z0 == z1 && z1 == z2) ? 0 : 1;
    }
    final aj = jsonDecode(await rootBundle.loadString('assets/body_anchors.json')) as Map<String, dynamic>;
    final anchors = <String, List<List<double>>>{
      for (final e in aj.entries) e.key: [for (final a in e.value as List) [for (final v in a as List) (v as num).toDouble()]],
    };
    return _cache = BodyMesh._(nV, nF, pos, nrm, faces, zone, tzone, tmix, anchors);
  }
}
