import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio/just_audio.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/auth/presentation/widgets/neo_button.dart';
import 'package:active/features/legal/data/legal_doc_content.dart';
import 'package:active/features/legal/presentation/pages/legal_doc_screen.dart';
import 'package:active/features/profile/domain/models/user_profile.dart';
import 'package:active/features/profile/presentation/controllers/profile_controller.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';
import 'package:active/features/profile/presentation/widgets/neo_interest_chip.dart';
import 'package:active/features/profile/presentation/widgets/neo_pace_selector.dart';
import 'package:active/features/profile/presentation/widgets/neo_preference_card.dart';
import 'package:active/features/profile/presentation/widgets/neo_section_label.dart';

// ── Option lists for free-text preference fields ───────────────────────────
const _kHealthOptions = [
  'None',
  'Asthma',
  'Diabetes',
  'Heart condition',
  'Mobility issues',
  'Chronic pain',
  'Other',
];

const _kDietOptions = [
  'None',
  'Vegetarian',
  'Vegan',
  'Gluten-free',
  'Halal',
  'Kosher',
  'Lactose-free',
  'Other',
];

typedef _VoiceOption = ({
  String api,
  String label,
  String desc,
  String sampleAsset,
});

const _kVoiceOptions = <_VoiceOption>[
  (
    api: 'Callirrhoe',
    label: 'Callirrhoe',
    desc: 'Warm · conversational',
    sampleAsset: 'assets/voice_samples/Callirhoe.wav',
  ),
  (
    api: 'Kore',
    label: 'Kore',
    desc: 'Clear · confident',
    sampleAsset: 'assets/voice_samples/Kore.wav',
  ),
  (
    api: 'Puck',
    label: 'Puck',
    desc: 'Friendly · upbeat',
    sampleAsset: 'assets/voice_samples/Puck.wav',
  ),
  (
    api: 'Sadaltager',
    label: 'Sadaltager',
    desc: 'Measured · grounded',
    sampleAsset: 'assets/voice_samples/Sadaltager.wav',
  ),
];

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final TextEditingController _likesCtrl;
  late final TextEditingController _dislikesCtrl;
  late final AudioPlayer _voicePreviewPlayer;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(profileStateProvider).profile;
    _likesCtrl = TextEditingController(text: profile.behavior.likes);
    _dislikesCtrl = TextEditingController(text: profile.behavior.dislikes);
    _voicePreviewPlayer = AudioPlayer();
  }

  @override
  void dispose() {
    _likesCtrl.dispose();
    _dislikesCtrl.dispose();
    _voicePreviewPlayer.dispose();
    super.dispose();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  ProfileController get _ctrl => ref.read(profileControllerProvider);

  void _update(UserProfile Function(UserProfile p) fn) =>
      _ctrl.updateProfile(fn);

  Future<void> _save() async {
    // Flush text-field values into the model before syncing.
    _update(
      (p) => p.copyWith(
        behavior: p.behavior.copyWith(
          likes: _likesCtrl.text.trim(),
          dislikes: _dislikesCtrl.text.trim(),
        ),
      ),
    );
    final profile = ref.read(profileStateProvider).profile;
    await _ctrl.syncToSupabase(profile);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Profile saved!',
          style: GoogleFonts.inter(color: Colors.white),
        ),
        backgroundColor: NeoColors.black,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  void _openTermsOfService() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const LegalDocScreen(
          title: 'Terms of Service',
          content: kTermsOfServiceContent,
        ),
      ),
    );
  }

  void _openPrivacyPolicy() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const LegalDocScreen(
          title: 'Privacy Policy',
          content: kPrivacyPolicyContent,
        ),
      ),
    );
  }

  Future<void> _previewVoice(_VoiceOption option) async {
    try {
      await _voicePreviewPlayer.stop();
      await _voicePreviewPlayer.setAsset(option.sampleAsset);
      await _voicePreviewPlayer.play();
    } catch (e) {
      debugPrint('[Profile] Voice preview failed for ${option.api}: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Voice preview is unavailable right now.',
            style: GoogleFonts.inter(color: Colors.white),
          ),
          backgroundColor: NeoColors.black,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileStateProvider);
    final sessionAsync = ref.watch(authStateProvider);

    ref.listen<ProfileState>(profileStateProvider, (prev, next) {
      if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage &&
          mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(next.errorMessage!)));
      }
    });

    return Scaffold(
      backgroundColor: NeoColors.cream,
      body: SafeArea(
        child: sessionAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const SizedBox.shrink(),
          data: (session) {
            if (session == null) return const SizedBox.shrink();
            if (profileState.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }
            final profile = profileState.profile;
            final email = session.user.email ?? '';

            return Column(
              children: [
                _buildTopBar(profileState, session),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ProfileHeaderCard(
                          profile: profile,
                          email: email,
                          onEditAvatar: _ctrl.pickAndUploadProfileImage,
                        ),
                        const SizedBox(height: 20),
                        _buildTravelPersona(profile),
                        const SizedBox(height: 20),
                        _buildPreferences(profile),
                        const SizedBox(height: 20),
                        _buildBehavioralSettings(profile),
                        const SizedBox(height: 20),
                        _buildLegalSection(),
                        const SizedBox(height: 28),
                        NeoButton(
                          label: 'Save Profile Changes',
                          isLoading: profileState.isAuthenticating,
                          onPressed: profileState.isAuthenticating
                              ? null
                              : _save,
                          icon: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: NeoColors.black,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: NeoColors.limeYellow,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Top bar ────────────────────────────────────────────────────────────────

  Widget _buildTopBar(ProfileState state, session) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          // ← Back button
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: NeoColors.black, width: 2),
                boxShadow: [NeoShadows.hard],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.arrow_back_rounded,
                    size: 16,
                    color: NeoColors.black,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Back',
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: NeoColors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Title
          const Expanded(
            child: Text(
              'My Profile',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: NeoColors.black,
              ),
            ),
          ),

          // Sign-out button (top-right)
          if (session != null)
            GestureDetector(
              onTap: state.isAuthenticating
                  ? null
                  : () async {
                      await ref.read(profileControllerProvider).signOut();
                      ref.read(isGuestProvider.notifier).state = false;
                      ref.invalidate(chatMessagesProvider);
                      ref.invalidate(hasUnreadResponseProvider);
                      ref.invalidate(aiResponseInProgressProvider);
                      ref.invalidate(mapVisibleProvider);
                      if (!mounted) return;
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: NeoColors.limeYellow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: NeoColors.black, width: 2),
                  boxShadow: [NeoShadows.hard],
                ),
                child: Text(
                  'Sign Out',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Travel Persona section ─────────────────────────────────────────────────

  Widget _buildTravelPersona(UserProfile profile) {
    final interests = profile.travelPersona.interests;
    const allInterests = TravelInterest.values;
    final available = allInterests
        .where((i) => !interests.contains(i))
        .toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NeoSectionLabel(
            label: 'Travel Persona',
            icon: Icons.arrow_forward,
          ),
          const SizedBox(height: 14),

          // Interests
          Text(
            'Interests',
            style: GoogleFonts.spaceGrotesk(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: NeoColors.black,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...interests.asMap().entries.map((e) {
                final color = kChipColors[e.key % kChipColors.length];
                return NeoInterestChip(
                  label: e.value.label,
                  color: color,
                  onRemove: () {
                    final updated = List<TravelInterest>.from(interests)
                      ..remove(e.value);
                    _update(
                      (p) => p.copyWith(
                        travelPersona: p.travelPersona.copyWith(
                          interests: updated,
                        ),
                      ),
                    );
                  },
                );
              }),
              if (available.isNotEmpty)
                NeoAddChip(
                  onTap: () => _showAddInterestSheet(available, interests),
                ),
            ],
          ),

          const SizedBox(height: 18),

          // Travel Pace
          Text(
            'Travel Pace',
            style: GoogleFonts.spaceGrotesk(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: NeoColors.black,
            ),
          ),
          const SizedBox(height: 10),
          NeoPaceSelector(
            value: profile.travelPersona.pace,
            onChanged: (pace) => _update(
              (p) => p.copyWith(
                travelPersona: p.travelPersona.copyWith(pace: pace),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddInterestSheet(
    List<TravelInterest> available,
    List<TravelInterest> current,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: NeoColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        side: BorderSide(color: NeoColors.black, width: 2),
      ),
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add an interest',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: available.asMap().entries.map((e) {
                    final color =
                        kChipColors[(current.length + e.key) %
                            kChipColors.length];
                    return GestureDetector(
                      onTap: () {
                        final updated = [...current, e.value];
                        _update(
                          (p) => p.copyWith(
                            travelPersona: p.travelPersona.copyWith(
                              interests: updated,
                            ),
                          ),
                        );
                        Navigator.of(context).pop();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: NeoColors.black,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          e.value.label,
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: NeoColors.black,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Preferences & Health section ───────────────────────────────────────────

  Widget _buildPreferences(UserProfile profile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NeoSectionLabel(
          label: 'Preferences & Health',
          icon: Icons.swap_vert,
        ),
        const SizedBox(height: 12),
        NeoPreferenceStringCard(
          iconData: Icons.favorite_outline_rounded,
          iconBgColor: const Color(0xFFE8FF57),
          title: 'Health Conditions',
          value: profile.preferences.healthConditions,
          options: _kHealthOptions,
          onChanged: (v) => _update(
            (p) => p.copyWith(
              preferences: p.preferences.copyWith(healthConditions: v),
            ),
          ),
        ),
        const SizedBox(height: 12),
        NeoPreferenceStringCard(
          iconData: Icons.restaurant_outlined,
          iconBgColor: const Color(0xFFFFB347),
          title: 'Dietary Needs',
          value: profile.preferences.dietPreferences,
          options: _kDietOptions,
          onChanged: (v) => _update(
            (p) => p.copyWith(
              preferences: p.preferences.copyWith(dietPreferences: v),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _VoicePickerCard(
          currentVoice: profile.preferences.voice,
          onTap: () => _showVoiceSheet(profile.preferences.voice),
        ),
        const SizedBox(height: 12),
        _SafeRoutingToggleCard(
          value: profile.preferences.safetyRouting,
          onChanged: (v) => _update(
            (p) => p.copyWith(
              preferences: p.preferences.copyWith(safetyRouting: v),
            ),
          ),
        ),
      ],
    );
  }

  void _showVoiceSheet(String? currentVoice) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: NeoColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        side: BorderSide(color: NeoColors.black, width: 2),
      ),
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose a Voice',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap play to hear a sample, or tap a row to choose',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: NeoColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                ...List.generate(_kVoiceOptions.length, (i) {
                  final opt = _kVoiceOptions[i];
                  final isSelected = (currentVoice ?? 'Callirrhoe') == opt.api;
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: i < _kVoiceOptions.length - 1 ? 8 : 0,
                    ),
                    child: GestureDetector(
                      onTap: () {
                        _update(
                          (p) => p.copyWith(
                            preferences: p.preferences.copyWith(voice: opt.api),
                          ),
                        );
                        Navigator.of(context).pop();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? NeoColors.limeYellow
                              : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: NeoColors.black,
                            width: isSelected ? 2 : 1.5,
                          ),
                          boxShadow: isSelected ? [NeoShadows.hard] : [],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.label,
                                    style: GoogleFonts.spaceGrotesk(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: NeoColors.black,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    opt.desc,
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      color: NeoColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _previewVoice(opt),
                              child: Container(
                                width: 34,
                                height: 34,
                                margin: const EdgeInsets.only(left: 10),
                                decoration: BoxDecoration(
                                  color: NeoColors.cream,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: NeoColors.black,
                                    width: 1.5,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 20,
                                  color: NeoColors.black,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            if (isSelected)
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: NeoColors.black,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  size: 13,
                                  color: NeoColors.limeYellow,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() => _voicePreviewPlayer.stop());
  }

  // ── Behavioral Settings section ────────────────────────────────────────────

  Widget _buildBehavioralSettings(UserProfile profile) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NeoSectionLabel(label: 'Behavioral Settings', emoji: '🧠'),
          const SizedBox(height: 14),

          // LIKES
          const _BehaviorLabel(icon: Icons.thumb_up_outlined, label: 'LIKES'),
          const SizedBox(height: 6),
          _NeoTextArea(
            controller: _likesCtrl,
            hint: 'e.g. Rooftop cafés, local markets, sunrise hikes',
          ),
          const SizedBox(height: 14),

          // DISLIKES
          const _BehaviorLabel(
            icon: Icons.thumb_down_outlined,
            label: 'DISLIKES',
          ),
          const SizedBox(height: 6),
          _NeoTextArea(
            controller: _dislikesCtrl,
            hint: 'e.g. Crowded tourist traps, overpriced menus',
          ),
        ],
      ),
    );
  }

  Widget _buildLegalSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NeoSectionLabel(label: 'Legal', icon: Icons.gavel_outlined),
          const SizedBox(height: 12),
          _LegalActionTile(
            label: 'Terms of Service',
            onTap: _openTermsOfService,
          ),
          const SizedBox(height: 10),
          _LegalActionTile(label: 'Privacy Policy', onTap: _openPrivacyPolicy),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Private sub-widgets
// ═══════════════════════════════════════════════════════════════════════════

/// Header card: avatar, name, email, tier badge, stat row.
class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({
    required this.profile,
    required this.email,
    required this.onEditAvatar,
  });

  final UserProfile profile;
  final String email;
  final Future<void> Function() onEditAvatar;

  @override
  Widget build(BuildContext context) {
    final name = profile.basic.name.trim().isEmpty
        ? 'Traveler'
        : profile.basic.name.trim();
    final initial = name.substring(0, 1).toUpperCase();
    final imageUrl = profile.profileImageUrl?.trim() ?? '';
    final hasImage = imageUrl.isNotEmpty;
    ImageProvider<Object>? avatarImage;
    if (hasImage) {
      if (imageUrl.startsWith('http')) {
        avatarImage = NetworkImage(imageUrl);
      } else if (!kIsWeb) {
        avatarImage = FileImage(File(imageUrl));
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Avatar with edit overlay
              Stack(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: const Color(0xFFF0F0F0),
                    backgroundImage: avatarImage,
                    child: avatarImage == null
                        ? Text(
                            initial,
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: NeoColors.black,
                            ),
                          )
                        : null,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: onEditAvatar,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          color: NeoColors.limeYellow,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.edit_rounded,
                          size: 12,
                          color: NeoColors.black,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),

              // Name + email + tier badge
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: NeoColors.black,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      email,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: NeoColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: NeoColors.black,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.verified_rounded,
                            size: 11,
                            color: NeoColors.limeYellow,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'EXPLORER TIER',
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: NeoColors.limeYellow,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Stats row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _StatBox(
                number: profile.visitedCities.length.toString(),
                label: 'Cities',
              ),
              _VerticalDivider(),
              _StatBox(
                number: profile.visitedCountries.length.toString(),
                label: 'Countries',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            number,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: NeoColors.black,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: NeoColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 36, color: const Color(0xFFEEEEEE));
  }
}

/// Small label used for LIKES / DISLIKES headings.
class _BehaviorLabel extends StatelessWidget {
  const _BehaviorLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: NeoColors.black),
        const SizedBox(width: 6),
        Text(
          label,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: NeoColors.black,
          ),
        ),
      ],
    );
  }
}

/// Rounded text area used for Likes / Dislikes.
class _NeoTextArea extends StatelessWidget {
  const _NeoTextArea({required this.controller, this.hint});

  final TextEditingController controller;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      minLines: 2,
      maxLines: 4,
      style: GoogleFonts.inter(fontSize: 14, color: NeoColors.black),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.inter(
          fontSize: 13,
          color: const Color(0xFFBBBBBB),
        ),
        filled: true,
        fillColor: NeoColors.cream,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: NeoColors.black, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: NeoColors.black, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: NeoColors.black, width: 2),
        ),
      ),
    );
  }
}

