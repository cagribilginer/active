// lib/features/ar_experience/domain/usecases/check_geospatial_support_usecase.dart
import 'package:dartz/dartz.dart';
import 'package:active/core/errors/failure.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';

/// Returns [true] wrapped in [Right] if ARCore Geospatial API is
/// supported on the current device, or a [Failure] on the left.
class CheckGeospatialSupportUsecase {
  const CheckGeospatialSupportUsecase(this._repository);
  final ArRepository _repository;

  Future<Either<Failure, bool>> call() async {
    try {
      final supported = await _repository.isGeospatialSupported();
      return Right(supported);
    } catch (e) {
      return Left(PlatformChannelFailure(
          message: 'Geospatial support check failed: $e'));
    }
  }
}
