// lib/features/ar_experience/data/services/ar_sphere_generator.dart
//
// Procedurally generates a blue UV-sphere as a valid GLB 2.0 binary at runtime.
// No external asset file required — the mesh is built entirely in Dart and
// written to the platform's app-folder directory so ar_flutter_plugin can
// load it with NodeType.fileSystemAppFolderGLTF2.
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

/// The filename used by [ArSphereGenerator]; also the relative URI passed to
/// ARNode so ar_flutter_plugin can locate the file.
const String kSphereGlbFilename = 'ar_blue_sphere.glb';

/// Generates a procedural blue sphere GLB and exposes helpers for
/// ar_flutter_plugin integration.
class ArSphereGenerator {
  ArSphereGenerator._();

  // ── Sphere geometry parameters ─────────────────────────────────────────────
  static const int    _rings    = 12;    // latitude  divisions (higher = smoother)
  static const int    _segments = 24;    // longitude divisions
  static const double _defaultRadius = 0.10; // metres

  // ── Blue PBR material colour ───────────────────────────────────────────────
  // Maximum-emissive white-blue: cuts through bright daylight and rain.
  // baseColor is near-white so PBR shading adds a blue tint.
  // emissiveFactor drives the HDR glow — values > 1 are legal in glTF 2.0
  // when the KHR_materials_emissive_strength extension is used, but the
  // 0-1 clamped [0.8, 0.9, 1.0] already saturates most mobile renderers.
  static const List<double> _baseColor     = [0.20, 0.50, 1.00, 1.0];
  static const List<double> _emissiveColor = [0.80, 0.90, 1.00]; // near-white blue
  static const double _metallic  = 0.0;   // remove metallic so emission dominates
  static const double _roughness = 0.0;   // mirror-smooth = max specular highlight

  // ── Entry point ────────────────────────────────────────────────────────────

  /// Writes a blue sphere GLB to the platform app-folder used by
  /// ar_flutter_plugin's [NodeType.fileSystemAppFolderGLTF2] loader.
  ///
  /// Returns the **relative filename** (`ar_blue_sphere.glb`) which is what
  /// you pass to [ARNode.uri].  The absolute path is also available via
  /// [getAbsolutePath] if needed.
  ///
  /// [radius] is in metres (default 0.10 m = 10 cm).
  static Future<String> generateAndSave({double radius = _defaultRadius}) async {
    final bytes = _buildGlb(radius: radius);
    final dir   = await _appFolderDir();
    final file  = File('${dir.path}/$kSphereGlbFilename');
    await file.writeAsBytes(bytes, flush: true);
    debugPrint('[AR] Sphere GLB: alphaMode=OPAQUE emissive=[0.80,0.90,1.00] roughness=0.0 (MAX GLOW)');
    debugPrint('[ArSphereGenerator] Sphere GLB written → ${file.path}');
    return kSphereGlbFilename; // relative URI for ARNode
  }

  /// Returns the absolute path of the generated sphere file (if it exists).
  static Future<String> getAbsolutePath() async {
    final dir = await _appFolderDir();
    return '${dir.path}/$kSphereGlbFilename';
  }

  // ── Platform directory ─────────────────────────────────────────────────────

  /// ar_flutter_plugin resolves fileSystemAppFolderGLTF2 URIs against:
  ///   Android → context.getExternalFilesDir(null)
  ///   iOS     → FileManager documents directory
  static Future<Directory> _appFolderDir() async {
    if (Platform.isAndroid) {
      final dir = await getExternalStorageDirectory();
      if (dir != null) return dir;
      return getApplicationDocumentsDirectory();
    }
    return getApplicationDocumentsDirectory();
  }

  // ── GLB builder ────────────────────────────────────────────────────────────

