import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/ar_experience/presentation/controllers/poi_category_filter_provider.dart';
import 'package:active/features/places/domain/place_category.dart';

/// Horizontal row of four pillar toggles. Filled in the pillar's color when
/// enabled, hollow (outlined) when disabled. Reads / writes
/// [poiCategoryFilterProvider].
class CategoryFilterBar extends ConsumerWidget {
  const CategoryFilterBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(poiCategoryFilterProvider);
    final notifier = ref.read(poiCategoryFilterProvider.notifier);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (final c in PlaceCategory.pillars) ...[
            _CategoryChip(
              category: c,
              enabled: active.contains(c),
              onTap: () => notifier.toggle(c),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.category,
    required this.enabled,
    required this.onTap,
  });

  final PlaceCategory category;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = category.color;
    final bg = enabled ? color : const Color(0xCC1A1A2E);
    final fg = enabled ? Colors.white : color;
    final border = Border.all(color: color.withValues(alpha: enabled ? 1.0 : 0.7));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: border,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(category.icon, size: 16, color: fg),
              const SizedBox(width: 6),
              Text(
                category.shortLabel,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
