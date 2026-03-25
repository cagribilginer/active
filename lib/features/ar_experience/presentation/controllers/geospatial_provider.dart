// lib/features/ar_experience/presentation/controllers/geospatial_provider.dart
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/vps_availability_result.dart';
import 'package:active/features/ar_experience/domain/usecases/check_geospatial_support_usecase.dart';
import 'package:active/features/ar_experience/domain/usecases/check_vps_availability_usecase.dart'
    as vps_uc;
import 'package:active/features/ar_experience/domain/usecases/place_geospatial_anchor_usecase.dart'
    as anchor_uc;

// ── State ────────────────────────────────────────────────────────────────────

enum GeospatialStatus {
  initial,
  loading,
  sessionReady,
  geospatialNotSupported,
  checkingVps,
  vpsAvailable,
  vpsUnavailable,
  placingAnchor,
  anchorPlaced,
  error,
}

@immutable
class GeospatialState extends Equatable {
  const GeospatialState({
    this.status             = GeospatialStatus.initial,
    this.vpsResult,
    this.placedAnchor,
    this.placedAnchors      = const [],
    this.errorMessage,
  });

  final GeospatialStatus        status;
  final VpsAvailabilityResult?  vpsResult;
  final ArAnchorEntity?         placedAnchor;
  final List<ArAnchorEntity>    placedAnchors;
  final String?                 errorMessage;

  GeospatialState copyWith({
    GeospatialStatus?       status,
    VpsAvailabilityResult?  vpsResult,
    ArAnchorEntity?         placedAnchor,
    List<ArAnchorEntity>?   placedAnchors,
    String?                 errorMessage,
  }) =>
      GeospatialState(
        status:        status        ?? this.status,
        vpsResult:     vpsResult     ?? this.vpsResult,
        placedAnchor:  placedAnchor  ?? this.placedAnchor,
        placedAnchors: placedAnchors ?? this.placedAnchors,
        errorMessage:  errorMessage  ?? this.errorMessage,
      );

  @override
  List<Object?> get props =>
      [status, vpsResult, placedAnchor, placedAnchors, errorMessage];
}

// ── Notifier ─────────────────────────────────────────────────────────────────

class GeospatialNotifier extends StateNotifier<GeospatialState> {
  GeospatialNotifier(
    this._checkSupport,
    this._checkVps,
    this._placeAnchor,
  ) : super(const GeospatialState());

  final CheckGeospatialSupportUsecase    _checkSupport;
  final vps_uc.CheckVpsAvailabilityUsecase _checkVps;
  final anchor_uc.PlaceGeospatialAnchorUsecase _placeAnchor;

  // ── Session ready ──────────────────────────────────────────────
  void onSessionReady() {
    state = state.copyWith(status: GeospatialStatus.sessionReady);
    checkGeospatialSupport();
  }

  // ── Geospatial support check ───────────────────────────────────
  Future<void> checkGeospatialSupport() async {
    state = state.copyWith(status: GeospatialStatus.loading);
    final result = await _checkSupport();
    result.fold(
      (failure) => state = state.copyWith(
          status: GeospatialStatus.error,
          errorMessage: failure.message),
      (supported) => state = state.copyWith(
          status: supported
              ? GeospatialStatus.sessionReady
              : GeospatialStatus.geospatialNotSupported),
    );
  }

  // ── VPS availability check ─────────────────────────────────────
  /// [checkingOnly] = true → only update status to checkingVps without
  /// making the actual network call (used for immediate UI feedback).
  Future<void> checkVpsAvailability({
    required double latitude,
    required double longitude,
    bool checkingOnly = false,
  }) async {
    state = state.copyWith(status: GeospatialStatus.checkingVps);
    if (checkingOnly) return;
    final result = await _checkVps(
        vps_uc.Params(latitude: latitude, longitude: longitude));
    result.fold(
      (failure) => state = state.copyWith(
          status: GeospatialStatus.error,
          errorMessage: failure.message),
      (vpsResult) => state = state.copyWith(
          vpsResult: vpsResult,
          status: vpsResult.isAvailable
              ? GeospatialStatus.vpsAvailable
              : GeospatialStatus.vpsUnavailable),
    );
  }

  // ── Set error ──────────────────────────────────────────────────
  void setError(String message) {
    state = state.copyWith(
      status: GeospatialStatus.error,
      errorMessage: message,
    );
  }

  // ── Place anchor ───────────────────────────────────────────────
  Future<void> placeAnchor({
    required double latitude,
    required double longitude,
    required double altitude,
    double heading = 0.0,
    String? label,
  }) async {
    state = state.copyWith(status: GeospatialStatus.placingAnchor);
    final result = await _placeAnchor(anchor_uc.Params(
      latitude:  latitude,
      longitude: longitude,
      altitude:  altitude,
      heading:   heading,
      label:     label,
    ));
    result.fold(
      (failure) => state = state.copyWith(
          status: GeospatialStatus.error,
          errorMessage: failure.message),
      (anchor) {
        final updated = [...state.placedAnchors, anchor];
        state = state.copyWith(
          status:        GeospatialStatus.anchorPlaced,
          placedAnchor:  anchor,
          placedAnchors: updated,
        );
      },
    );
  }

  // ── Remove anchor ──────────────────────────────────────────────
  void removeAnchor(String anchorId) {
    final updated =
        state.placedAnchors.where((a) => a.id != anchorId).toList();
    state = state.copyWith(placedAnchors: updated);
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────

final geospatialProvider =
    StateNotifierProvider<GeospatialNotifier, GeospatialState>((ref) {
  return GeospatialNotifier(
    getIt<CheckGeospatialSupportUsecase>(),
    getIt<vps_uc.CheckVpsAvailabilityUsecase>(),
    getIt<anchor_uc.PlaceGeospatialAnchorUsecase>(),
  );
});