  static Uint8List _buildGlb({required double radius}) {
    // ── 1. Generate UV-sphere geometry ─────────────────────────────────────
    //
    // Vertex layout: (rings+1) × (segments+1) vertices so each ring seam
    // has independent UV values (avoids the texture-wrap discontinuity).
    //
    // Polar angles: φ ∈ [0, π]  (top → bottom)
    // Azimuth:      θ ∈ [0, 2π] (around Y-axis)

    final positions = Float32List((_rings + 1) * (_segments + 1) * 3);
    final normals   = Float32List((_rings + 1) * (_segments + 1) * 3);
    final uvCoords  = Float32List((_rings + 1) * (_segments + 1) * 2);

    int vIdx = 0, uIdx = 0;
    for (int r = 0; r <= _rings; r++) {
      final phi    = math.pi * r / _rings;
      final sinPhi = math.sin(phi);
      final cosPhi = math.cos(phi);

      for (int s = 0; s <= _segments; s++) {
        final theta    = 2.0 * math.pi * s / _segments;
        final sinTheta = math.sin(theta);
        final cosTheta = math.cos(theta);

        // Normal = unit-sphere surface point
        final nx = sinPhi * cosTheta;
        final ny = cosPhi;
        final nz = sinPhi * sinTheta;

        positions[vIdx    ] = nx * radius;
        positions[vIdx + 1] = ny * radius;
        positions[vIdx + 2] = nz * radius;

        normals[vIdx    ] = nx;
        normals[vIdx + 1] = ny;
        normals[vIdx + 2] = nz;

        uvCoords[uIdx    ] = s / _segments;
        uvCoords[uIdx + 1] = r / _rings;

        vIdx += 3;
        uIdx += 2;
      }
    }

    // ── 2. Generate triangle indices (CCW winding) ─────────────────────────
    final indexCount = _rings * _segments * 6;
    final indices    = Uint16List(indexCount);

    int iIdx = 0;
    for (int r = 0; r < _rings; r++) {
      for (int s = 0; s < _segments; s++) {
        final a = r       * (_segments + 1) + s;
        final b = (r + 1) * (_segments + 1) + s;
        final c = b + 1;
        final d = a + 1;
        // Triangle 1
        indices[iIdx++] = a;
        indices[iIdx++] = b;
        indices[iIdx++] = c;
        // Triangle 2
        indices[iIdx++] = a;
        indices[iIdx++] = c;
        indices[iIdx++] = d;
      }
    }

    // ── 3. Pack buffers (all must be 4-byte aligned) ───────────────────────
    final posBytes  = _padTo4Bytes(positions.buffer.asUint8List());
    final normBytes = _padTo4Bytes(normals.buffer.asUint8List());
    final uvBytes   = _padTo4Bytes(uvCoords.buffer.asUint8List());
    final idxBytes  = _padTo4Bytes(indices.buffer.asUint8List());

    final binData = Uint8List(
        posBytes.length + normBytes.length + uvBytes.length + idxBytes.length);
    int off = 0;
    binData.setRange(off, off += posBytes.length,  posBytes);
    binData.setRange(off, off += normBytes.length, normBytes);
    binData.setRange(off, off += uvBytes.length,   uvBytes);
    binData.setRange(off, off += idxBytes.length,  idxBytes);

    // ── 4. Build glTF JSON descriptor ──────────────────────────────────────
    final vertexCount = (_rings + 1) * (_segments + 1);

    final jsonMap = <String, dynamic>{
      'asset'   : {'version': '2.0', 'generator': 'ArSphereGenerator'},
      'scene'   : 0,
      'scenes'  : [{'nodes': [0]}],
      'nodes'   : [{'mesh': 0, 'name': 'POISphere'}],
      'meshes'  : [
        {
          'name': 'Sphere',
          'primitives': [
            {
              'attributes': {
                'POSITION'   : 0,
                'NORMAL'     : 1,
                'TEXCOORD_0' : 2,
              },
              'indices' : 3,
              'material': 0,
              'mode'    : 4, // TRIANGLES
            }
          ],
        }
      ],
      'materials': [
        {
          'name': 'BlueMaterial',
          'pbrMetallicRoughness': {
            'baseColorFactor': _baseColor,
            'metallicFactor' : _metallic,
            'roughnessFactor': _roughness,
          },
          'alphaMode': 'OPAQUE',
          'emissiveFactor': _emissiveColor,
          'doubleSided': false,
        }
      ],
      'accessors': [
        // 0 — POSITION
        {
          'bufferView'    : 0,
          'byteOffset'    : 0,
          'componentType' : 5126, // FLOAT
          'count'         : vertexCount,
          'type'          : 'VEC3',
          'min'           : [-radius, -radius, -radius],
          'max'           : [ radius,  radius,  radius],
        },
        // 1 — NORMAL
        {
          'bufferView'    : 1,
          'byteOffset'    : 0,
          'componentType' : 5126,
          'count'         : vertexCount,
          'type'          : 'VEC3',
        },
        // 2 — TEXCOORD_0
        {
          'bufferView'    : 2,
          'byteOffset'    : 0,
          'componentType' : 5126,
          'count'         : vertexCount,
          'type'          : 'VEC2',
        },
        // 3 — INDICES
        {
          'bufferView'    : 3,
          'byteOffset'    : 0,
          'componentType' : 5123, // UNSIGNED_SHORT
          'count'         : indexCount,
          'type'          : 'SCALAR',
        },
      ],
      'bufferViews': [
        // 0 — positions
        {
          'buffer'     : 0,
          'byteOffset' : 0,
          'byteLength' : posBytes.length,
          'target'     : 34962, // ARRAY_BUFFER
        },
        // 1 — normals
        {
          'buffer'     : 0,
          'byteOffset' : posBytes.length,
          'byteLength' : normBytes.length,
          'target'     : 34962,
        },
        // 2 — UVs
        {
          'buffer'     : 0,
          'byteOffset' : posBytes.length + normBytes.length,
          'byteLength' : uvBytes.length,
          'target'     : 34962,
        },
        // 3 — indices
        {
          'buffer'     : 0,
          'byteOffset' : posBytes.length + normBytes.length + uvBytes.length,
          'byteLength' : idxBytes.length,
          'target'     : 34963, // ELEMENT_ARRAY_BUFFER
        },
      ],
      'buffers': [
        {'byteLength': binData.length},
      ],
    };

    // Encode JSON; pad with ASCII spaces (0x20) to 4-byte boundary
    final jsonBytes    = utf8.encode(jsonEncode(jsonMap));
    final jsonChunk    = _padTo4Bytes(Uint8List.fromList(jsonBytes), padByte: 0x20);

    // ── 5. Assemble final GLB binary ───────────────────────────────────────
    //   12 (header) + 8 (JSON chunk header) + jsonChunk
    //              + 8 (BIN  chunk header) + binData
    final totalLen = 12 + 8 + jsonChunk.length + 8 + binData.length;
    final glb      = ByteData(totalLen);
    int p = 0;

    // Header
    glb.setUint32(p, 0x46546C67, Endian.little); p += 4; // magic "glTF"
    glb.setUint32(p, 2,          Endian.little); p += 4; // version 2
    glb.setUint32(p, totalLen,   Endian.little); p += 4; // total file length

    // JSON chunk
    glb.setUint32(p, jsonChunk.length, Endian.little); p += 4;
    glb.setUint32(p, 0x4E4F534A,       Endian.little); p += 4; // "JSON"
    for (final b in jsonChunk) { glb.setUint8(p++, b); }

    // BIN chunk
    glb.setUint32(p, binData.length, Endian.little); p += 4;
    glb.setUint32(p, 0x004E4942,     Endian.little); p += 4; // "BIN\0"
    for (final b in binData) { glb.setUint8(p++, b); }

    return glb.buffer.asUint8List();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Pads [bytes] with [padByte] (default 0x00) until length is a multiple of 4.
  static Uint8List _padTo4Bytes(Uint8List bytes, {int padByte = 0x00}) {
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
