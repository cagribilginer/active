// test/features/ar_experience/data/datasources/ar_native_datasource_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:active/features/ar_experience/data/datasources/ar_native_datasource.dart';
import 'package:active/features/ar_experience/data/models/vps_availability_model.dart';
import 'package:active/features/ar_experience/domain/entities/vps_availability_result.dart';
import '../../helpers/mock_ar_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ArNativeDatasource datasource;

  setUp(() {
    datasource = ArNativeDatasource();
  });

  tearDown(MockArChannel.unregister);

  // ── initArSession ──────────────────────────────────────────────────────────

  group('initArSession', () {
    test('completes without error when channel responds', () async {
      MockArChannel.register();
      await expectLater(datasource.initArSession(), completes);
    });

    test('completes silently when plugin is missing (MissingPluginException)',
        () async {
      // No handler registered → MissingPluginException is caught internally
      await expectLater(datasource.initArSession(), completes);
    });
  });

  // ── checkGeospatialSupport ─────────────────────────────────────────────────

  group('checkGeospatialSupport', () {
    test('returns true when native side reports supported', () async {
      MockArChannel.register(geospatialSupported: true);
      final result = await datasource.checkGeospatialSupport();
      expect(result, isTrue);
    });

    test('returns false when native side reports not supported', () async {
      MockArChannel.register(geospatialSupported: false);
      final result = await datasource.checkGeospatialSupport();
      expect(result, isFalse);
    });

    test('returns false when plugin is missing', () async {
      // No handler → MissingPluginException → returns false
      final result = await datasource.checkGeospatialSupport();
      expect(result, isFalse);
    });
  });

  // ── checkVpsAvailability ───────────────────────────────────────────────────

  group('checkVpsAvailability', () {
    const lat = 37.4219983;
    const lng = -122.084;

    test('returns AVAILABLE model when VPS is available', () async {
      MockArChannel.register(vpsAvailable: true);
      final result = await datasource.checkVpsAvailability(lat, lng);
      expect(result, isA<VpsAvailabilityModel>());
      expect(result.status, VpsAvailabilityStatus.available);
      expect(result.latitude,  lat);
      expect(result.longitude, lng);
    });

    test('returns UNAVAILABLE model when VPS is not available', () async {
      MockArChannel.register(vpsAvailable: false);
      final result = await datasource.checkVpsAvailability(lat, lng);
      expect(result.status, VpsAvailabilityStatus.unavailable);
    });

    test('returns UNKNOWN model when plugin is missing', () async {
      // No handler → MissingPluginException → returns UNKNOWN
      final result = await datasource.checkVpsAvailability(lat, lng);
      expect(result.status, VpsAvailabilityStatus.unknown);
    });
  });

  // ── placeGeospatialAnchor ──────────────────────────────────────────────────

  group('placeGeospatialAnchor', () {
    const lat     = 37.4219983;
    const lng     = -122.084;
    const alt     = 10.0;
    const heading = 45.0;

    test('returns anchor map with correct coordinates', () async {
      MockArChannel.register(nextAnchorId: 'anchor-abc');
      final result = await datasource.placeGeospatialAnchor(
        latitude:  lat,
        longitude: lng,
        altitude:  alt,
        heading:   heading,
        label:     'Test POI',
      );

      expect(result['anchorId'], 'anchor-abc');
      expect(result['label'],    'Test POI');
      final pose = result['pose'] as Map;
      expect(pose['latitude'],  lat);
      expect(pose['longitude'], lng);
      expect(pose['altitude'],  alt);
      expect(pose['heading'],   heading);
    });

    test('forwards null label when not provided', () async {
      MockArChannel.register();
      final result = await datasource.placeGeospatialAnchor(
        latitude:  lat,
        longitude: lng,
        altitude:  alt,
        heading:   0.0,
      );
      expect(result['label'], isNull);
    });

    test('throws when native side returns a PlatformException', () async {
      MockArChannel.register(anchorShouldFail: true);
      expect(
        () => datasource.placeGeospatialAnchor(
          latitude:  lat,
          longitude: lng,
          altitude:  alt,
          heading:   0.0,
        ),
        throwsException,
      );
    });
  });

  // ── removeAnchor ───────────────────────────────────────────────────────────

  group('removeAnchor', () {
    test('completes without error', () async {
      MockArChannel.register();
      await expectLater(
        datasource.removeAnchor('mock-anchor-001'),
        completes,
      );
    });

    test('completes silently when plugin is missing', () async {
      await expectLater(
        datasource.removeAnchor('mock-anchor-001'),
        completes,
      );
    });
  });
}
