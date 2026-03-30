// lib/features/ar_experience/domain/usecases/place_geospatial_anchor_usecase.dart
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:active/core/errors/failure.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';

class PlaceGeospatialAnchorUsecase {
  const PlaceGeospatialAnchorUsecase(this._repository);
  final ArRepository _repository;

  Future<Either<Failure, ArAnchorEntity>> call(Params params) async {
    try {
      final location = GeospatialLocationEntity(
        latitude:  params.latitude,
        longitude: params.longitude,
        altitude:  params.altitude,
        accuracy:  0.0,
        heading:   params.heading,
        timestamp: DateTime.now().toUtc(),
      );
      final anchor = await _repository.placeArAnchor(
        location:             location,
        poiId:                params.poiId,
        poiName:              params.label ?? 'POI Marker',
        description:          params.description,
        altitudeAboveTerrain: params.altitudeAboveTerrain,
      );
      return Right(anchor);
    } catch (e) {
      return Left(AnchorPlacementFailure(message: 'Anchor placement failed: $e'));
    }
  }
}

class Params extends Equatable {
  const Params({
    required this.latitude,
    required this.longitude,
    required this.altitude,
    this.heading = 0.0,
    this.label,
    this.description,
    this.altitudeAboveTerrain = 0.0,
    String? poiId,
  }) : poiId = poiId ?? 'poi_${latitude}_$longitude';

  final double latitude;
  final double longitude;
  final double altitude;
  final double heading;
  final String? label;
  final String? description;
  final double altitudeAboveTerrain;
  final String poiId;

  @override
  List<Object?> get props =>
      [latitude, longitude, altitude, heading, label, description,
       altitudeAboveTerrain, poiId];
}
