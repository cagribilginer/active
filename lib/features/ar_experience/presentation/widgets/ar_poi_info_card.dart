// lib/features/ar_experience/presentation/widgets/ar_poi_info_card.dart
//
// Slide-up overlay card that appears when the user taps an AR beacon.
// Styled after the dark, semi-transparent "Sagrada Família" info card:
//   • Bold centred POI name header
//   • Icon + label rows (status / hours / rating / type)
//   • Thin pill at the bottom for crowd level and path recommendation

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:active/features/ar_experience/data/models/opening_status.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';

class ArPoiInfoCard extends StatefulWidget {
  const ArPoiInfoCard({
    super.key,
    required this.details,
    required this.isLoading,
    required this.isVisible,
    required this.onClose,
    this.onSwipeDismiss,
    this.onAskAI,
  });

  final PlaceDetails? details;
  final bool isLoading;
  final bool isVisible;
  final VoidCallback onClose;
  final ValueChanged<double>? onSwipeDismiss;

  /// Tapped when the user hits the "Ask AI" affordance on the Type row.
  /// When null, the button is hidden.
  final VoidCallback? onAskAI;

  @override
  State<ArPoiInfoCard> createState() => _ArPoiInfoCardState();
}

class _ArPoiInfoCardState extends State<ArPoiInfoCard> {
  static const double _swipeDismissThreshold = 110;
  static const double _swipeDismissVelocity = 900;

  PlaceDetails? _lastKnownDetails;
  double _dragOffsetY = 0;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    _lastKnownDetails = widget.details;
  }

  @override
  void didUpdateWidget(covariant ArPoiInfoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.details != null) {
      _lastKnownDetails = widget.details;
    }
    if (!oldWidget.isVisible && widget.isVisible) {
      _dragOffsetY = 0;
      _isDismissing = false;
    }
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    if (_isDismissing) return;
    setState(() {
      _dragOffsetY += details.delta.dy;
    });
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    if (_isDismissing) return;

    final velocity = details.primaryVelocity ?? 0;
    final shouldDismiss =
        _dragOffsetY.abs() >= _swipeDismissThreshold ||
        velocity.abs() >= _swipeDismissVelocity;

    if (shouldDismiss) {
      final direction = _dragOffsetY == 0
          ? (velocity >= 0 ? 1.0 : -1.0)
          : _dragOffsetY.sign;
      _isDismissing = true;
      _dragOffsetY = 0;
      widget.onSwipeDismiss?.call(direction);
      widget.onClose();
      return;
    }

    setState(() {
      _dragOffsetY = 0;
    });
  }

  void _handleVerticalDragCancel() {
    if (_isDismissing || _dragOffsetY == 0) return;
    setState(() {
      _dragOffsetY = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final detailsForDisplay = widget.details ?? _lastKnownDetails;
    final fadeFactor = (_dragOffsetY.abs() / _swipeDismissThreshold).clamp(
      0,
      1,
    );

    return SafeArea(
      bottom: false,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: _handleVerticalDragUpdate,
        onVerticalDragEnd: _handleVerticalDragEnd,
        onVerticalDragCancel: _handleVerticalDragCancel,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _dragOffsetY, 0),
          child: Opacity(
            opacity: 1 - (fadeFactor * 0.22),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      color: Colors.black.withValues(alpha: 0.58),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 14, 16, 16),
                    child: widget.isLoading
                        ? const _LoadingBody()
                        : _CardBody(
                            details: detailsForDisplay,
                            onClose: widget.onClose,
                            onAskAI: widget.onAskAI,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Loading skeleton ──────────────────────────────────────────────────────────

class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 72,
      child: Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
      ),
    );
  }
}

// ── Populated card ────────────────────────────────────────────────────────────

class _CardBody extends StatelessWidget {
  const _CardBody({
    required this.details,
    required this.onClose,
    this.onAskAI,
  });

  final PlaceDetails? details;
  final VoidCallback onClose;
  final VoidCallback? onAskAI;

