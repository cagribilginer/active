import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/ar_experience/presentation/controllers/active_pois_provider.dart';
import 'package:active/features/places/domain/place_category.dart';

/// Modal bottom sheet that mirrors the set of POIs currently rendered as live
/// AR anchors.
///
/// Reads from [filteredActivePoisProvider] so the list is always in lockstep
/// with the AR scene and the category filter bar — no second Places fetch.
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
    final pois = ref.watch(filteredActivePoisProvider);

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
                        itemBuilder: (context, i) => _PoiTile(
                          poi: pois[i],
                          onTap: () {
                            // Keep the sheet open; let the AR card surface on
                            // top via MainCompanionScreen's nodeTaps listener.
                            Navigator.of(context).pop();
                            getIt<ArSessionService>()
                                .simulateNodeTap(pois[i].placeId);
                          },
                        ),
                      ),
              ),
            ],
          ),
        );
      },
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

class _PoiTile extends StatelessWidget {
  const _PoiTile({required this.poi, required this.onTap});

  final ArPoi poi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = poi.category;
    final distLabel = poi.distanceKm != null
        ? '${(poi.distanceKm! * 1000).round()} m'
        : null;
    final subtitle = distLabel != null
        ? '${category.label} · $distLabel away'
        : category.label;

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: _CategoryAvatar(category: category),
      title: Text(
        poi.name,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        subtitle,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.grey.shade600,
            ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: poi.openNow == null
          ? null
          : _OpenBadge(isOpen: poi.openNow!),
    );
  }
}

class _CategoryAvatar extends StatelessWidget {
  const _CategoryAvatar({required this.category});

  final PlaceCategory category;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: category.color,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(category.icon, color: Colors.white, size: 22),
    );
  }
}

class _OpenBadge extends StatelessWidget {
  const _OpenBadge({required this.isOpen});

  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isOpen
            ? Colors.green.withAlpha(30)
            : Colors.red.withAlpha(30),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        isOpen ? 'Open' : 'Closed',
        style: TextStyle(
          color: isOpen ? Colors.green.shade700 : Colors.red.shade700,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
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
              're-enable a category in the filter bar.',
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
