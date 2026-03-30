import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:active/core/errors/failure.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';
import 'package:active/features/ar_experience/presentation/controllers/ar_experience_provider.dart';

class MockArRepository extends Mock implements ArRepository {}

class FakeGeospatialLocation extends Fake
    implements GeospatialLocationEntity {}

void main() {
  late ArExperienceStateNotifier notifier;
  late MockArRepository mockRepository;

  setUpAll(() {
    registerFallbackValue(FakeGeospatialLocation());
  });

  setUp(() {
    mockRepository = MockArRepository();
    notifier = ArExperienceStateNotifier(mockRepository);
  });

  tearDown(() {
    notifier.dispose();
  });

  group('ArExperienceStateNotifier', () {
    test('initial state should be initial', () {
      expect(notifier.state, isA<ArExperienceState>());
      expect(notifier.state.isActive, isFalse);
      expect(notifier.state.isError, isFalse);
    });

    group('initializeArSession', () {
      test('should transition to ready on success', () async {
        when(() => mockRepository.initializeArSession())
            .thenAnswer((_) async {});

        await notifier.initializeArSession();

        expect(notifier.state.isActive, isTrue);
      });

      test('should transition to error on failure', () async {
        when(() => mockRepository.initializeArSession())
            .thenThrow(ServerFailure(message: 'ARCore not supported'));

        await notifier.initializeArSession();

        expect(notifier.state.isError, isTrue);
        expect(notifier.state.errorMessage, isNotNull);
      });
    });

    group('placeAnchor', () {
      test('should transition to anchorPlaced on success', () async {
        final testAnchor = ArAnchorEntity(
          id: 'anchor_1',
          poiId: 'louvre_001',
          poiName: 'Louvre Museum',
          latitude: 48.8606,
          longitude: 2.3376,
          altitude: 35.0,
          createdAt: DateTime(2026, 3, 24),
        );

        when(() => mockRepository.placeArAnchor(
              location: any(named: 'location'),
              poiId: any(named: 'poiId'),
              poiName: any(named: 'poiName'),
            )).thenAnswer((_) async => testAnchor);

        final location = GeospatialLocationEntity(
          latitude: 48.8606,
          longitude: 2.3376,
          altitude: 35.0,
          accuracy: 5.0,
          timestamp: DateTime(2026, 3, 24),
        );

        await notifier.placeAnchor(
          location: location,
          poiId: 'louvre_001',
          poiName: 'Louvre Museum',
        );

        expect(notifier.state.placedAnchor, isNotNull);
        expect(notifier.state.placedAnchor!.poiName, equals('Louvre Museum'));
      });

      test('should transition to error on failure', () async {
        when(() => mockRepository.placeArAnchor(
              location: any(named: 'location'),
              poiId: any(named: 'poiId'),
              poiName: any(named: 'poiName'),
            )).thenThrow(ServerFailure(message: 'Anchor placement failed'));

        final location = GeospatialLocationEntity(
          latitude: 48.8606,
          longitude: 2.3376,
          altitude: 35.0,
          accuracy: 5.0,
          timestamp: DateTime(2026, 3, 24),
        );

        await notifier.placeAnchor(
          location: location,
          poiId: 'test',
          poiName: 'Test',
        );

        expect(notifier.state.isError, isTrue);
      });
    });

    group('removeAnchor', () {
      test('should transition to anchorRemoved on success', () async {
        when(() => mockRepository.removeArAnchor(any()))
            .thenAnswer((_) async {});

        await notifier.removeAnchor('anchor_1');

        // State should reflect removal
        expect(notifier.state.isActive, isFalse);
      });
    });

    group('reset', () {
      test('should return to initial state', () async {
        when(() => mockRepository.initializeArSession())
            .thenAnswer((_) async {});

        await notifier.initializeArSession();
        expect(notifier.state.isActive, isTrue);

        notifier.reset();
        expect(notifier.state.isActive, isFalse);
      });
    });

    group('ArExperienceState', () {
      test('isActive should be true for ready, placingAnchor, anchorPlaced, locationUpdated', () {
        expect(const ArExperienceState.ready().isActive, isTrue);
        expect(const ArExperienceState.placingAnchor().isActive, isTrue);
        expect(const ArExperienceState.locationUpdated().isActive, isTrue);

        final anchor = ArAnchorEntity(
          id: '1',
          poiId: '1',
          poiName: 'Test',
          latitude: 0,
          longitude: 0,
          altitude: 0,
          createdAt: DateTime.now(),
        );
        expect(
          ArExperienceState.anchorPlaced(anchor: anchor).isActive,
          isTrue,
        );
      });

      test('isActive should be false for initial, initializing, error, anchorRemoved', () {
        expect(const ArExperienceState.initial().isActive, isFalse);
        expect(const ArExperienceState.initializing().isActive, isFalse);
        expect(
          const ArExperienceState.error(message: 'err').isActive,
          isFalse,
        );
        expect(const ArExperienceState.anchorRemoved().isActive, isFalse);
      });

      test('errorMessage should return message for error state', () {
        const state = ArExperienceState.error(message: 'test error');
        expect(state.errorMessage, equals('test error'));
      });

      test('errorMessage should return null for non-error state', () {
        expect(const ArExperienceState.ready().errorMessage, isNull);
      });
    });
  });
}
