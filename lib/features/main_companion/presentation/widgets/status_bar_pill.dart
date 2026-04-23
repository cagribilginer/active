import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';

/// Glassmorphism status pill anchored at the top of the screen.
///
/// Displays: compass heading placeholder, step count placeholder, mute toggle.
/// Real sensor data (compass, pedometer) will be wired in a future branch.
class StatusBarPill extends ConsumerWidget {
  const StatusBarPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = ref.watch(ttsMutedProvider);

    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.explore_outlined,
                    color: Colors.white60, size: 15),
                const SizedBox(width: 5),
                const Text(
                  '-- °',
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),
                _divider(),
                const Icon(Icons.directions_walk_outlined,
                    color: Colors.white60, size: 15),
                const SizedBox(width: 5),
                const Text(
                  '—',
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),
                _divider(),
                GestureDetector(
                  onTap: () => ref
                      .read(ttsMutedProvider.notifier)
                      .state = !muted,
                  child: Icon(
                    muted
                        ? Icons.volume_off_outlined
                        : Icons.volume_up_outlined,
                    color: muted ? Colors.white60 : Colors.white,
                    size: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _divider() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Container(
          width: 1,
          height: 14,
          color: Colors.white.withValues(alpha: 0.2),
        ),
      );
}
