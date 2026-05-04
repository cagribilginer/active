import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/ar_experience/data/models/opening_status.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/ar_experience/presentation/controllers/active_pois_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/poi_category_filter_provider.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/main_companion/presentation/pages/main_companion_chat_page.dart';
import 'package:active/features/navigation/presentation/controllers/start_route_action.dart';
import 'package:active/features/places/domain/place_category.dart';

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
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DragHandle(),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Text(
                      'Nearby Places',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    Text(
                      '${pois.length}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.grey,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ),
              const _CategoryChipRow(),
              const Divider(height: 1),
              Expanded(
                child: pois.isEmpty
                    ? const _EmptyState()
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: pois.length,
                        separatorBuilder: (_, __) =>
                            const Divider(indent: 72, endIndent: 16),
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
            return ActionChip(
              avatar: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Show all'),
              onPressed: notifier.enableAll,
            );
          }
          final category = PlaceCategory.pillars[i];
          final enabled = active.contains(category);
          return FilterChip(
            selected: enabled,
            onSelected: (_) => notifier.toggle(category),
            avatar: Icon(
              category.icon,
              size: 18,
              color: enabled ? Colors.white : category.color,
            ),
            label: Text(category.label),
            labelStyle: TextStyle(
              color: enabled ? Colors.white : null,
              fontWeight: FontWeight.w600,
            ),
            selectedColor: category.color,
            checkmarkColor: Colors.white,
            showCheckmark: false,
            backgroundColor: category.color.withValues(alpha: 0.08),
            side: BorderSide(
              color: enabled ? category.color : category.color.withValues(alpha: 0.3),
            ),
          );
        },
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
          color: Colors.grey.shade400,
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = poi.category;
    final eval      = poi.openingEval;

    final distLabel = poi.distanceKm != null
        ? '${(poi.distanceKm! * 1000).round()} m away'
        : null;

    // Subtitle: prefer today's exact hours range (when the Hive record has been
    // enriched via a previous Place Details fetch), then fall back to
    // category + distance.
    final hoursLabel = eval.todayHours;
    final String subtitle;
    if (hoursLabel != null && distLabel != null) {
      subtitle = '$hoursLabel · $distLabel';
    } else if (hoursLabel != null) {
      subtitle = hoursLabel;
    } else if (distLabel != null) {
      subtitle = '${category.label} · $distLabel';
    } else {
      subtitle = category.label;
    }

    final rating = poi.rating;
    final reviewCount = poi.userRatingsTotal;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: _CategoryAvatar(category: category, dim: eval.shouldDim),
      title: Text(
        poi.name,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: eval.shouldDim ? Colors.grey.shade500 : null,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.grey.shade600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (rating != null) ...[
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star_rounded, size: 13, color: Color(0xFFFFCC00)),
                const SizedBox(width: 3),
                Text(
                  rating.toStringAsFixed(1),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF374151),
                  ),
                ),
                if (reviewCount != null) ...[
                  const SizedBox(width: 3),
                  Text(
                    '(${_formatCount(reviewCount)})',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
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
          FilledButton.tonalIcon(
            onPressed: () {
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
              // Dismiss immediately; route fetch is fire-and-forget and
              // publishes its result via activeRouteProvider.
              Navigator.of(context).pop();
              startRouteToPoi(ref, poi);
            },
            icon: const Icon(Icons.navigation_rounded, size: 16),
            label: const Text('Go'),
            style: FilledButton.styleFrom(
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
  final bool          dim;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: dim ? 0.38 : 1.0,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: dim ? Colors.grey.shade400 : category.color,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(category.icon, color: Colors.white, size: 22),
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
            Icon(
              Icons.explore_outlined,
              color: Colors.grey.shade400,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              'No active POIs nearby.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w600,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Walk outside and wait for the AR session to acquire GPS, or '
              're-enable a category in the chips above.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade600,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
