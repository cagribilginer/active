import 'dart:math';

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Decodes an encoded polyline by trying both precision 5 and 6, then picks
/// the candidate whose endpoints best match [origin] and [destination].
///
/// Google's Routes API can return polylines at either precision depending on
/// the endpoint and `polylineEncoding` mode. A precision-6 string decoded as
/// precision-5 produces coordinates off by 10×, which renders as a route
/// crossing buildings and entire neighborhoods.
///
/// Returns an empty list if neither precision yields any valid points.
List<LatLng> decodePolylineWithValidation({
  required String encoded,
  required LatLng origin,
  required LatLng destination,
}) {
  if (encoded.isEmpty) return const [];

  final candidates = <List<LatLng>>[];
  for (final precision in const [6, 5]) {
    try {
      final pts = decodePolyline(encoded, precisionExponent: precision);
      if (pts.length >= 2 && _allPointsInRange(pts)) {
        candidates.add(pts);
      }
    } on FormatException {
      // Try the next precision candidate.
    }
  }

  if (candidates.isEmpty) return const [];

  candidates.sort(
    (a, b) => _endpointScore(a, origin, destination)
        .compareTo(_endpointScore(b, origin, destination)),
  );

  return candidates.first;
}

bool _allPointsInRange(List<LatLng> points) {
  for (final p in points) {
    if (p.latitude < -90 || p.latitude > 90) return false;
    if (p.longitude < -180 || p.longitude > 180) return false;
  }
  return true;
}

double _endpointScore(List<LatLng> pts, LatLng origin, LatLng destination) {
  if (pts.isEmpty) return double.infinity;
  final start = pts.first;
  final end = pts.last;
  final direct = _distanceKm(start, origin) + _distanceKm(end, destination);
  final reversed = _distanceKm(start, destination) + _distanceKm(end, origin);
  return min(direct, reversed);
}

double _distanceKm(LatLng a, LatLng b) {
  const earthRadiusKm = 6371.0;
  final dLat = _degToRad(b.latitude - a.latitude);
  final dLng = _degToRad(b.longitude - a.longitude);
  final lat1 = _degToRad(a.latitude);
  final lat2 = _degToRad(b.latitude);
  final h = sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1) * cos(lat2) * sin(dLng / 2) * sin(dLng / 2);
  return earthRadiusKm * 2 * atan2(sqrt(h), sqrt(1 - h));
}

double _degToRad(double degrees) => degrees * (pi / 180.0);

/// Decodes a Google Encoded Polyline string into a list of [LatLng] points.
///
/// Algorithm reference:
/// https://developers.google.com/maps/documentation/utilities/polylinealgorithm
List<LatLng> decodePolyline(
  String encoded, {
  int precisionExponent = 5,
}) {
  if (encoded.isEmpty) return const [];

  if (precisionExponent < 0 || precisionExponent > 12) {
    throw ArgumentError.value(
      precisionExponent,
      'precisionExponent',
      'Must be between 0 and 12.',
    );
  }

  var scale = 1.0;
  for (var i = 0; i < precisionExponent; i++) {
    scale *= 10;
  }

  final points = <LatLng>[];
  int index = 0;
  int lat = 0;
  int lng = 0;

  while (index < encoded.length) {
    // Decode latitude
    int shift = 0;
    int result = 0;
    int byte;
    do {
      if (index >= encoded.length) {
        throw const FormatException('Malformed polyline while decoding latitude.');
      }
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1F) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

    // Decode longitude
    shift = 0;
    result = 0;
    do {
      if (index >= encoded.length) {
        throw const FormatException(
          'Malformed polyline while decoding longitude.',
        );
      }
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1F) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

    points.add(LatLng(lat / scale, lng / scale));
  }

  return points;
}
