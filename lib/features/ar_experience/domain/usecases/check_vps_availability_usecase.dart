// lib/features/ar_experience/domain/usecases/check_vps_availability_usecase.dart
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:active/core/errors/failure.dart';
import 'package:active/features/ar_experience/domain/entities/vps_availability_result.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';

class CheckVpsAvailabilityUsecase {
  const CheckVpsAvailabilityUsecase(this._repository);
  final ArRepository _repository;

  Future<Either<Failure, VpsAvailabilityResult>> call(Params params) async {
    try {
      final result = await _repository.checkVpsAvailability(
        latitude:  params.latitude,
        longitude: params.longitude,
      );
      return Right(result);
    } catch (e) {
      return Left(PlatformChannelFailure(
          message: 'VPS availability check failed: $e'));
    }
  }
}

class Params extends Equatable {
  const Params({required this.latitude, required this.longitude});
  final double latitude;
  final double longitude;

  @override
  List<Object?> get props => [latitude, longitude];
}
