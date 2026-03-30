import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';

// ── State ─────────────────────────────────────────────────────────────────────

enum GeospatialStatus {
  /// AR session just started — no confidence data yet.
  initialising,

  /// GPS accuracy is below the confidence gate threshold.
  /// Nodes are being held back until accuracy improves.
  waitingForAccuracy,

  /// Confidence gate passed — nodes have been / are being placed.
  ready,

  /// User tapped a sphere node.
  nodeTapped,
}

@immutable
class GeospatialState extends Equatable {
  const GeospatialState({
    this.status = GeospatialStatus.initialising,
    this.placedAnchor,
    this.placedAnchors = const [],
    this.tappedNodeId,
    this.confidence = GeospatialConfidence.none,
    this.horizontalAccuracy,
  });

  final GeospatialStatus     status;
  final ArAnchorEntity?      placedAnchor;
  final List<ArAnchorEntity> placedAnchors;
  final String?              tappedNodeId;

  /// Current geospatial confidence level from the native AR session.
  final GeospatialConfidence confidence;

  /// Latest horizontal accuracy in metres (null until first native poll).
  final double? horizontalAccuracy;

  GeospatialState copyWith({
    GeospatialStatus?     status,
    ArAnchorEntity?       placedAnchor,
    List<ArAnchorEntity>? placedAnchors,
    String?               tappedNodeId,
    GeospatialConfidence? confidence,
    double?               horizontalAccuracy,
  }) => GeospatialState(
    status:             status             ?? this.status,
    placedAnchor:       placedAnchor       ?? this.placedAnchor,
    placedAnchors:      placedAnchors      ?? this.placedAnchors,
    tappedNodeId:       tappedNodeId       ?? this.tappedNodeId,
    confidence:         confidence         ?? this.confidence,
    horizontalAccuracy: horizontalAccuracy ?? this.horizontalAccuracy,
  );

  @override
  List<Object?> get props => [
    status, placedAnchor, placedAnchors,
    tappedNodeId, confidence, horizontalAccuracy,
  ];
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class GeospatialNotifier extends StateNotifier<GeospatialState> {
  GeospatialNotifier() : super(const GeospatialState());

  void onSessionInitialising() {
    state = state.copyWith(status: GeospatialStatus.initialising);
  }

  /// Called when the confidence gate is blocking (accuracy > 15 m).
  void setWaitingForAccuracy(double hAcc) {
    state = state.copyWith(
      status:             GeospatialStatus.waitingForAccuracy,
      confidence:         GeospatialConfidenceX.fromAccuracy(hAcc),
      horizontalAccuracy: hAcc,
    );
  }

  /// Called when confidence gate opens — nodes can now be placed.
  void setConfidenceReady({
    required GeospatialConfidence confidence,
    required double horizontalAccuracy,
  }) {
    state = state.copyWith(
      status:             GeospatialStatus.ready,
      confidence:         confidence,
      horizontalAccuracy: horizontalAccuracy,
    );
  }

  void setReady() {
    state = state.copyWith(status: GeospatialStatus.ready);
  }

  void setAnchors(List<ArAnchorEntity> anchors) {
    state = state.copyWith(
      status:        GeospatialStatus.ready,
      placedAnchors: anchors,
      placedAnchor:  anchors.isNotEmpty ? anchors.first : null,
    );
  }

  Future<void> placeAnchor({
    required double latitude,
    required double longitude,
    required double altitude,
    double  heading              = 0.0,
    String? label,
    String? poiId,
    String? description,
    double  altitudeAboveTerrain = 0.0,
  }) async {
    final anchor = ArAnchorEntity(
      id:          poiId ?? DateTime.now().millisecondsSinceEpoch.toString(),
      poiId:       poiId ?? 'manual_anchor',
      poiName:     label ?? 'Manual Anchor',
      latitude:    latitude,
      longitude:   longitude,
      altitude:    altitude,
      description: description,
      metadata: {
        'altitudeAboveTerrain': altitudeAboveTerrain,
        'heading':              heading,
      },
      createdAt: DateTime.now(),
    );

    final updated = [...state.placedAnchors, anchor];
    state = state.copyWith(
      status:        GeospatialStatus.ready,
      placedAnchor:  anchor,
      placedAnchors: updated,
    );
  }

  void markNodeTapped(String nodeId) {
    state = state.copyWith(
      status:      GeospatialStatus.nodeTapped,
      tappedNodeId: nodeId,
    );
  }

  void removeAnchor(String anchorId) {
    final updated = state.placedAnchors.where((a) => a.id != anchorId).toList();
    state = state.copyWith(placedAnchors: updated);
  }

  void reset() {
    state = const GeospatialState();
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────

final geospatialProvider =
    StateNotifierProvider<GeospatialNotifier, GeospatialState>((ref) {
      return GeospatialNotifier();
    });
