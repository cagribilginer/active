// lib/features/ar_experience/data/services/ar_sphere_generator.dart
//
// Procedurally generates the Neon Beacon cylinder as a valid GLB 2.0 binary
// at runtime.  No external asset file required — the mesh is built in Dart
// and written to the platform app-folder so ar_flutter_plugin can load it
// with NodeType.fileSystemAppFolderGLTF2.
//
// GLB structure (little-endian):
//   Header 12 bytes │ JSON chunk (8 + N bytes) │ BIN chunk (8 + M bytes)

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';

// ── Public API ────────────────────────────────────────────────────────────────

/// Filename written by [ArBeaconGenerator]; passed directly to [ARNode.uri].
const String kBeaconGlbFilename = 'ar_neon_beacon.glb';

// ── Neon Beacon ───────────────────────────────────────────────────────────────
//
// Vertical open-barrel cylinder (no end-caps) acting as a 10 m landmark pillar.
//
// Model-space dimensions (scale 1.0 = real metres):
//   Radius     : 1.5 m
//   Half-height: 5.0 m  →  total height 10 m  (from −5 m to +5 m)
//
// The pillar is centred at the AR world Y = 0 (camera eye level).
// At ±5 m it spans ground level to well above a single-storey shop, making
// it unmissable at 5–30 m range regardless of altitude drift.
//
// Material: Electric Cyan, BLEND α = 0.85, doubleSided, max emissive.

/// Generates the vertical Neon Beacon GLB and writes it to disk.
///
/// Returns [kBeaconGlbFilename] — the relative URI passed to [ARNode.uri].
class ArBeaconGenerator {
  ArBeaconGenerator._();

  static const int    _segments = 32;   // facets around the circumference
  static const double _radius   = 1.5;  // metres
  static const double _halfH    = 10.0; // metres  (total height = 20 m; scale 5× = 100 m visual)

  // Electric Cyan — maximum contrast against urban grey / brown / blue sky
  static const List<double> _base     = [0.0, 0.95, 1.0, 0.85];
  static const List<double> _emissive = [0.0, 1.0,  1.0];
  static const double _metallic  = 0.0;
  static const double _roughness = 0.05;

  /// Writes the beacon GLB to the platform app-folder and returns the
  /// relative filename.  Subsequent calls within the same session reuse the
  /// cached file if it already exists on disk.
  static Future<String> generateAndSave() async {
    final bytes = _buildGlb();
    final dir   = await _appFolderDir();
    final file  = File('${dir.path}/$kBeaconGlbFilename');
    await file.writeAsBytes(bytes, flush: true);
    debugPrint('[ArBeaconGenerator] GLB written → ${file.path}  '
        '(${(bytes.length / 1024).toStringAsFixed(1)} KB)');
    return kBeaconGlbFilename;
  }

  // ── Platform directory ────────────────────────────────────────────────────

  static Future<Directory> _appFolderDir() async {
    if (Platform.isAndroid) {
      final dir = await getExternalStorageDirectory();
      if (dir != null) return dir;
    }
    return getApplicationDocumentsDirectory();
  }

  // ── GLB builder ───────────────────────────────────────────────────────────

