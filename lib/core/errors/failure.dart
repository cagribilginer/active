/// Unified failure representation for use cases and repositories
abstract class Failure {
  final String message;
  final String? code;

  Failure({required this.message, this.code});
}

/// Network failure
class NetworkFailure extends Failure {
  NetworkFailure({String? message, String? code})
      : super(
          message: message ?? 'Network error',
          code: code ?? 'NETWORK_ERROR',
        );
}

/// Server/API failure
class ServerFailure extends Failure {
  final int? statusCode;

  ServerFailure({String? message, String? code, this.statusCode})
      : super(
          message: message ?? 'Server error',
          code: code ?? 'SERVER_ERROR',
        );
}

/// Cache failure
class CacheFailure extends Failure {
  CacheFailure({String? message, String? code})
      : super(
          message: message ?? 'Cache error',
          code: code ?? 'CACHE_ERROR',
        );
}

/// Permission failure
class PermissionFailure extends Failure {
  PermissionFailure({String? message, String? code})
      : super(
          message: message ?? 'Permission denied',
          code: code ?? 'PERMISSION_DENIED',
        );
}

/// Hardware/sensor failure
class HardwareFailure extends Failure {
  HardwareFailure({String? message, String? code})
      : super(
          message: message ?? 'Hardware error',
          code: code ?? 'HARDWARE_ERROR',
        );
}

/// Generic failure
class GeneralFailure extends Failure {
  GeneralFailure({String? message, String? code})
      : super(
          message: message ?? 'An error occurred',
          code: code ?? 'GENERAL_ERROR',
        );
}

// ── AR / Geospatial failures ─────────────────────────────────────────────────

/// The device does not support ARCore Geospatial API.
class GeospatialNotSupportedFailure extends Failure {
  GeospatialNotSupportedFailure()
      : super(
          message: 'This device does not support ARCore Geospatial API.',
          code: 'GEOSPATIAL_NOT_SUPPORTED',
        );
}

/// VPS returned a non-Available status at this location.
class VpsUnavailableFailure extends Failure {
  VpsUnavailableFailure({String? message})
      : super(
          message: message ?? 'VPS is not available at this location.',
          code: 'VPS_UNAVAILABLE',
        );
}

/// Native anchor creation failed.
class AnchorPlacementFailure extends Failure {
  AnchorPlacementFailure({String? message})
      : super(
          message: message ?? 'Failed to place Geospatial anchor.',
          code: 'ANCHOR_PLACEMENT_FAILED',
        );
}

/// AR session failed or lost tracking.
class ArSessionFailure extends Failure {
  ArSessionFailure({String? message})
      : super(
          message: message ?? 'AR session error.',
          code: 'AR_SESSION_ERROR',
        );
}

/// Platform-channel call returned an unexpected error.
class PlatformChannelFailure extends Failure {
  PlatformChannelFailure({String? message})
      : super(
          message: message ?? 'Native platform error.',
          code: 'PLATFORM_CHANNEL_ERROR',
        );
}
