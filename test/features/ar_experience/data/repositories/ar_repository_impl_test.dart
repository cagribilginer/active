import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:active/core/errors/failure.dart';
import 'package:active/features/ar_experience/data/datasources/ar_datasource.dart';
import 'package:active/features/ar_experience/data/repositories/ar_repository_impl.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';

class MockArDatasource extends Mock implements ArDatasource {}

class MockArSessionService extends Mock implements ArSessionService {}

void main() {
  late ArRepositoryImpl repository;
  late MockArDatasource mockDatasource;
  late MockArSessionService mockSessionService;

  setUp(() {
    mockDatasource = MockArDatasource();
    mockSessionService = MockArSessionService();
    repository = ArRepositoryImpl(
      arDatasource: mockDatasource,
      arSessionService: mockSessionService,
    );
  });

  group('initializeArSession', () {
    test('should succeed when session is already initialized', () async {
      when(() => mockSessionService.isInitialized).thenReturn(true);

      await expectLater(repository.initializeArSession(), completes);
    });

    test('should throw ServerFailure when session fails to initialize',
        () async {
      when(() => mockSessionService.isInitialized).thenReturn(false);

      expect(
        repository.initializeArSession(),
        throwsA(isA<ServerFailure>()),
      );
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
    test('should return true when session is initialized', () async {
      when(() => mockSessionService.isInitialized).thenReturn(true);

      final result = await repository.isArCoreAvailable();

      expect(result, isTrue);
    });

    test('should return false when session is not initialized', () async {
      when(() => mockSessionService.isInitialized).thenReturn(false);

      final result = await repository.isArCoreAvailable();

      expect(result, isFalse);
    });
  });

  group('getCameraPose', () {
    test('should return identity when no transform available', () async {
      when(() => mockSessionService.getCameraTransformation())
          .thenReturn(null);

      final result = await repository.getCameraPose();

      expect(result['x'], equals(0.0));
      expect(result['y'], equals(0.0));
      expect(result['z'], equals(0.0));
      expect(result['qw'], equals(1.0));
    });
  });

  group('getNearbyArAnchors', () {
    test('should transform datasource stream to entity stream', () {
      when(() => mockDatasource.streamArAnchors()).thenAnswer(
        (_) => Stream.value([
          {
            'id': 'anchor_1',
            'name': 'Test POI',
            'latitude': 48.8606,
            'longitude': 2.3376,
            'altitude': 35.0,
            'createdAt': '2026-03-24T00:00:00.000',
          },
        ]),
      );

      final stream = repository.getNearbyArAnchors(500.0);

      expectLater(
        stream,
        emits(isA<List>()
            .having((l) => l.length, 'length', 1)
            .having((l) => l.first.poiName, 'first name', 'Test POI')),
      );
    });
  });
}
