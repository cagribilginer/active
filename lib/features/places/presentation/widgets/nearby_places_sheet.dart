import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/ar_experience/data/models/opening_status.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/ar_experience/presentation/controllers/active_pois_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/poi_category_filter_provider.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/main_companion/presentation/pages/main_companion_chat_page.dart';
import 'package:active/features/navigation/presentation/controllers/start_route_action.dart';
import 'package:active/features/places/domain/place_category.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';

/// Modal bottom sheet that lists every POI discovered within the Places
/// fetch radius (~500 m), hosting the global category filter chips at the
/// top.
///
/// Reads from [filteredDiscoveredPoisProvider] so the list shows the full
/// walkable set (vs. the smaller AR-anchored subset rendered in the camera
/// view). The chip row mutates [poiCategoryFilterProvider], which is the
/// single source of truth driving both this list and
/// [ArSessionService.applyCategoryFilter] — so toggling a chip updates the
/// list and the AR anchors in lockstep.
///
/// Tapping a tile synthesises an AR node tap via
/// [ArSessionService.simulateNodeTap], which reuses the same pipeline the 3D
/// sphere goes through (so the ArPoiInfoCard animation works uniformly).
class NearbyPlacesSheet extends ConsumerWidget {
  const NearbyPlacesSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const NearbyPlacesSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pois = ref.watch(filteredDiscoveredPoisProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: NeoColors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border.all(
              color: NeoColors.black,
              width: NeoDimensions.borderWidth,
            ),
            boxShadow: [NeoShadows.hard],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DragHandle(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Text('Nearby Places', style: NeoTextStyles.titleMd),
                    const Spacer(),
                    Text(
                      '${pois.length}',
                      style: NeoTextStyles.bodySm.copyWith(
                        color: NeoColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const _CategoryChipRow(),
              const Divider(height: 1, color: NeoColors.black),
              Expanded(
                child: pois.isEmpty
                    ? const _EmptyState()
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: pois.length,
                        separatorBuilder: (_, __) => const Divider(
                          indent: 72,
                          endIndent: 16,
                          color: Color(0x220D0D0D),
                        ),
                        itemBuilder: (context, i) => _PoiTile(poi: pois[i]),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Horizontally scrollable row of category filter chips hosted at the top
/// of [NearbyPlacesSheet].
///
/// Binds directly to [poiCategoryFilterProvider], so tapping a chip updates
/// both the list below and the AR anchor set in the camera view in lockstep
/// (global filtering). A trailing "Show all" chip surfaces when at least one
/// pillar is hidden so the user can quickly reset the filter.
class _CategoryChipRow extends ConsumerWidget {
  const _CategoryChipRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(poiCategoryFilterProvider);
    final notifier = ref.read(poiCategoryFilterProvider.notifier);
    final allOn = active.length >= PlaceCategory.pillars.length;

    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        itemCount: PlaceCategory.pillars.length + (allOn ? 0 : 1),
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          if (i == PlaceCategory.pillars.length) {
            return _NeoCategoryButton(
              iconData: Icons.refresh_rounded,
              label: 'Show all',
              backgroundColor: NeoColors.limeYellow,
              borderColor: NeoColors.black,
              iconColor: NeoColors.black,
              textColor: NeoColors.black,
              onTap: notifier.enableAll,
            );
          }
          final category = PlaceCategory.pillars[i];
          final enabled = active.contains(category);
          return _NeoCategoryButton(
            iconData: category.icon,
            label: category.label,
            backgroundColor: enabled
                ? category.color.withValues(alpha: 0.12)
                : NeoColors.white,
            borderColor: enabled
                ? category.color.withValues(alpha: 0.55)
                : category.color.withValues(alpha: 0.25),
            iconColor: category.color,
            textColor: enabled ? category.color : NeoColors.textSecondary,
            onTap: () => notifier.toggle(category),
          );
        },
      ),
    );
  }
}

class _NeoCategoryButton extends StatelessWidget {
  const _NeoCategoryButton({
    required this.iconData,
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.iconColor,
    required this.textColor,
    required this.onTap,
  });

  final IconData iconData;
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: borderColor,
              width: NeoDimensions.borderWidth,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(iconData, size: 17, color: iconColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: NeoTextStyles.bodySm.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DragHandle extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: NeoColors.black.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _PoiTile extends ConsumerWidget {
  const _PoiTile({required this.poi});

  final ArPoi poi;

  static String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(0)}K';
    return n.toString();
  }

  void _showGuestWarning(BuildContext context) {
    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => Positioned(
        top: MediaQuery.of(ctx).padding.top + 16,
        left: 24,
        right: 24,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: NeoColors.black,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: NeoColors.limeYellow, width: 1.5),
            ),
            child: Text(
              'Please log in to use this feature.',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: NeoColors.white,
                letterSpacing: 0.1,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    Future.delayed(const Duration(seconds: 4), entry.remove);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = poi.category;
    final eval = poi.openingEval;

    final distLabel = poi.distanceKm != null
        ? '${(poi.distanceKm! * 1000).round()} m away'
        : null;

    // Keep distance on one row and render hours on its own row so longer
    // opening ranges do not collide with distance text.
    final hoursLabel = eval.todayHours;

    final rating = poi.rating;
    final reviewCount = poi.userRatingsTotal;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: _CategoryAvatar(category: category, dim: eval.shouldDim),
      title: Text(
        poi.name,
        style: NeoTextStyles.bodyMd.copyWith(
          fontWeight: FontWeight.w600,
          color: eval.shouldDim ? NeoColors.textHint : NeoColors.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (distLabel != null)
            Text(
              distLabel,
              style: NeoTextStyles.bodySm.copyWith(
                color: NeoColors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          if (hoursLabel != null) ...[
            const SizedBox(height: 2),
            Text(
              hoursLabel,
              style: NeoTextStyles.bodySm.copyWith(
                color: NeoColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (rating != null) ...[
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 13,
                  color: Color(0xFFFFCC00),
                ),
                const SizedBox(width: 3),
                Text(
                  rating.toStringAsFixed(1),
                  style: NeoTextStyles.bodySm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: NeoColors.textPrimary,
                  ),
                ),
                if (reviewCount != null) ...[
                  const SizedBox(width: 3),
                  Text(
                    '(${_formatCount(reviewCount)})',
                    style: NeoTextStyles.bodySm.copyWith(
                      color: NeoColors.textHint,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (eval.status != OpeningStatus.unknown) ...[
            PoiStatusChip(eval: eval),
            const SizedBox(width: 8),
          ],
          FilledButton(
            onPressed: () {
              if (ref.read(isGuestProvider)) {
                _showGuestWarning(context);
                return;
              }
              Navigator.of(context).pop();
              final initialPlace = PlaceDetails(
                name: poi.name,
                types: poi.types,
                placeId: poi.placeId,
                rating: poi.rating,
                userRatingsTotal: poi.userRatingsTotal,
              );
              ref.read(hasUnreadResponseProvider.notifier).state = false;
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      MainCompanionChatPage(initialPlace: initialPlace),
                ),
              );
            },
            child: const Icon(
              Icons.chat_bubble_outline,
              size: 16,
              color: NeoColors.black,
            ),
            style: TextButton.styleFrom(
              backgroundColor: NeoColors.white,
              foregroundColor: NeoColors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(
                  color: NeoColors.black,
                  width: NeoDimensions.borderWidth,
                ),
              ),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () {
              if (ref.read(isGuestProvider)) {
                _showGuestWarning(context);
                return;
              }
              // Kick off the route action FIRST so its synchronous
              // ref.read(...) calls (status / activeRoute / safety toggle)
              // run while this sheet's WidgetRef is still mounted, then
              // dismiss. Without this ordering the ref can be invalidated
              // by pop() before startRouteToPoi grabs its notifiers — the
              // future then runs but never publishes into Riverpod.
              startRouteToPoi(ref, poi);
              Navigator.of(context).pop();
            },
            child: const Icon(
              Icons.navigation_rounded,
              size: 16,
              color: NeoColors.black,
            ),
            style: TextButton.styleFrom(
              backgroundColor: NeoColors.limeYellow,
              foregroundColor: NeoColors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(
                  color: NeoColors.black,
                  width: NeoDimensions.borderWidth,
                ),
              ),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryAvatar extends StatelessWidget {
  const _CategoryAvatar({required this.category, this.dim = false});

  final PlaceCategory category;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: dim ? 0.38 : 1.0,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: dim ? NeoColors.textHint : category.color,
          shape: BoxShape.circle,
          border: Border.all(
            color: NeoColors.black,
            width: NeoDimensions.borderWidth,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(category.icon, color: NeoColors.black, size: 22),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.explore_outlined, color: NeoColors.textHint, size: 48),
            const SizedBox(height: 12),
            Text(
              'No active POIs nearby.',
              style: NeoTextStyles.bodyMd.copyWith(
                color: NeoColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Walk outside and wait for the AR session to acquire GPS, or '
              're-enable a category in the chips above.',
              style: NeoTextStyles.bodySm.copyWith(
                color: NeoColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
