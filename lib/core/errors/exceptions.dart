/// Base exception for all application failures
abstract class AppException implements Exception {
  final String message;
  final String? code;

  AppException({required this.message, this.code});

  @override
  String toString() => 'AppException: $message';
}

/// Exception for network-related failures
class NetworkException extends AppException {
  NetworkException({String? message, String? code})
      : super(
          message: message ?? 'Network error occurred',
          code: code ?? 'NETWORK_ERROR',
        );
}

/// Exception for API-related failures
class ApiException extends AppException {
  final int? statusCode;

  ApiException({
    String? message,
    String? code,
    this.statusCode,
  }) : super(
    message: message ?? 'API error occurred',
    code: code ?? 'API_ERROR',
  );
}

/// Exception for validation failures
class ValidationException extends AppException {
  ValidationException({String? message, String? code})
      : super(
          message: message ?? 'Validation failed',
          code: code ?? 'VALIDATION_ERROR',
        );
}

/// Exception for permission-related failures
class PermissionException extends AppException {
  PermissionException({String? message, String? code})
      : super(
          message: message ?? 'Permission denied',
          code: code ?? 'PERMISSION_DENIED',
        );
}

/// Exception for AR/sensor failures
class HardwareException extends AppException {
  HardwareException({String? message, String? code})
      : super(
          message: message ?? 'Hardware error',
          code: code ?? 'HARDWARE_ERROR',
        );
}

/// Exception for cache/local storage failures
class CacheException extends AppException {
  CacheException({String? message, String? code})
      : super(
          message: message ?? 'Cache error',
          code: code ?? 'CACHE_ERROR',
        );
}

/// Exception for unknown/unexpected failures
class UnknownException extends AppException {
  UnknownException({String? message, String? code})
      : super(
          message: message ?? 'Unknown error occurred',
          code: code ?? 'UNKNOWN_ERROR',
        );
}
