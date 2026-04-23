import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/ar_experience/presentation/controllers/poi_category_filter_provider.dart';
import 'package:active/features/places/domain/place_category.dart';

/// A compact floating button that opens the category filter bottom sheet.
///
/// Replaces the always-visible pill row to keep the AR camera view uncluttered.
/// Shows an amber badge dot whenever one or more pillars are hidden, giving a
/// persistent (but minimal) visibility cue without occupying screen space.
class CategoryFilterBar extends ConsumerWidget {
  const CategoryFilterBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(poiCategoryFilterProvider);
    final allOn = active.length >= PlaceCategory.pillars.length;

    return FloatingActionButton(
      mini: true,
      heroTag: 'filter_fab',
      backgroundColor: const Color(0xCC1A1A2E),
      elevation: 4,
      onPressed: () => _showFilterSheet(context),
      child: Badge(
        isLabelVisible: !allOn,
        backgroundColor: Colors.amber,
        smallSize: 8,
        offset: const Offset(4, -4),
        child: const Icon(Icons.layers_rounded, color: Colors.white, size: 20),
      ),
    );
  }

  void _showFilterSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => const _CategoryFilterSheet(),
    );
  }
}

// ── Bottom sheet ─────────────────────────────────────────────────────────────

class _CategoryFilterSheet extends ConsumerWidget {
  const _CategoryFilterSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(poiCategoryFilterProvider);
    final notifier = ref.read(poiCategoryFilterProvider.notifier);
    final allOn = active.length >= PlaceCategory.pillars.length;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1A1A2E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header row
          Row(
            children: [
              const Icon(Icons.layers_rounded, color: Colors.white70, size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Filter Places',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              if (!allOn)
                TextButton(
                  onPressed: notifier.enableAll,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.amber,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Show All'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Show or hide place categories in the AR view.',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
          const SizedBox(height: 14),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 4),

          // Category rows
          for (final c in PlaceCategory.pillars)
            _CategoryFilterTile(
              category: c,
              enabled: active.contains(c),
              onToggle: () => notifier.toggle(c),
            ),
        ],
      ),
    );
  }
}

// ── Single category row ───────────────────────────────────────────────────────

class _CategoryFilterTile extends StatelessWidget {
  const _CategoryFilterTile({
    required this.category,
    required this.enabled,
    required this.onToggle,
  });

  final PlaceCategory category;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final color = category.color;

    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(12),
      splashColor: color.withValues(alpha: 0.12),
      highlightColor: color.withValues(alpha: 0.06),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            // Icon circle
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: enabled
                    ? color.withValues(alpha: 0.18)
                    : Colors.white.withValues(alpha: 0.06),
                shape: BoxShape.circle,
              ),
              child: Icon(
                category.icon,
                color: enabled ? color : Colors.white30,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),

            // Labels
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    category.label,
                    style: TextStyle(
                      color: enabled ? Colors.white : Colors.white54,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 180),
                    style: TextStyle(
                      color: enabled
                          ? color.withValues(alpha: 0.85)
                          : Colors.white30,
                      fontSize: 11,
                    ),
                    child: Text(enabled ? 'Visible in AR' : 'Hidden'),
                  ),
                ],
              ),
            ),

            // Switch
            Switch.adaptive(
              value: enabled,
              onChanged: (_) => onToggle(),
              activeColor: color,
              activeTrackColor: color.withValues(alpha: 0.3),
              inactiveThumbColor: Colors.white38,
              inactiveTrackColor: Colors.white12,
            ),
          ],
        ),
      ),
    );
  }
}
