// test/features/ar_experience/domain/usecases/geospatial_usecases_test.dart

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:active/core/errors/failure.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/ar_experience/domain/entities/vps_availability_result.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';
import 'package:active/features/ar_experience/domain/usecases/check_geospatial_support_usecase.dart';
import 'package:active/features/ar_experience/domain/usecases/check_vps_availability_usecase.dart'
    as vps;
import 'package:active/features/ar_experience/domain/usecases/place_geospatial_anchor_usecase.dart'
    as place;

// ── Mock ──────────────────────────────────────────────────────────────────

class MockArRepository extends Mock implements ArRepository {}
class FakeGeospatialLocationEntity extends Fake implements GeospatialLocationEntity {}

// ── Helpers ───────────────────────────────────────────────────────────────

ArAnchorEntity _stubAnchor({
  String id      = 'anchor-1',
  double lat     = 37.4219983,
  double lng     = -122.084,
  double alt     = 10.0,
  String name    = 'Test POI',
}) =>
    ArAnchorEntity(
      id:        id,
      poiId:     id,
      poiName:   name,
      latitude:  lat,
      longitude: lng,
      altitude:  alt,
      createdAt: DateTime(2026, 3, 26),
    );

VpsAvailabilityResult _vpsResult(VpsAvailabilityStatus status) =>
    VpsAvailabilityResult(
      status:    status,
      latitude:  37.4219983,
      longitude: -122.084,
    );

// ═════════════════════════════════════════════════════════════════════════

void main() {
  late MockArRepository mockRepo;

  setUpAll(() {
    registerFallbackValue(FakeGeospatialLocationEntity());
  });

  setUp(() => mockRepo = MockArRepository());

  // ── CheckGeospatialSupportUsecase ────────────────────────────────────

  group('CheckGeospatialSupportUsecase', () {
    late CheckGeospatialSupportUsecase usecase;
    setUp(() => usecase = CheckGeospatialSupportUsecase(mockRepo));

    test('returns Right(true) when device supports Geospatial API', () async {
      when(() => mockRepo.isGeospatialSupported())
          .thenAnswer((_) async => true);

      final result = await usecase();
      expect(result, const Right<Failure, bool>(true));
    });

    test('returns Right(false) when device does not support it', () async {
      when(() => mockRepo.isGeospatialSupported())
          .thenAnswer((_) async => false);

      final result = await usecase();
      expect(result, const Right<Failure, bool>(false));
    });

    test('returns Left when repository throws', () async {
      when(() => mockRepo.isGeospatialSupported())
          .thenThrow(Exception('ARCore unavailable'));

      final result = await usecase();
      expect(result.isLeft(), isTrue);
      result.fold(
        (l) => expect(l.message, contains('Geospatial support check failed')),
        (r) => fail('Expected Left'),
      );
    });
  });

  // ── CheckVpsAvailabilityUsecase ──────────────────────────────────────

  group('CheckVpsAvailabilityUsecase', () {
    late vps.CheckVpsAvailabilityUsecase usecase;
    setUp(() => usecase = vps.CheckVpsAvailabilityUsecase(mockRepo));

    test('returns Right(available) when VPS is available', () async {
      when(() => mockRepo.checkVpsAvailability(
            latitude:  any(named: 'latitude'),
            longitude: any(named: 'longitude'),
          )).thenAnswer((_) async => _vpsResult(VpsAvailabilityStatus.available));

      final result = await usecase(
        const vps.Params(latitude: 37.4219983, longitude: -122.084),
      );

      result.fold(
        (l) => fail('Expected Right, got: ${l.message}'),
        (r) {
          expect(r.status, VpsAvailabilityStatus.available);
          expect(r.isAvailable, isTrue);
        },
      );
    });

    test('returns Right(unavailable) when VPS is not available', () async {
      when(() => mockRepo.checkVpsAvailability(
            latitude:  any(named: 'latitude'),
            longitude: any(named: 'longitude'),
          )).thenAnswer(
              (_) async => _vpsResult(VpsAvailabilityStatus.unavailable));

      final result = await usecase(
        const vps.Params(latitude: 37.4219983, longitude: -122.084),
      );

      result.fold(
        (l) => fail('Expected Right'),
        (r) => expect(r.isAvailable, isFalse),
      );
    });

    test('returns Left when repository throws', () async {
      when(() => mockRepo.checkVpsAvailability(
            latitude:  any(named: 'latitude'),
            longitude: any(named: 'longitude'),
          )).thenThrow(Exception('Network error'));

      final result = await usecase(
        const vps.Params(latitude: 37.4219983, longitude: -122.084),
      );

      expect(result.isLeft(), isTrue);
      result.fold(
        (l) => expect(l.message, contains('VPS availability check failed')),
        (r) => fail('Expected Left'),
      );
    });
  });

  // ── PlaceGeospatialAnchorUsecase ─────────────────────────────────────

  group('PlaceGeospatialAnchorUsecase', () {
    late place.PlaceGeospatialAnchorUsecase usecase;
    setUp(() => usecase = place.PlaceGeospatialAnchorUsecase(mockRepo));

    test('returns Right(ArAnchorEntity) on successful placement', () async {
      final expected = _stubAnchor(name: 'My Café');
      when(() => mockRepo.placeArAnchor(
            location: any(named: 'location'),
            poiId:    any(named: 'poiId'),
            poiName:  any(named: 'poiName'),
          )).thenAnswer((_) async => expected);

      final result = await usecase(
        const place.Params(
          latitude:  37.4219983,
          longitude: -122.084,
          altitude:  10.0,
          heading:   45.0,
          label:     'My Café',
        ),
      );

      result.fold(
        (l) => fail('Expected Right, got: ${l.message}'),
        (r) {
          expect(r.poiName,   'My Café');
          expect(r.latitude,  37.4219983);
          expect(r.longitude, -122.084);
        },
      );
    });

    test('returns Left(AnchorPlacementFailure) when placement throws',
        () async {
      when(() => mockRepo.placeArAnchor(
            location: any(named: 'location'),
            poiId:    any(named: 'poiId'),
            poiName:  any(named: 'poiName'),
          )).thenThrow(Exception('ARCore tracking lost'));

      final result = await usecase(
        const place.Params(
          latitude:  37.4219983,
          longitude: -122.084,
          altitude:  10.0,
        ),
      );

      expect(result.isLeft(), isTrue);
      result.fold(
        (l) => expect(l.message, contains('Anchor placement failed')),
        (r) => fail('Expected Left'),
      );
    });

    test('generates a poiId automatically when none is provided', () async {
      final expected = _stubAnchor();
      when(() => mockRepo.placeArAnchor(
            location: any(named: 'location'),
            poiId:    any(named: 'poiId'),
            poiName:  any(named: 'poiName'),
          )).thenAnswer((_) async => expected);

      final params = const place.Params(
        latitude:  48.8584,
        longitude: 2.2945,
        altitude:  50.0,
      );

      // Auto-generated poiId should be non-empty
      expect(params.poiId, isNotEmpty);

      await usecase(params);
      verify(() => mockRepo.placeArAnchor(
            location: any(named: 'location'),
            poiId:    any(named: 'poiId'),
            poiName:  any(named: 'poiName'),
          )).called(1);
    });
  });
}
