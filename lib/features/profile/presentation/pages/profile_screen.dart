import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/profile/domain/models/user_profile.dart';
import 'package:active/features/profile/presentation/controllers/profile_controller.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';
import 'package:active/features/profile/presentation/widgets/chip_selector.dart';
import 'package:active/features/profile/presentation/widgets/dropdown_selector.dart';
import 'package:active/features/profile/presentation/widgets/radio_group_selector.dart';
import 'package:active/features/profile/presentation/widgets/section_card.dart';
import 'package:active/features/profile/presentation/widgets/text_input_field.dart';
import 'package:active/features/profile/presentation/widgets/toggle_switch.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final List<String> _genderOptions = [
    'Female',
    'Male',
    'Non-binary',
    'Prefer not to say',
    'Other',
  ];

  final _authFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isSignUp = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileStateProvider);
    final sessionAsync = ref.watch(authStateProvider);
    final profileController = ref.read(profileControllerProvider);

    ref.listen<ProfileState>(profileStateProvider, (previous, next) {
      final error = next.errorMessage;
      if (error != null && error != previous?.errorMessage && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error)),
        );
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          if (sessionAsync.valueOrNull != null)
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout_rounded),
              onPressed: profileState.isAuthenticating
                  ? null
                  : () async {
                      await profileController.signOut();
                    },
            ),
        ],
      ),
      body: sessionAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _buildAuthFallback(error.toString()),
        data: (session) {
          if (session == null) {
            return _buildAuthGate(profileState);
          }

          if (profileState.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildHeader(context, profileState.profile, session.user.email),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Basic Info',
                child: Column(
                  children: [
                    TextInputField(
                      label: 'Name',
                      value: profileState.profile.basic.name,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          basic: current.basic.copyWith(name: value),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextInputField(
                      label: 'Age',
                      value: profileState.profile.basic.age,
                      keyboardType: TextInputType.number,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          basic: current.basic.copyWith(age: value),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _genderOptions.contains(profileState.profile.basic.gender)
                          ? profileState.profile.basic.gender
                          : 'Prefer not to say',
                      decoration: const InputDecoration(labelText: 'Gender'),
                      items: _genderOptions
                          .map(
                            (option) => DropdownMenuItem<String>(
                              value: option,
                              child: Text(option),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (value) {
                        if (value == null) return;
                        profileController.updateProfile(
                          (current) => current.copyWith(
                            basic: current.basic.copyWith(gender: value),
                          ),
                        );
                      },
                    ),
                    ToggleSwitch(
                      title: 'Solo traveler',
                      value: profileState.profile.basic.soloTraveler,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          basic: current.basic.copyWith(soloTraveler: value),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Travel Persona',
                subtitle: 'How the AI should shape recommendations.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Interests',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    ChipSelector<TravelInterest>(
                      options: const [
                        TravelInterest.foodFocused,
                        TravelInterest.cultureHistory,
                        TravelInterest.natureChill,
                        TravelInterest.shopping,
                        TravelInterest.photoInstagram,
                        TravelInterest.exploreEverything,
                        TravelInterest.relaxation,
                        TravelInterest.other,
                      ],
                      selectedValues: profileState.profile.travelPersona.interests,
                      labelFor: (value) => value.label,
                      onChanged: (values) => profileController.updateProfile(
                        (current) => current.copyWith(
                          travelPersona: current.travelPersona.copyWith(
                            interests: values,
                          ),
                        ),
                      ),
                    ),
                    if (profileState.profile.travelPersona.interests
                        .contains(TravelInterest.other)) ...[
                      const SizedBox(height: 12),
                      TextInputField(
                        label: 'Other interest',
                        value: profileState.profile.travelPersona.otherInterest,
                        onChanged: (value) => profileController.updateProfile(
                          (current) => current.copyWith(
                            travelPersona: current.travelPersona.copyWith(
                              otherInterest: value,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      'Travel pace',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    RadioGroupSelector<TravelPace>(
                      options: const [
                        TravelPace.slow,
                        TravelPace.balanced,
                        TravelPace.fast,
                      ],
                      value: profileState.profile.travelPersona.pace,
                      labelFor: (value) => value.label,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          travelPersona: current.travelPersona.copyWith(
                            pace: value,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Social preference',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    RadioGroupSelector<SocialPreference>(
                      options: const [
                        SocialPreference.aloneQuiet,
                        SocialPreference.meetLocals,
                        SocialPreference.meetTravelers,
                        SocialPreference.doesntMatter,
                      ],
                      value: profileState.profile.travelPersona.socialPreference,
                      labelFor: (value) => value.label,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          travelPersona: current.travelPersona.copyWith(
                            socialPreference: value,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Active hours',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    RadioGroupSelector<ActiveHours>(
                      options: const [
                        ActiveHours.morning,
                        ActiveHours.night,
                        ActiveHours.flexible,
                      ],
                      value: profileState.profile.travelPersona.activeHours,
                      labelFor: (value) => value.label,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          travelPersona: current.travelPersona.copyWith(
                            activeHours: value,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Preferences',
                child: Column(
                  children: [
                    TextInputField(
                      label: 'Health conditions',
                      value: profileState.profile.preferences.healthConditions,
                      maxLines: 2,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          preferences: current.preferences.copyWith(
                            healthConditions: value,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextInputField(
                      label: 'Accessibility needs',
                      value: profileState.profile.preferences.accessibilityNeeds,
                      maxLines: 2,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          preferences: current.preferences.copyWith(
                            accessibilityNeeds: value,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextInputField(
                      label: 'Diet preferences',
                      value: profileState.profile.preferences.dietPreferences,
                      maxLines: 2,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          preferences: current.preferences.copyWith(
                            dietPreferences: value,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownSelector<BudgetLevel>(
                      label: 'Budget',
                      value: profileState.profile.preferences.budget,
                      items: const [
                        BudgetLevel.low,
                        BudgetLevel.mid,
                        BudgetLevel.high,
                        BudgetLevel.flexible,
                      ],
                      labelFor: (value) => value.label,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          preferences: current.preferences.copyWith(
                            budget: value,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownSelector<SafetySensitivity>(
                      label: 'Safety sensitivity',
                      value: profileState.profile.preferences.safetySensitivity,
                      items: const [
                        SafetySensitivity.low,
                        SafetySensitivity.medium,
                        SafetySensitivity.high,
                      ],
                      labelFor: (value) => value.label,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          preferences: current.preferences.copyWith(
                            safetySensitivity: value,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Behavior',
                subtitle: 'Signals the AI can use to personalize suggestions.',
                child: Column(
                  children: [
                    TextInputField(
                      label: 'Likes',
                      value: profileState.profile.behavior.likes,
                      maxLines: 3,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          behavior: current.behavior.copyWith(likes: value),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextInputField(
                      label: 'Dislikes',
                      value: profileState.profile.behavior.dislikes,
                      maxLines: 3,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          behavior: current.behavior.copyWith(dislikes: value),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownSelector<ExplorationTolerance>(
                      label: 'Exploration tolerance',
                      value: profileState.profile.behavior.explorationTolerance,
                      items: const [
                        ExplorationTolerance.safeOnly,
                        ExplorationTolerance.mixed,
                        ExplorationTolerance.adventurous,
                      ],
                      labelFor: (value) => value.label,
                      onChanged: (value) => profileController.updateProfile(
                        (current) => current.copyWith(
                          behavior: current.behavior.copyWith(
                            explorationTolerance: value,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Interaction',
                child: DropdownSelector<InteractionStyle>(
                  label: 'Preferred interaction',
                  value: profileState.profile.interaction.style,
                  items: const [
                    InteractionStyle.voiceFirst,
                    InteractionStyle.visual,
                    InteractionStyle.minimal,
                    InteractionStyle.fullGuidance,
                  ],
                  labelFor: (value) => value.label,
                  onChanged: (value) => profileController.updateProfile(
                    (current) => current.copyWith(
                      interaction: current.interaction.copyWith(style: value),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Center(
                child: Text(
                  profileState.isAuthenticating
                      ? 'Syncing profile...'
                      : profileState.errorMessage ?? 'Auto-saves to local and cloud.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    UserProfile profile,
    String? email,
  ) {
    final name = profile.basic.name.trim().isEmpty ? 'Traveler' : profile.basic.name.trim();
    final profileController = ref.read(profileControllerProvider);
    final avatarImage = _avatarImage(profile.profileImageUrl);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () async {
                final action = await showModalBottomSheet<String>(
                  context: context,
                  builder: (context) {
                    return SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            leading: const Icon(Icons.photo_library_outlined),
                            title: const Text('Choose from Gallery'),
                            onTap: () => Navigator.pop(context, 'gallery'),
                          ),
                          ListTile(
                            leading: const Icon(Icons.close),
                            title: const Text('Cancel'),
                            onTap: () => Navigator.pop(context, 'cancel'),
                          ),
                        ],
                      ),
                    );
                  },
                );

                if (action == 'gallery') {
                  await profileController.pickAndUploadProfileImage();
                }
              },
              child: CircleAvatar(
                radius: 28,
                backgroundImage: avatarImage,
                child: avatarImage == null
                    ? Text(
                        name.substring(0, 1).toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      )
                    : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    email ?? 'Signed in with Supabase',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  ImageProvider<Object>? _avatarImage(String? imageUrl) {
    final value = imageUrl?.trim() ?? '';
    if (value.isEmpty) return null;
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return NetworkImage(value);
    }
    if (!kIsWeb) {
      return FileImage(File(value));
    }
    return null;
  }

  Widget _buildAuthGate(ProfileState profileState) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildAuthCard(profileState),
        const SizedBox(height: 16),
        const SectionCard(
          title: 'Why sign in?',
          subtitle: 'Your profile is the personalization layer for A.C.T.I.V.E.',
          child: Text(
            'Sign in to sync your profile to Supabase and restore it across devices.\n\nWhen you stay signed out, A.C.T.I.V.E. keeps your profile locally on this device.',
          ),
        ),
      ],
    );
  }

  Widget _buildAuthFallback(String error) {
    return Center(child: Text(error));
  }

  Widget _buildAuthCard(ProfileState profileState) {
    return SectionCard(
      title: _isSignUp ? 'Create account' : 'Sign in',
      subtitle: 'Use Supabase Auth for cloud sync and AI personalization.',
      child: Form(
        key: _authFormKey,
        child: Column(
          children: [
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter your email';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
              validator: (value) {
                if (value == null || value.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
            ),
            if (_isSignUp) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm password',
                ),
                validator: (value) {
                  if (value != _passwordController.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: profileState.isAuthenticating
                    ? null
                    : () async {
                        if (!_authFormKey.currentState!.validate()) {
                          return;
                        }

                        final email = _emailController.text.trim();
                        final password = _passwordController.text;
                        final controller = ref.read(profileControllerProvider);

                        try {
                          if (_isSignUp) {
                            await controller.signUp(
                              email: email,
                              password: password,
                            );

                            await controller.signOut();

                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Account created 🎉 You can now sign in.',
                                  ),
                                ),
                              );

                              setState(() {
                                _isSignUp = false;
                              });

                              _passwordController.clear();
                              _confirmPasswordController.clear();
                            }
                          } else {
                            await controller.signIn(
                              email: email,
                              password: password,
                            );
                          }
                        } catch (_) {
                          // Error already surfaced through provider state.
                        }
                      },
                child: Text(
                  profileState.isAuthenticating
                      ? 'Please wait...'
                      : _isSignUp
                          ? 'Create account'
                          : 'Sign in',
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: profileState.isAuthenticating
                  ? null
                  : () {
                      setState(() {
                        _isSignUp = !_isSignUp;
                      });
                    },
              child: Text(
                _isSignUp
                    ? 'Already have an account? Sign in'
                    : 'New here? Create an account',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
