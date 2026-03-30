// lib/features/ar_experience/presentation/widgets/ar_status_overlay.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/presentation/controllers/geospatial_provider.dart';

/// Status card shown at the top of the AR view.
///
/// States:
///   • Initialising       — spinner, grey
///   • waitingForAccuracy — warning icon, amber + live accuracy value
///   • ready              — check icon, green + confidence level
///   • nodeTapped         — touch icon, teal + node ID
class ArStatusOverlay extends ConsumerWidget {
  const ArStatusOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(geospatialProvider);

    final (IconData icon, String label, Color color, bool spinning) =
        switch (state.status) {
      GeospatialStatus.initialising => (
        Icons.hourglass_empty,
        'Initialising AR…',
        Colors.grey,
        true,
      ),
      GeospatialStatus.waitingForAccuracy => (
        Icons.gps_not_fixed,
        _waitingLabel(state.horizontalAccuracy),
        Colors.amber.shade700,
        false,
      ),
      GeospatialStatus.ready => (
        Icons.gps_fixed,
        _readyLabel(state.confidence, state.horizontalAccuracy),
        Colors.green,
        false,
      ),
      GeospatialStatus.nodeTapped => (
        Icons.touch_app,
        'Tapped: ${state.tappedNodeId ?? ''}',
        Colors.teal,
        false,
      ),
    };

    return Positioned(
      top:   MediaQuery.of(context).padding.top + 12,
      left:  16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: Card(
          color: Colors.black.withOpacity(0.70),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                // Spinning indicator or static icon
                if (spinning)
                  SizedBox(
                    width:  18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: color,
                    ),
                  )
                else
                  Icon(icon, color: color, size: 18),

                const SizedBox(width: 10),

                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color:      color,
                      fontSize:   13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),

                // Confidence badge (shown in ready state)
                if (state.status == GeospatialStatus.ready)
                  _ConfidenceBadge(confidence: state.confidence),

                // Accuracy value when waiting
                if (state.status == GeospatialStatus.waitingForAccuracy &&
                    state.horizontalAccuracy != null)
                  _AccuracyBadge(
                    accuracy: state.horizontalAccuracy!,
                    color: Colors.amber.shade700,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _waitingLabel(double? hAcc) {
    if (hAcc == null || hAcc.isInfinite) {
      return 'Waiting for GPS…';
    }
    return 'Acquiring accuracy (±${hAcc.toStringAsFixed(0)} m)';
  }

  String _readyLabel(GeospatialConfidence confidence, double? hAcc) {
    final confLabel = confidence.label;
    if (hAcc != null && !hAcc.isInfinite) {
      return '$confLabel confidence  ±${hAcc.toStringAsFixed(0)} m';
    }
    return '$confLabel confidence';
  }
}

// ── Confidence badge ──────────────────────────────────────────────────────────

class _ConfidenceBadge extends StatelessWidget {
  const _ConfidenceBadge({required this.confidence});
  final GeospatialConfidence confidence;

  @override
  Widget build(BuildContext context) {
    final color = switch (confidence) {
      GeospatialConfidence.high   => Colors.green,
      GeospatialConfidence.medium => Colors.lightGreen,
      GeospatialConfidence.low    => Colors.orange,
      GeospatialConfidence.none   => Colors.grey,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color:        color.withOpacity(0.20),
        borderRadius: BorderRadius.circular(8),
        border:       Border.all(color: color.withOpacity(0.60)),
      ),
      child: Text(
        confidence.label,
        style: TextStyle(
          color:      color,
          fontSize:   11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ── Accuracy badge ────────────────────────────────────────────────────────────

class _AccuracyBadge extends StatelessWidget {
  const _AccuracyBadge({required this.accuracy, required this.color});
  final double accuracy;
  final Color  color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color:        color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(8),
        border:       Border.all(color: color.withOpacity(0.50)),
      ),
      child: Text(
        '±${accuracy.toStringAsFixed(0)} m',
        style: TextStyle(
          color:      color,
          fontSize:   11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
