import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/companion/domain/entities/map_pin_entity.dart';

/// The current set of AI-suggested places to show in the suggestion strip.
/// Updated each time the backend returns non-empty `map_pins`.
final suggestedPlacesProvider = StateProvider<List<MapPinEntity>>(
  (ref) => const [],
);

/// Whether the user manually dismissed the suggestion strip.
/// Resets to `false` when new suggestions arrive.
final suggestedPlacesDismissedProvider = StateProvider<bool>(
  (ref) => false,
);