/// Safety routing toggle card — matches NeoPreferenceCard visual style.
class _SafeRoutingToggleCard extends StatelessWidget {
  const _SafeRoutingToggleCard({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFF74C0FC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: NeoColors.black, width: 1.5),
            ),
            child: const Icon(
              Icons.shield_outlined,
              size: 18,
              color: NeoColors.black,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Safe Route Navigation',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Routes scored for safety through AI when navigating',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: NeoColors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          _NeoToggle(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// Custom neo-brutalist toggle switch.
/// Active: lime-yellow track + black square thumb on the right.
/// Inactive: grey track + dark square thumb on the left.
class _NeoToggle extends StatelessWidget {
  const _NeoToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    const width = 52.0;
    const height = 30.0;
    const thumb = 22.0;

    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: value ? NeoColors.limeYellow : const Color(0xFFDDDDDD),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: NeoColors.black, width: 1.5),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedAlign(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeInOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Container(
                  width: thumb,
                  height: thumb,
                  decoration: BoxDecoration(
                    color: NeoColors.black,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegalActionTile extends StatelessWidget {
  const _LegalActionTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: NeoColors.cream,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: NeoColors.black, width: 1.5),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: NeoColors.black,
                ),
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: NeoColors.black,
            ),
          ],
        ),
      ),
    );
  }
}

/// Voice picker card — visually mirrors [NeoPreferenceCard] but the selector
/// row routes through a richer bottom sheet (label + short description per
/// voice) rather than the generic single-line picker.
///
/// The currently selected voice is resolved against [_kVoiceOptions]; if the
/// stored value is null, empty, or no longer in the option list, we fall
/// back to the first option (Callirrhoe). Backend hint via
/// `preferences.voice` (see UserProfileRow / Gemini TTS pipeline).
class _VoicePickerCard extends StatelessWidget {
  const _VoicePickerCard({required this.currentVoice, required this.onTap});

  final String? currentVoice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selected = _kVoiceOptions.firstWhere(
      (o) => o.api == (currentVoice ?? ''),
      orElse: () => _kVoiceOptions.first,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: [NeoShadows.hard],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFB197FC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: NeoColors.black, width: 1.5),
                ),
                child: const Icon(
                  Icons.record_voice_over_outlined,
                  size: 18,
                  color: NeoColors.black,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'ACTIVE Voice',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: NeoColors.black,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: NeoColors.cream,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFDDDDDD)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected.label,
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: NeoColors.black,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          selected.desc,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: NeoColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: NeoColors.black,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
