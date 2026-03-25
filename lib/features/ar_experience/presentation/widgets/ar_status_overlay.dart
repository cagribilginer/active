// lib/features/ar_experience/presentation/widgets/ar_status_overlay.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/ar_experience/presentation/controllers/geospatial_provider.dart';

/// Transparent status card shown at the top of the AR view.
/// Reflects the current [GeospatialState] from Riverpod.
class ArStatusOverlay extends ConsumerWidget {
  const ArStatusOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(geospatialProvider);

    final (IconData icon, String label, Color color) =
        switch (state.status) {
      GeospatialStatus.initial => (
          Icons.hourglass_empty,
          'Initialising…',
          Colors.grey
        ),
      GeospatialStatus.loading => (Icons.sync, 'Checking…', Colors.blue),
      GeospatialStatus.sessionReady => (
          Icons.check_circle_outline,
          'Session Ready',
          Colors.green
        ),
      GeospatialStatus.geospatialNotSupported => (
          Icons.error_outline,
          'Geospatial API not supported',
          Colors.red
        ),
      GeospatialStatus.checkingVps => (
          Icons.gps_fixed,
          'Checking VPS…',
          Colors.orange
        ),
      GeospatialStatus.vpsAvailable => (
          Icons.satellite_alt,
          'VPS Available ✓',
          Colors.green
        ),
      GeospatialStatus.vpsUnavailable => (
          Icons.gps_off,
          'VPS Unavailable at this location',
          Colors.red
        ),
      GeospatialStatus.placingAnchor => (
          Icons.push_pin_outlined,
          'Placing Anchor…',
          Colors.blue
        ),
      GeospatialStatus.anchorPlaced => (
          Icons.place,
          'Anchor placed: ${state.placedAnchor?.poiName ?? ''}',
          Colors.teal
        ),
      GeospatialStatus.error => (
          Icons.warning_amber_rounded,
          state.errorMessage ?? 'Unknown error',
          Colors.red
        ),
    };

    final isSpinning = state.status == GeospatialStatus.loading ||
        state.status == GeospatialStatus.checkingVps ||
        state.status == GeospatialStatus.placingAnchor;

    return Positioned(
      top: MediaQuery.of(context).padding.top + 12,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: Card(
          color: Colors.black.withOpacity(0.65),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label,
                      style: TextStyle(
                          color: color,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
                if (isSpinning)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
