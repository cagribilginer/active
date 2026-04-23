// test/features/ar_experience/helpers/mock_ar_channel.dart
//
// Intercepts every call on the 'com.ku.activeapp/ar_geospatial'
// MethodChannel and returns realistic fake responses.
//
// Usage:
//   setUp(() => MockArChannel.register());
//   tearDown(() => MockArChannel.unregister());

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:active/core/constants/ar_constants.dart';

/// Canned response for a successfully placed anchor.
Map<String, dynamic> fakeAnchorResponse({
  String anchorId  = 'mock-anchor-001',
  String? label,
  double latitude  = 41.08467,
  double longitude = 29.00239,
  double altitude  = 125.0,
  double heading   = 0.0,
}) => {
  'anchorId': anchorId,
  'label'   : label,
  'placedAt': '2026-01-01T00:00:00.000Z',
  'pose': {
    'latitude'          : latitude,
    'longitude'         : longitude,
    'altitude'          : altitude,
    'heading'           : heading,
    'horizontalAccuracy': 1.5,
    'verticalAccuracy'  : 1.2,
    'headingAccuracy'   : 5.0,
  },
};

/// Canned accuracy response that satisfies the placement gate (hAcc < 10 m).
Map<String, dynamic> fakeAccuracyGood({
  double latitude  = 41.08467,
  double longitude = 29.00239,
  double altitude  = 125.0,
  double heading   = 0.0,
}) => {
  'horizontalAccuracy': 5.0,
  'verticalAccuracy'  : 3.0,
  'headingAccuracy'   : 8.0,
  'latitude'          : latitude,
  'longitude'         : longitude,
  'altitude'          : altitude,
  'heading'           : heading,
  'trackingMode'      : 'VPS',
  'sessionState'      : 'Tracking',
};

/// Canned accuracy response below the placement gate (hAcc > 10 m).
Map<String, dynamic> fakeAccuracyPoor({
  double latitude  = 41.08467,
  double longitude = 29.00239,
}) => {
  'horizontalAccuracy': 20.0,
  'verticalAccuracy'  : 8.0,
  'headingAccuracy'   : 15.0,
  'latitude'          : latitude,
  'longitude'         : longitude,
  'altitude'          : 125.0,
  'heading'           : 0.0,
  'trackingMode'      : 'INERTIAL',
  'sessionState'      : 'Localizing',
};

/// Canned VPS-available response.
Map<String, dynamic> fakeVpsAvailable({
  double latitude  = 41.08467,
  double longitude = 29.00239,
}) => {'status': 'AVAILABLE', 'latitude': latitude, 'longitude': longitude};

/// Canned VPS-unavailable response.
Map<String, dynamic> fakeVpsUnavailable({
  double latitude  = 41.08467,
  double longitude = 29.00239,
}) => {'status': 'UNAVAILABLE', 'latitude': latitude, 'longitude': longitude};

// ─────────────────────────────────────────────────────────────────────────────

class MockArChannel {
  MockArChannel._();

  static bool    _geospatialSupported = true;
  static bool    _vpsAvailable        = true;
  static bool    _anchorShouldFail    = false;
  static bool    _accuracyGood        = true;
  static String? _nextAnchorId;

  /// Call in [setUp] to register the fake handler on the binary messenger.
  static void register({
    bool    geospatialSupported = true,
    bool    vpsAvailable        = true,
    bool    anchorShouldFail    = false,
    bool    accuracyGood        = true,
    String? nextAnchorId,
  }) {
    _geospatialSupported = geospatialSupported;
    _vpsAvailable        = vpsAvailable;
    _anchorShouldFail    = anchorShouldFail;
    _accuracyGood        = accuracyGood;
    _nextAnchorId        = nextAnchorId;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(kArGeospatialChannel),
      _handler,
    );
  }

  /// Call in [tearDown] to remove the fake handler.
  static void unregister() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(kArGeospatialChannel),
      null,
    );
  }

  // ── Private handler ────────────────────────────────────────────────────────

  static Future<dynamic> _handler(MethodCall call) async {
    switch (call.method) {

      case kMethodInitSession:
        return null;

      case kMethodCheckGeospatialSupport:
        return _geospatialSupported;

      case kMethodCheckVpsAvailability:
        final args = call.arguments as Map;
        final lat  = (args['latitude']  as num).toDouble();
        final lng  = (args['longitude'] as num).toDouble();
        return _vpsAvailable
            ? fakeVpsAvailable(latitude: lat, longitude: lng)
            : fakeVpsUnavailable(latitude: lat, longitude: lng);

      case kMethodGetGeospatialAccuracy:
        return _accuracyGood
            ? fakeAccuracyGood()
            : fakeAccuracyPoor();

      case kMethodPlaceGeospatialAnchor:
        if (_anchorShouldFail) {
          throw PlatformException(
            code:    'ANCHOR_FAILED',
            message: 'Simulated anchor placement failure.',
          );
        }
        final args    = call.arguments as Map;
        final lat     = (args['latitude']  as num).toDouble();
        final lng     = (args['longitude'] as num).toDouble();
        final alt     = (args['altitude']  as num).toDouble();
        final heading = (args['heading']   as num?)?.toDouble() ?? 0.0;
        final label   = args['label']      as String?;
        return fakeAnchorResponse(
          anchorId : _nextAnchorId ??
              'mock-anchor-${DateTime.now().millisecondsSinceEpoch}',
          label    : label,
          latitude : lat,
          longitude: lng,
          altitude : alt,
          heading  : heading,
        );

      case kMethodRemoveAnchor:
        return null;

      default:
        throw MissingPluginException(
            'MockArChannel: no handler for "${call.method}"');
    }
  }
}