  static Uint8List _buildGlb() {
    // ── 1. Barrel geometry ─────────────────────────────────────────────────
    //
    // Two rings (bottom y = −_halfH, top y = +_halfH), each with _segments+1
    // vertices so the UV seam closes cleanly.  Normals are radially outward.
    const int seg = _segments;
    final vertexCount = 2 * (seg + 1);

    final positions = Float32List(vertexCount * 3);
    final normals   = Float32List(vertexCount * 3);
    final uvCoords  = Float32List(vertexCount * 2);

    int vi = 0, ui = 0;
    for (int ring = 0; ring <= 1; ring++) {
      final y = ring == 0 ? -_halfH : _halfH;
      final v = ring.toDouble();
      for (int s = 0; s <= seg; s++) {
        final theta = 2.0 * math.pi * s / seg;
        final cosT  = math.cos(theta);
        final sinT  = math.sin(theta);

        positions[vi    ] = _radius * cosT;
        positions[vi + 1] = y;
        positions[vi + 2] = _radius * sinT;

        normals[vi    ] = cosT;
        normals[vi + 1] = 0.0;
        normals[vi + 2] = sinT;

        uvCoords[ui    ] = s / seg;
        uvCoords[ui + 1] = v;

        vi += 3;
        ui += 2;
      }
    }

    // ── 2. Triangle indices (CCW winding viewed from outside) ──────────────
    final indexCount = seg * 6;
    final indices    = Uint16List(indexCount);
    int ii = 0;
    for (int s = 0; s < seg; s++) {
      final b0 = s;
      final b1 = s + 1;
      final t0 = (seg + 1) + s;
      final t1 = (seg + 1) + s + 1;
      indices[ii++] = b0; indices[ii++] = t0; indices[ii++] = b1;
      indices[ii++] = b1; indices[ii++] = t0; indices[ii++] = t1;
    }

    // ── 3. Pack binary buffer ──────────────────────────────────────────────
    final posBytes  = _pad4(positions.buffer.asUint8List());
    final normBytes = _pad4(normals.buffer.asUint8List());
    final uvBytes   = _pad4(uvCoords.buffer.asUint8List());
    final idxBytes  = _pad4(indices.buffer.asUint8List());

    final binData = Uint8List(
        posBytes.length + normBytes.length + uvBytes.length + idxBytes.length);
    int off = 0;
    binData.setRange(off, off += posBytes.length,  posBytes);
    binData.setRange(off, off += normBytes.length, normBytes);
    binData.setRange(off, off += uvBytes.length,   uvBytes);
    binData.setRange(off, off += idxBytes.length,  idxBytes);

    // ── 4. glTF JSON descriptor ────────────────────────────────────────────
    final jsonMap = <String, dynamic>{
      'asset'  : {'version': '2.0', 'generator': 'ArBeaconGenerator'},
      'scene'  : 0,
      'scenes' : [{'nodes': [0]}],
      'nodes'  : [{'mesh': 0, 'name': 'NeonBeacon'}],
      'meshes' : [
        {
          'name': 'BeaconCylinder',
          'primitives': [
            {
              'attributes': {
                'POSITION'  : 0,
                'NORMAL'    : 1,
                'TEXCOORD_0': 2,
              },
              'indices' : 3,
              'material': 0,
              'mode'    : 4,
            }
          ],
        }
      ],
      'materials': [
        {
          'name': 'BeaconMaterial',
          'pbrMetallicRoughness': {
            'baseColorFactor': _base,
            'metallicFactor' : _metallic,
            'roughnessFactor': _roughness,
          },
          'alphaMode'    : 'BLEND',
          'emissiveFactor': _emissive,
          'doubleSided'  : true,
        }
      ],
      'accessors': [
        {
          'bufferView': 0, 'byteOffset': 0,
          'componentType': 5126, 'count': vertexCount, 'type': 'VEC3',
          'min': [-_radius, -_halfH, -_radius],
          'max': [ _radius,  _halfH,  _radius],
        },
        {
          'bufferView': 1, 'byteOffset': 0,
          'componentType': 5126, 'count': vertexCount, 'type': 'VEC3',
        },
        {
          'bufferView': 2, 'byteOffset': 0,
          'componentType': 5126, 'count': vertexCount, 'type': 'VEC2',
        },
        {
          'bufferView': 3, 'byteOffset': 0,
          'componentType': 5123, 'count': indexCount, 'type': 'SCALAR',
        },
      ],
      'bufferViews': [
        {'buffer': 0, 'byteOffset': 0,                                                   'byteLength': posBytes.length,  'target': 34962},
        {'buffer': 0, 'byteOffset': posBytes.length,                                     'byteLength': normBytes.length, 'target': 34962},
        {'buffer': 0, 'byteOffset': posBytes.length + normBytes.length,                  'byteLength': uvBytes.length,   'target': 34962},
        {'buffer': 0, 'byteOffset': posBytes.length + normBytes.length + uvBytes.length, 'byteLength': idxBytes.length,  'target': 34963},
      ],
      'buffers': [
        {'byteLength': binData.length},
      ],
    };

    final jsonBytes = utf8.encode(jsonEncode(jsonMap));
    final jsonChunk = _pad4(Uint8List.fromList(jsonBytes), padByte: 0x20);

    // ── 5. Assemble GLB binary ─────────────────────────────────────────────
    final totalLen = 12 + 8 + jsonChunk.length + 8 + binData.length;
    final glb = ByteData(totalLen);
    int p = 0;

    glb.setUint32(p, 0x46546C67, Endian.little); p += 4;
    glb.setUint32(p, 2,          Endian.little); p += 4;
    glb.setUint32(p, totalLen,   Endian.little); p += 4;

    glb.setUint32(p, jsonChunk.length, Endian.little); p += 4;
    glb.setUint32(p, 0x4E4F534A,       Endian.little); p += 4;
    for (final b in jsonChunk) { glb.setUint8(p++, b); }

    glb.setUint32(p, binData.length, Endian.little); p += 4;
    glb.setUint32(p, 0x004E4942,     Endian.little); p += 4;
    for (final b in binData) { glb.setUint8(p++, b); }

    return glb.buffer.asUint8List();
  }

  // ── Helper ────────────────────────────────────────────────────────────────

  static Uint8List _pad4(Uint8List bytes, {int padByte = 0x00}) {
    final rem = bytes.length % 4;
    if (rem == 0) return bytes;
    final padding = 4 - rem;
    final out = Uint8List(bytes.length + padding);
    out.setAll(0, bytes);
    if (padByte != 0) {
      for (int i = bytes.length; i < out.length; i++) out[i] = padByte;
    }
    return out;
  }
}
