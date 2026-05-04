import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/companion/domain/entities/map_pin_entity.dart';

extension MapPinToArPoi on MapPinEntity {
  /// Converts to a minimal [ArPoi] suitable for [startRouteToPoi].
  /// Returns null when coordinates are missing.
  ArPoi? toArPoi() => hasCoordinates
      ? ArPoi(placeId: placeId, name: label, lat: latitude!, lng: longitude!)
      : null;
}
