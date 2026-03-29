import 'package:google_maps_flutter/google_maps_flutter.dart';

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
