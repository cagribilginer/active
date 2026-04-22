import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:active/core/constants/routes.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';

class ProfileIconButton extends ConsumerWidget {
  const ProfileIconButton({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionAsync = ref.watch(authStateProvider);
    final isGuest = ref.watch(isGuestProvider);
    final profile = ref.watch(profileProvider);

    // Guest users tapping the profile icon are sent back to AuthScreen.
    // We reset the guest flag so AppGate reactively switches to AuthScreen
    // rather than pushing a new route on top (keeps the nav stack clean).
    void onProfileTap() {
      if (isGuest) {
        ref.read(isGuestProvider.notifier).state = false;
        return;
      }
      Navigator.pushNamed(context, Routes.userProfile);
    }

    return sessionAsync.when(
      data: (session) {
        final isLoggedIn = session != null;
        final initials = _initialsFromSession(session);
        final imageUrl = profile.profileImageUrl?.trim() ?? '';
        final hasImage = imageUrl.isNotEmpty;

        if (!isLoggedIn) {
          return FloatingActionButton.small(
            heroTag: null,
            onPressed: onProfileTap,
            backgroundColor: Theme.of(context).colorScheme.secondary,
            foregroundColor: Colors.white,
            child: isGuest
                ? const Icon(Icons.person_off_outlined)
                : const Icon(Icons.person_outline_rounded),
          );
        }

        return InkResponse(
          onTap: onProfileTap,
          radius: size,
          child: CircleAvatar(
            radius: size / 2,
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            backgroundImage: hasImage ? NetworkImage(imageUrl) : null,
            child: hasImage
                ? null
                : Text(
                    initials,
                    style: TextStyle(
                      fontSize: size * 0.35,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
          ),
        );
      },
      loading: () => SizedBox(
        width: size,
        height: size,
        child: const CircularProgressIndicator(strokeWidth: 2),
      ),
      error: (_, __) => FloatingActionButton.small(
        heroTag: null,
        onPressed: onProfileTap,
        backgroundColor: Theme.of(context).colorScheme.secondary,
        foregroundColor: Colors.white,
        child: const Icon(Icons.person_outline_rounded),
      ),
    );
  }

  String _initialsFromSession(Session? session) {
    final email = session?.user.email?.trim() ?? '';
    if (email.isEmpty) return 'A';
    final namePart = email.split('@').first;
    if (namePart.isEmpty) return 'A';

    final parts = namePart
        .replaceAll(RegExp(r'[^a-zA-Z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList(growable: false);

    if (parts.isEmpty) return namePart.substring(0, 1).toUpperCase();
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}
