// lib/features/ar_experience/data/services/indoor_outdoor_detector.dart
//
// Uses GPS horizontal accuracy to infer indoor / outdoor context.
//
// Outdoors  → good satellite lock  → accuracy < 20 m
// Indoors   → weak / no lock       → accuracy > 50 m or unavailable
// Unknown   → 20–50 m grey zone    → near window / partial coverage
//
// sensors_plus 4.x does not expose a light sensor or barometer stream,
// so GPS accuracy is the only signal used here.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

// ── Public types ─────────────────────────────────────────────────────────────

enum LocationContext { outdoor, indoor, unknown }

@immutable
class OutdoorDetectionResult {
  const OutdoorDetectionResult({
    required this.context,
    required this.gpsAccuracy,
    required this.confidence,
  });

  final LocationContext context;

  /// GPS horizontal accuracy in metres. Null = unavailable or permission denied.
  final double? gpsAccuracy;

  /// 0.0–1.0 confidence in the verdict.
  final double confidence;

  bool get isOutdoor => context == LocationContext.outdoor;
  bool get isIndoor  => context == LocationContext.indoor;

  @override
  String toString() =>
      'OutdoorDetectionResult('
      'context: $context, '
      'gps: ${gpsAccuracy?.toStringAsFixed(1) ?? 'n/a'} m, '
      'confidence: ${(confidence * 100).toStringAsFixed(0)}%)';
}

// ── Thresholds ────────────────────────────────────────────────────────────────

const double _kOutdoorAccuracy = 20.0; // metres — clear sky lock
const double _kIndoorAccuracy  = 50.0; // metres — blocked signal

// ── Detector ─────────────────────────────────────────────────────────────────

class IndoorOutdoorDetector {
  IndoorOutdoorDetector._();

  /// Resolves quickly (~2–5 s depending on GPS fix time).
  static Future<OutdoorDetectionResult> detect() async {
    final accuracy = await _getGpsAccuracy();
    return _decide(accuracy);
  }

  /// Synchronous variant — use when you already have a GPS accuracy value
  /// (e.g. from a position you obtained independently).
  static OutdoorDetectionResult fromAccuracy(double accuracy) =>
      _decide(accuracy);

  // ── GPS ────────────────────────────────────────────────────────────────────

  static Future<double?> _getGpsAccuracy() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      ).timeout(const Duration(seconds: 6));
      return pos.accuracy;
    } catch (_) {
      return null;
    }
  }

  // ── Decision ──────────────────────────────────────────────────────────────

  static OutdoorDetectionResult _decide(double? accuracy) {
    if (accuracy == null) {
      return const OutdoorDetectionResult(
        context:     LocationContext.unknown,
        gpsAccuracy: null,
        confidence:  0.0,
      );
    }

    if (accuracy <= _kOutdoorAccuracy) {
      return OutdoorDetectionResult(
        context:     LocationContext.outdoor,
        gpsAccuracy: accuracy,
        // Confidence scales with how much better than threshold we are
        confidence:  (_kOutdoorAccuracy / accuracy).clamp(0.0, 1.0),
      );
    }

    if (accuracy >= _kIndoorAccuracy) {
      return OutdoorDetectionResult(
        context:     LocationContext.indoor,
        gpsAccuracy: accuracy,
        confidence:  (accuracy / 100.0).clamp(0.0, 1.0),
      );
    }

    // Grey zone 20–50 m (near window, partial sky view)
    return OutdoorDetectionResult(
      context:     LocationContext.unknown,
      gpsAccuracy: accuracy,
      confidence:  0.5,
    );
  }
}
