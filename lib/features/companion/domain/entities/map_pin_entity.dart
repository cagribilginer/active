import 'package:google_maps_flutter/google_maps_flutter.dart';

/// A place returned by the backend agent, destined for the map layer.
///
/// Domain-layer equivalent of `MapPinModel` (data layer) and the backend's
/// `MapPin` Pydantic model. [latitude] and [longitude] may be null when the
/// Places API did not return coordinates; callers must guard before rendering
/// a [Marker] via [toLatLng].
class MapPinEntity {
  const MapPinEntity({
    required this.placeId,
    required this.label,
    this.latitude,
    this.longitude,
  });

  final String placeId;
  final String label;
  final double? latitude;
  final double? longitude;

  bool get hasCoordinates => latitude != null && longitude != null;

  /// Returns null when coordinates are missing. Guard before rendering.
  LatLng? get toLatLng =>
      hasCoordinates ? LatLng(latitude!, longitude!) : null;
}
