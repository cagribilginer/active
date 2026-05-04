import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/companion/domain/entities/map_pin_entity.dart';
import 'package:active/features/main_companion/presentation/controllers/suggested_places_provider.dart';
import 'package:active/features/navigation/domain/map_pin_extensions.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';
import 'package:active/features/navigation/presentation/controllers/start_route_action.dart';

/// Horizontal strip of AI-suggested places shown on the main AR screen.
///
/// Auto-hides when a navigation route is active or when the user dismisses it.
/// Tapping a chip with valid coordinates starts navigation via [startRouteToPoi].
class SuggestedPlacesStrip extends ConsumerWidget {
  const SuggestedPlacesStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pins = ref.watch(suggestedPlacesProvider);
    final dismissed = ref.watch(suggestedPlacesDismissedProvider);
    final routeActive =
        ref.watch(activeRouteProvider)?.polylinePoints.isNotEmpty ?? false;

    final isVisible = pins.isNotEmpty && !dismissed && !routeActive;

    return IgnorePointer(
      ignoring: !isVisible,
      child: AnimatedSlide(
        offset: isVisible ? Offset.zero : const Offset(0, 1),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: isVisible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.only(
                left: 12,
                right: 6,
                top: 10,
                bottom: 10,
              ),
              decoration: BoxDecoration(
                color: NeoColors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: NeoColors.black, width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(4, 4),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: NeoColors.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Suggestions',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: NeoColors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () {
                          ref
                              .read(suggestedPlacesDismissedProvider.notifier)
                              .state = true;
                        },
                        behavior: HitTestBehavior.opaque,
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: NeoColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: pins
                          .take(5)
                          .map(
                            (pin) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _SuggestionChip(pin: pin),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuggestionChip extends ConsumerStatefulWidget {
  const _SuggestionChip({required this.pin});
  final MapPinEntity pin;

  @override
  ConsumerState<_SuggestionChip> createState() => _SuggestionChipState();
}

class _SuggestionChipState extends ConsumerState<_SuggestionChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final hasCoords = widget.pin.hasCoordinates;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        _onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: NeoColors.limeYellow,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: NeoColors.black, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: NeoColors.black,
              offset: _pressed ? const Offset(1, 1) : const Offset(2, 2),
              blurRadius: 0,
            ),
          ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1, 1, 0)
            : Matrix4.identity(),
        child: Opacity(
          opacity: hasCoords ? 1.0 : 0.6,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.place_rounded, size: 14, color: NeoColors.black),
              const SizedBox(width: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  widget.pin.label,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (hasCoords) ...[
                const SizedBox(width: 4),
                const Icon(
                  Icons.navigation_rounded,
                  size: 12,
                  color: NeoColors.black,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _onTap() {
    final arPoi = widget.pin.toArPoi();
    if (arPoi != null) {
      startRouteToPoi(ref, arPoi);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location not available for this place'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }
}
