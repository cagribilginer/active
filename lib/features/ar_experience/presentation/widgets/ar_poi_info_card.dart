// lib/features/ar_experience/presentation/widgets/ar_poi_info_card.dart
//
// Slide-up overlay card that appears when the user taps an AR beacon.
// Displayed as a Positioned widget in the AR screen's Stack.

import 'package:flutter/material.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';

class ArPoiInfoCard extends StatelessWidget {
  const ArPoiInfoCard({
    super.key,
    required this.details,
    required this.isLoading,
    required this.onClose,
  });

  final PlaceDetails? details;
  final bool          isLoading;
  final VoidCallback  onClose;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 80), // above input bar
        child: Material(
          elevation: 12,
          borderRadius: BorderRadius.circular(20),
          color: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: const Color(0xF2121212), // near-black, 95% opaque
              border: Border.all(color: Colors.white12),
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
            child: isLoading
                ? const _LoadingBody()
                : _CardBody(details: details, onClose: onClose),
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
  const _CardBody({required this.details, required this.onClose});

  final PlaceDetails? details;
  final VoidCallback  onClose;

  @override
  Widget build(BuildContext context) {
    final d = details ?? PlaceDetails.mutluFallback;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Icon column ────────────────────────────────────────────────────
        Container(
          width: 44,
          height: 44,
          margin: const EdgeInsets.only(top: 2, right: 14),
          decoration: BoxDecoration(
            color: const Color(0xFF26D07C).withValues(alpha:0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF26D07C), width: 1.2),
          ),
          child: const Icon(Icons.storefront_rounded,
              color: Color(0xFF26D07C), size: 22),
        ),

        // ── Text column ────────────────────────────────────────────────────
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Name
              Text(
                d.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),

              // Rating row
              if (d.rating != null) ...[
                Row(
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
                        '(${d.userRatingsTotal})',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha:0.5),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
              ],

              // Category + open status row
              Row(
                children: [
                  _Chip(label: d.categoryLabel),
                  if (d.isOpen != null) ...[
                    const SizedBox(width: 6),
                    _Chip(
                      label: d.isOpen! ? 'Açık' : 'Kapalı',
                      color: d.isOpen!
                          ? const Color(0xFF26D07C)
                          : const Color(0xFFFF3B30),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),

        // ── Close button ───────────────────────────────────────────────────
        IconButton(
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          splashRadius: 18,
        ),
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
        final half   = !filled && i < rating;
        return Icon(
          filled ? Icons.star_rounded
                 : half ? Icons.star_half_rounded
                        : Icons.star_outline_rounded,
          color: const Color(0xFFFFCC00),
          size: 15,
        );
      }),
    );
  }
}

// ── Category chip ─────────────────────────────────────────────────────────────

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.color});
  final String label;
  final Color?  color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? Colors.white60;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fg.withValues(alpha:0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha:0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}