  @override
  Widget build(BuildContext context) {
    final d = details ?? const PlaceDetails(name: 'Unknown Place');

    final crowdLevel = d.crowdLevel;
    final recommendedPath = d.recommendedPath;
    final showBottomPill = crowdLevel != null || recommendedPath != null;

    // Derive smart opening status from weekday text (falls back to isOpen bool).
    final eval = OpeningStatusHelper.evaluate(
      weekdayText: d.openingWeekdayText,
      openNow: d.isOpen,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Close button row ───────────────────────────────────────────────
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: onClose,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Icon(
                Icons.close_rounded,
                color: Colors.white.withValues(alpha: 0.5),
                size: 20,
              ),
            ),
          ),
        ),

        // ── POI name header ────────────────────────────────────────────────
        Text(
          d.name.toUpperCase(),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            height: 1.15,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),

        const SizedBox(height: 4),

        // ── Status row ─────────────────────────────────────────────────────
        _InfoRow(
          icon: Icons.schedule_outlined,
          label: 'Status',
          child: eval.status == OpeningStatus.unknown
              ? const Text(
                  '—',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                )
              : _ArStatusBadge(eval: eval),
        ),

        // ── Hours row (today's opening range) ──────────────────────────────
        if (eval.todayHours != null) ...[
          const SizedBox(height: 8),
          _InfoRow(
            icon: Icons.access_time_outlined,
            label: 'Hours',
            child: Text(
              eval.todayHours!,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ),
        ],

        const SizedBox(height: 8),

        // ── Rating row ─────────────────────────────────────────────────────
        if (d.rating != null)
          _InfoRow(
            icon: Icons.star_outline_rounded,
            label: 'Rating',
            child: Row(
              children: [
                _StarRow(rating: d.rating!),
                const SizedBox(width: 6),
                Text(
                  d.rating!.toStringAsFixed(1),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (d.userRatingsTotal != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    '(${_formatCount(d.userRatingsTotal!)})',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),

        if (d.rating != null) const SizedBox(height: 8),

        // ── Type row (with optional "Ask AI" trailing button) ──────────────
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(
              Icons.checkroom_outlined,
              color: Colors.white70,
              size: 16,
            ),
            const SizedBox(width: 8),
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white,
                  height: 1.3,
                ),
                children: [
                  TextSpan(
                    text: 'Type: ',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                d.categoryLabel,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Spacer(),
            if (onAskAI != null) _AskAIButton(onTap: onAskAI!),
          ],
        ),

        // ── Bottom crowd / path pill ───────────────────────────────────────
        if (showBottomPill) ...[
          const SizedBox(height: 14),
          _CrowdPill(crowdLevel: crowdLevel, recommendedPath: recommendedPath),
        ],
      ],
    );
  }

  static String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(0)}K';
    return n.toString();
  }
}

// ── AR status badge ───────────────────────────────────────────────────────────

/// Coloured inline status label styled for the dark AR overlay card.
class _ArStatusBadge extends StatelessWidget {
  const _ArStatusBadge({required this.eval});
  final OpeningEval eval;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: eval.status.arColor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: eval.status.arColor.withValues(alpha: 0.55),
          width: 0.8,
        ),
      ),
      child: Text(
        eval.status.label,
        style: TextStyle(
          color: eval.status.arColor,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

// ── Info row (icon + bold label + content) ────────────────────────────────────

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, color: Colors.white70, size: 16),
        const SizedBox(width: 8),
        RichText(
          text: TextSpan(
            style: const TextStyle(
              fontSize: 13,
              color: Colors.white,
              height: 1.3,
            ),
            children: [
              TextSpan(
                text: '$label: ',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(width: 2),
        Flexible(child: child),
      ],
    );
  }
}

// ── Star row ──────────────────────────────────────────────────────────────────

class _StarRow extends StatelessWidget {
  const _StarRow({required this.rating});
  final double rating;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final filled = i < rating.floor();
        final half = !filled && i < rating;
        return Icon(
          filled
              ? Icons.star_rounded
              : half
              ? Icons.star_half_rounded
              : Icons.star_outline_rounded,
          color: const Color(0xFFFFCC00),
          size: 14,
        );
      }),
    );
  }
}

// ── "Ask AI" trailing button (Type row) ───────────────────────────────────────

/// Compact glassmorphic chip used on the Type row to launch a contextual
/// chat session about the focussed POI.
class _AskAIButton extends StatelessWidget {
  const _AskAIButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 16,
              color: Colors.white,
            ),
            SizedBox(width: 6),
            Text(
              'Ask AI',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Bottom crowd + path pill ──────────────────────────────────────────────────

class _CrowdPill extends StatelessWidget {
  const _CrowdPill({this.crowdLevel, this.recommendedPath});

  final String? crowdLevel;
  final String? recommendedPath;

  static Color _crowdColor(String level) {
    switch (level.toLowerCase()) {
      case 'low':
        return const Color(0xFF4ADE80);
      case 'moderate':
        return const Color(0xFFFBBF24);
      case 'high':
        return const Color(0xFFFF5F5F);
      default:
        return Colors.white70;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(50),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        runSpacing: 4,
        children: [
          if (crowdLevel != null) ...[
            const Text(
              'Estimated crowd: ',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              crowdLevel!,
              style: TextStyle(
                color: _crowdColor(crowdLevel!),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (crowdLevel != null && recommendedPath != null)
            Text(
              ' | ',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.35),
                fontSize: 12,
              ),
            ),
          if (recommendedPath != null) ...[
            const Text(
              'Recommended path: ',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              recommendedPath!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
