import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:active/core/errors/failure.dart';
import 'package:active/features/ar_experience/data/datasources/ar_datasource.dart';
import 'package:active/features/ar_experience/data/repositories/ar_repository_impl.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';

class MockArDatasource extends Mock implements ArDatasource {}

void main() {
  late ArRepositoryImpl repository;
  late MockArDatasource mockDatasource;

  setUp(() {
    mockDatasource = MockArDatasource();
    repository = ArRepositoryImpl(
      arDatasource: mockDatasource,
    );
  });

  group('initializeArSession', () {
    test('should complete successfully', () async {
      await expectLater(repository.initializeArSession(), completes);
    });
  });

  group('placeArAnchor', () {
    final testLocation = GeospatialLocationEntity(
      latitude: 48.8606,
      longitude: 2.3376,
      altitude: 35.0,
      accuracy: 5.0,
      timestamp: DateTime(2026, 3, 24),
    );

    test('should return ArAnchorEntity on success', () async {
      when(() => mockDatasource.placeArAnchor(
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            altitude: any(named: 'altitude'),
            anchorData: any(named: 'anchorData'),
          )).thenAnswer((_) async => 'anchor_123');

      final result = await repository.placeArAnchor(
        location: testLocation,
        poiId: 'louvre_001',
        poiName: 'Louvre Museum',
      );

      expect(result.id, equals('anchor_123'));
      expect(result.poiId, equals('louvre_001'));
      expect(result.poiName, equals('Louvre Museum'));
      expect(result.latitude, equals(48.8606));
      expect(result.longitude, equals(2.3376));
    });

    test('should throw ServerFailure when datasource fails', () async {
      when(() => mockDatasource.placeArAnchor(
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            altitude: any(named: 'altitude'),
            anchorData: any(named: 'anchorData'),
          )).thenThrow(Exception('ARCore unavailable'));

      expect(
        () => repository.placeArAnchor(
          location: testLocation,
          poiId: 'test',
          poiName: 'Test',
        ),
        throwsA(isA<ServerFailure>()),
      );
    });
  });

  group('updateUserLocation', () {
    test('should delegate to datasource', () async {
      when(() => mockDatasource.updateUserLocation(
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            heading: any(named: 'heading'),
            accuracy: any(named: 'accuracy'),
          )).thenAnswer((_) async => true);

      final location = GeospatialLocationEntity(
        latitude: 48.8606,
        longitude: 2.3376,
        altitude: 35.0,
        accuracy: 5.0,
        heading: 180.0,
        timestamp: DateTime(2026, 3, 24),
      );

      await expectLater(
        repository.updateUserLocation(location),
        completes,
      );

      verify(() => mockDatasource.updateUserLocation(
            latitude: 48.8606,
            longitude: 2.3376,
            heading: 180.0,
            accuracy: 5.0,
          )).called(1);
    });
  });

  group('removeArAnchor', () {
    test('should delegate to datasource', () async {
      when(() => mockDatasource.deleteArAnchor(any()))
          .thenAnswer((_) async => true);

      await expectLater(
        repository.removeArAnchor('anchor_1'),
        completes,
      );

      verify(() => mockDatasource.deleteArAnchor('anchor_1')).called(1);
    });

    test('should throw ServerFailure on error', () async {
      when(() => mockDatasource.deleteArAnchor(any()))
          .thenThrow(Exception('Delete failed'));

      expect(
        () => repository.removeArAnchor('anchor_1'),
        throwsA(isA<ServerFailure>()),
      );
    });
  });

  group('isArCoreAvailable', () {
    test('should return true', () async {
      final result = await repository.isArCoreAvailable();

      expect(result, isTrue);
    });
  });

  group('getCameraPose', () {
    test('should return identity pose', () async {
      final result = await repository.getCameraPose();

      expect(result['x'], equals(0.0));
      expect(result['y'], equals(0.0));
      expect(result['z'], equals(0.0));
      expect(result['qx'], equals(0.0));
      expect(result['qy'], equals(0.0));
      expect(result['qz'], equals(0.0));
      expect(result['qw'], equals(1.0));
    });
  });

  group('getNearbyArAnchors', () {
    test('should return the placeholder empty stream', () {
      final stream = repository.getNearbyArAnchors(500.0);

      expectLater(
        stream,
        emits(isEmpty),
      );
    });
  });
}
