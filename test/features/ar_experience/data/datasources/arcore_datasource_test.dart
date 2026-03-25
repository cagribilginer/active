import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:active/features/ar_experience/data/datasources/arcore_datasource.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';

class MockArSessionService extends Mock implements ArSessionService {}

void main() {
  late ArCoreDatasource datasource;
  late MockArSessionService mockSessionService;

  setUp(() {
    mockSessionService = MockArSessionService();
    datasource = ArCoreDatasource(sessionService: mockSessionService);
  });

  group('placeArAnchor', () {
    test('should return anchor ID when session is initialized', () async {
      when(() => mockSessionService.placeGeoAnchor(
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            altitude: any(named: 'altitude'),
            name: any(named: 'name'),
            modelUri: any(named: 'modelUri'),
          )).thenAnswer((_) async => 'test_anchor_1');

      final result = await datasource.placeArAnchor(
        latitude: 48.8606,
        longitude: 2.3376,
        altitude: 35.0,
        anchorData: {
          'poiId': 'test_anchor_1',
          'poiName': 'Louvre Museum',
          'type': 'poi',
        },
      );

      expect(result, equals('test_anchor_1'));
      verify(() => mockSessionService.placeGeoAnchor(
            latitude: 48.8606,
            longitude: 2.3376,
            altitude: 35.0,
            name: 'test_anchor_1',
            modelUri: null,
          )).called(1);
    });

    test('should throw when session returns null', () async {
      when(() => mockSessionService.placeGeoAnchor(
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            altitude: any(named: 'altitude'),
            name: any(named: 'name'),
            modelUri: any(named: 'modelUri'),
          )).thenAnswer((_) async => null);

      expect(
        () => datasource.placeArAnchor(
          latitude: 48.8606,
          longitude: 2.3376,
          anchorData: {'poiId': 'test', 'poiName': 'Test'},
        ),
        throwsException,
      );
    });
  });

  group('deleteArAnchor', () {
    test('should delegate to session service', () async {
      when(() => mockSessionService.removeAnchor(any()))
          .thenAnswer((_) async => true);

      final result = await datasource.deleteArAnchor('anchor_1');

      expect(result, isTrue);
      verify(() => mockSessionService.removeAnchor('anchor_1')).called(1);
    });

    test('should return false when session fails to remove', () async {
      when(() => mockSessionService.removeAnchor(any()))
          .thenAnswer((_) async => false);

      final result = await datasource.deleteArAnchor('nonexistent');

      expect(result, isFalse);
    });
  });

  group('updateUserLocation', () {
    test('should return true when session is initialized', () async {
      when(() => mockSessionService.isInitialized).thenReturn(true);

      final result = await datasource.updateUserLocation(
        latitude: 48.8606,
        longitude: 2.3376,
        heading: 90.0,
        accuracy: 5.0,
      );

      expect(result, isTrue);
    });

    test('should return false when session is not initialized', () async {
      when(() => mockSessionService.isInitialized).thenReturn(false);

      final result = await datasource.updateUserLocation(
        latitude: 48.8606,
        longitude: 2.3376,
        heading: 90.0,
        accuracy: 5.0,
      );

      expect(result, isFalse);
    });
  });

  group('getNearbyArAnchors', () {
    test('should return empty list initially', () async {
      final result = await datasource.getNearbyArAnchors(
        latitude: 48.8606,
        longitude: 2.3376,
        radiusMeters: 500.0,
      );

      expect(result, isEmpty);
    });

    test('should return placed anchors within radius', () async {
      // First place an anchor
      when(() => mockSessionService.placeGeoAnchor(
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            altitude: any(named: 'altitude'),
            name: any(named: 'name'),
            modelUri: any(named: 'modelUri'),
          )).thenAnswer((_) async => 'nearby_anchor');

      await datasource.placeArAnchor(
        latitude: 48.8606,
        longitude: 2.3376,
        altitude: 35.0,
        anchorData: {'poiId': 'nearby_anchor', 'poiName': 'Nearby POI'},
      );

      // Query with same location and large radius
      final result = await datasource.getNearbyArAnchors(
        latitude: 48.8606,
        longitude: 2.3376,
        radiusMeters: 1000.0,
      );

      expect(result, hasLength(1));
      expect(result.first['id'], equals('nearby_anchor'));
    });
  });

  group('streamArAnchors', () {
    test('should emit updates when anchors are placed', () async {
      when(() => mockSessionService.placeGeoAnchor(
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            altitude: any(named: 'altitude'),
            name: any(named: 'name'),
            modelUri: any(named: 'modelUri'),
          )).thenAnswer((_) async => 'streamed_anchor');

      // Subscribe to stream BEFORE placing the anchor
      final future = datasource.streamArAnchors().first;

      // Place an anchor (triggers stream emission)
      await datasource.placeArAnchor(
        latitude: 48.8606,
        longitude: 2.3376,
        anchorData: {'poiId': 'streamed_anchor', 'poiName': 'Stream Test'},
      );

      final result = await future;
      expect(result, hasLength(1));
      expect(result.first['id'], equals('streamed_anchor'));
    });
  });

  group('getArAnchorDetails', () {
    test('should throw when anchor not found', () {
      expect(
        () => datasource.getArAnchorDetails('nonexistent'),
        throwsException,
      );
    });

    test('should return details for placed anchor', () async {
      when(() => mockSessionService.placeGeoAnchor(
            latitude: any(named: 'latitude'),
            longitude: any(named: 'longitude'),
            altitude: any(named: 'altitude'),
            name: any(named: 'name'),
            modelUri: any(named: 'modelUri'),
          )).thenAnswer((_) async => 'detail_anchor');

      await datasource.placeArAnchor(
        latitude: 48.8606,
        longitude: 2.3376,
        altitude: 35.0,
        anchorData: {'poiId': 'detail_anchor', 'poiName': 'Detail Test'},
      );

      final details = await datasource.getArAnchorDetails('detail_anchor');

      expect(details['id'], equals('detail_anchor'));
      expect(details['latitude'], equals(48.8606));
      expect(details['longitude'], equals(2.3376));
    });
  });
}
