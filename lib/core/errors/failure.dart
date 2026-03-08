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
