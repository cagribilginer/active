// lib/features/ar_experience/presentation/widgets/ar_geospatial_view.dart
//
// Flutter widget that embeds the native ARSCNView via UiKitView.
//
// Usage:
//
//   final _controller = ARGeospatialController();
//
//   ARGeospatialView(
//     onViewCreated: (controller) async {
//       await controller.initSession();
//       await controller.placeAnchor(latitude: 41.08, longitude: 29.00);
//     },
//   )
//
// The view type "ar_geospatial_view" must match the `withId:` string in
// AppDelegate.swift — any mismatch silently renders a black rectangle.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:active/features/ar_experience/data/services/ar_geospatial_controller.dart';

/// Called once the native UiKitView is ready.
/// [controller] is pre-wired to the correct MethodChannel — call
/// [ARGeospatialController.initSession] to start ARKit.
typedef ARViewCreatedCallback = void Function(ARGeospatialController controller);

class ARGeospatialView extends StatefulWidget {
  const ARGeospatialView({
    super.key,
    required this.onViewCreated,
    this.creationParams,
  });

  /// Invoked once the platform view has been embedded in the widget tree.
  final ARViewCreatedCallback onViewCreated;

  /// Optional key/value map forwarded to the native factory's `args` parameter.
  /// Use this to pass configuration to the native side at creation time.
  final Map<String, dynamic>? creationParams;

  @override
  State<ARGeospatialView> createState() => _ARGeospatialViewState();
}

class _ARGeospatialViewState extends State<ARGeospatialView> {
  late final ARGeospatialController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ARGeospatialController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPlatformViewCreated(int id) {
    // The native view is now in the hierarchy and the MethodChannel is live.
    widget.onViewCreated(_controller);
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isIOS) {
      // Android support will use a separate SurfaceView-based view type.
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Text(
            'AR is only supported on iOS in this build.',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }

    return UiKitView(
      viewType: 'ar_geospatial_view',
      onPlatformViewCreated: _onPlatformViewCreated,
      layoutDirection: TextDirection.ltr,
      creationParams: widget.creationParams,
      creationParamsCodec: const StandardMessageCodec(),
      gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
      },
    );
  }
}
