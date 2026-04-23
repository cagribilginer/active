import 'package:active/features/companion/data/models/context_packet/location_model.dart';
import 'package:active/features/companion/data/models/context_packet/weather_model.dart';
import 'package:active/features/companion/domain/entities/device_status_entity.dart';

/// Contract for sending a fully-assembled [ContextPacketModel] to the
/// FastAPI AI-agent backend.
///
/// The implementation ([AIAgentRepositoryImpl]) is responsible for:
///   - Constructing the [ContextPacketModel] from the supplied parameters.
///   - Serialising and POSTing the payload via Dio.
///   - Logging the outgoing contract for debugging.
abstract class AIAgentRepository {
  /// Constructs a [ContextPacketModel], serialises it, and POSTs it to the
  /// backend `/v1/process` endpoint.
  ///
  /// Parameters:
  /// - [text]     — transcribed or typed user input for this turn.
  /// - [modality] — how the input was captured: "voice" | "text" |
  ///   "ar_tap" | "auto".
  /// - [location] — current GPS snapshot from [LocationNotifier].
  /// - [status]   — current battery level and wall-clock time from
  ///   [DeviceStatusNotifier].
  /// - [weather]  — live weather from [WeatherNotifier].  When `null` the
  ///   implementation substitutes a safe placeholder so the packet is always
  ///   sent regardless of weather-fetch outcome.
  ///
  /// Throws [AIAgentException] on any network or server error.
  Future<void> processInteraction({
    required String text,
    required String modality,
    required LocationModel location,
    required DeviceStatusData status,
    WeatherModel? weather,
  });
}
