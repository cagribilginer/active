// test/features/ar_experience/helpers/mock_ar_channel.dart
//
// Intercepts every call on the 'com.example.active/ar_geospatial'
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
  String anchorId       = 'mock-anchor-001',
  String? label,
  double latitude       = 37.4219983,
  double longitude      = -122.084,
  double altitude       = 10.0,
  double heading        = 0.0,
}) => {
  'anchorId' : anchorId,
  'label'    : label,
  'placedAt' : '2026-03-26T10:00:00.000Z',
  'pose'     : {
    'latitude'           : latitude,
    'longitude'          : longitude,
    'altitude'           : altitude,
    'heading'            : heading,
    'horizontalAccuracy' : 1.5,
    'verticalAccuracy'   : 1.2,
    'headingAccuracy'    : 5.0,
  },
};

/// Canned VPS-available response.
Map<String, dynamic> fakeVpsAvailable({
  double latitude  = 37.4219983,
  double longitude = -122.084,
}) => {'status': 'AVAILABLE', 'latitude': latitude, 'longitude': longitude};

/// Canned VPS-unavailable response.
Map<String, dynamic> fakeVpsUnavailable({
  double latitude  = 37.4219983,
  double longitude = -122.084,
}) => {'status': 'UNAVAILABLE', 'latitude': latitude, 'longitude': longitude};

// ─────────────────────────────────────────────────────────────────────────────

class MockArChannel {
  MockArChannel._();

  // Overridable per-test flags
  static bool _geospatialSupported = true;
  static bool _vpsAvailable        = true;
  static bool _anchorShouldFail    = false;
  static String? _nextAnchorId;

  /// Call in [setUp] — registers the fake handler on the binary messenger.
  static void register({
    bool geospatialSupported = true,
    bool vpsAvailable        = true,
    bool anchorShouldFail    = false,
    String? nextAnchorId,
  }) {
    _geospatialSupported = geospatialSupported;
    _vpsAvailable        = vpsAvailable;
    _anchorShouldFail    = anchorShouldFail;
    _nextAnchorId        = nextAnchorId;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(kArGeospatialChannel),
      _handler,
    );
  }

  /// Call in [tearDown] — removes the fake handler.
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
          anchorId  : _nextAnchorId ?? 'mock-anchor-${DateTime.now().millisecondsSinceEpoch}',
          label     : label,
          latitude  : lat,
          longitude : lng,
          altitude  : alt,
          heading   : heading,
        );

      case kMethodRemoveAnchor:
        return null;

      default:
        throw MissingPluginException(
            'MockArChannel: no handler for method "${call.method}"');
    }
  }
}
