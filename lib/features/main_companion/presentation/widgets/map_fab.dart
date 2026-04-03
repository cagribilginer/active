import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';

/// Glassmorphism floating action button that toggles the map overlay.
class MapFab extends ConsumerWidget {
  const MapFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mapVisible = ref.watch(mapVisibleProvider);

    return GestureDetector(
      onTap: ()  {
          FocusManager.instance.primaryFocus?.unfocus(); // The keyboard turns off when you click anywhere on the screen.
          ref.read(mapVisibleProvider.notifier).state = !mapVisible;
        },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: mapVisible
                  ? Colors.white.withValues(alpha: 0.20)
                  : Colors.black.withValues(alpha: 0.40),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.20)),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                mapVisible ? Icons.close : Icons.map_outlined,
                key: ValueKey(mapVisible),
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
