import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/companion/domain/entities/map_pin_entity.dart';

/// Map pins pushed by the backend `/v1/process` response.
///
/// The navigation page watches this and renders a [Marker] for each pin with
/// known coordinates. Updated whenever [AIAgentRepository.processInteraction]
/// resolves successfully; cleared via `.state = const []` if desired.
final mapPinsProvider =
    StateProvider<List<MapPinEntity>>((ref) => const []);
