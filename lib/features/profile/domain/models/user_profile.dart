enum TravelInterest {
  foodFocused,
  cultureHistory,
  natureChill,
  shopping,
  photoInstagram,
  exploreEverything,
  relaxation,
  other,
}

enum TravelPace { slow, balanced, fast }

enum SocialPreference { aloneQuiet, meetLocals, meetTravelers, doesntMatter }

enum ActiveHours { morning, night, flexible }

enum BudgetLevel { low, mid, high, flexible }

enum SafetySensitivity { low, medium, high }

enum ExplorationTolerance { safeOnly, mixed, adventurous }

enum InteractionStyle { voiceFirst, visual, minimal, fullGuidance }

extension ProfileEnumLabel on Enum {
  String get label {
    switch (this) {
      case TravelInterest.foodFocused:
        return 'Food-focused';
      case TravelInterest.cultureHistory:
        return 'Culture & history';
      case TravelInterest.natureChill:
        return 'Nature & chill';
      case TravelInterest.shopping:
        return 'Shopping';
      case TravelInterest.photoInstagram:
        return 'Photo / Instagram';
      case TravelInterest.exploreEverything:
        return 'Explore everything';
      case TravelInterest.relaxation:
        return 'Relaxation';
      case TravelInterest.other:
        return 'Other';
      case TravelPace.slow:
        return 'Slow travel';
      case TravelPace.balanced:
        return 'Balanced';
      case TravelPace.fast:
        return 'Fast / maximize places';
      case SocialPreference.aloneQuiet:
        return 'Alone & quiet';
      case SocialPreference.meetLocals:
        return 'Meet locals';
      case SocialPreference.meetTravelers:
        return 'Meet travelers';
      case SocialPreference.doesntMatter:
        return 'Doesn\'t matter';
      case ActiveHours.morning:
        return 'Morning person';
      case ActiveHours.night:
        return 'Night explorer';
      case ActiveHours.flexible:
        return 'Flexible';
      case BudgetLevel.low:
        return 'Low';
      case BudgetLevel.mid:
        return 'Mid';
      case BudgetLevel.high:
        return 'High';
      case BudgetLevel.flexible:
        return 'Flexible';
      case ExplorationTolerance.safeOnly:
        return 'Safe only';
      case ExplorationTolerance.mixed:
        return 'Mixed';
      case ExplorationTolerance.adventurous:
        return 'Adventurous';
      case InteractionStyle.voiceFirst:
        return 'Voice-first';
      case InteractionStyle.visual:
        return 'Visual';
      case InteractionStyle.minimal:
        return 'Minimal';
      case InteractionStyle.fullGuidance:
        return 'Full guidance';
    }

    throw StateError('Unhandled enum value: $this');
  }
}

T _enumFromName<T extends Enum>(List<T> values, String? name, T fallback) {
  if (name == null || name.isEmpty) return fallback;
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

List<T> _enumListFromNames<T extends Enum>(
  List<T> values,
  Object? raw,
) {
  if (raw is! List) return <T>[];
  return raw
      .whereType<String>()
      .map((name) => _enumFromName(values, name, values.first))
      .toList(growable: false)
      .toSet()
      .toList(growable: false);
}

List<String> _enumNames<T extends Enum>(List<T> values) =>
    values.map((value) => value.name).toList(growable: false);

class BasicProfile {
  const BasicProfile({
    required this.name,
    required this.age,
    required this.gender,
    required this.soloTraveler,
  });

  factory BasicProfile.empty() {
    return const BasicProfile(
      name: '',
      age: '',
      gender: '',
      soloTraveler: false,
    );
  }

  final String name;
  final String age;
  final String gender;
  final bool soloTraveler;

  BasicProfile copyWith({
    String? name,
    String? age,
    String? gender,
    bool? soloTraveler,
  }) {
    return BasicProfile(
      name: name ?? this.name,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      soloTraveler: soloTraveler ?? this.soloTraveler,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'age': age,
        'gender': gender,
        'soloTraveler': soloTraveler,
      };

  factory BasicProfile.fromJson(Map<String, dynamic> json) {
    return BasicProfile(
      name: json['name']?.toString() ?? '',
      age: json['age']?.toString() ?? '',
      gender: json['gender']?.toString() ?? '',
      soloTraveler: json['soloTraveler'] == true,
    );
  }
}

class TravelPersona {
  const TravelPersona({
    required this.interests,
    required this.otherInterest,
    required this.pace,
    required this.socialPreference,
    required this.activeHours,
  });

  factory TravelPersona.empty() {
    return const TravelPersona(
      interests: <TravelInterest>[],
      otherInterest: '',
      pace: TravelPace.balanced,
      socialPreference: SocialPreference.doesntMatter,
      activeHours: ActiveHours.flexible,
    );
  }

  final List<TravelInterest> interests;
  final String otherInterest;
  final TravelPace pace;
  final SocialPreference socialPreference;
  final ActiveHours activeHours;

  TravelPersona copyWith({
    List<TravelInterest>? interests,
    String? otherInterest,
    TravelPace? pace,
    SocialPreference? socialPreference,
    ActiveHours? activeHours,
  }) {
    return TravelPersona(
      interests: List.unmodifiable(interests ?? this.interests),
      otherInterest: otherInterest ?? this.otherInterest,
      pace: pace ?? this.pace,
      socialPreference: socialPreference ?? this.socialPreference,
      activeHours: activeHours ?? this.activeHours,
    );
  }

  Map<String, dynamic> toJson() => {
        'interests': interests.map((value) => value.name).toList(growable: false),
        'otherInterest': otherInterest,
        'pace': pace.name,
        'socialPreference': socialPreference.name,
        'activeHours': activeHours.name,
      };

  factory TravelPersona.fromJson(Map<String, dynamic> json) {
    return TravelPersona(
      interests: _enumListFromNames(TravelInterest.values, json['interests']),
      otherInterest: json['otherInterest']?.toString() ?? '',
      pace: _enumFromName(
        TravelPace.values,
        json['pace']?.toString(),
        TravelPace.balanced,
      ),
      socialPreference: _enumFromName(
        SocialPreference.values,
        json['socialPreference']?.toString(),
        SocialPreference.doesntMatter,
      ),
      activeHours: _enumFromName(
        ActiveHours.values,
        json['activeHours']?.toString(),
        ActiveHours.flexible,
      ),
    );
  }
}

class Preferences {
  const Preferences({
    required this.healthConditions,
    required this.accessibilityNeeds,
    required this.dietPreferences,
    required this.budget,
    required this.safetyRouting,
    this.voice,
  });

  factory Preferences.empty() {
    return const Preferences(
      healthConditions: '',
      accessibilityNeeds: '',
      dietPreferences: '',
      budget: BudgetLevel.flexible,
      safetyRouting: true,
    );
  }

  final String healthConditions;
  final String accessibilityNeeds;
  final String dietPreferences;
  final BudgetLevel budget;
  final bool safetyRouting;

  /// Optional Gemini TTS voice override (e.g. "Callirrhoe", "Kore"). Null/empty
  /// means use the backend default. The backend echoes the resolved choice
  /// back via [CompanionResponseEntity.voice].
  final String? voice;

  Preferences copyWith({
    String? healthConditions,
    String? accessibilityNeeds,
    String? dietPreferences,
    BudgetLevel? budget,
    bool? safetyRouting,
    String? voice,
  }) {
    return Preferences(
      healthConditions: healthConditions ?? this.healthConditions,
      accessibilityNeeds: accessibilityNeeds ?? this.accessibilityNeeds,
      dietPreferences: dietPreferences ?? this.dietPreferences,
      budget: budget ?? this.budget,
      safetyRouting: safetyRouting ?? this.safetyRouting,
      voice: voice ?? this.voice,
    );
  }

  Map<String, dynamic> toJson() => {
        'healthConditions': healthConditions,
        'accessibilityNeeds': accessibilityNeeds,
        'dietPreferences': dietPreferences,
        'budget': budget.name,
        'safetyRouting': safetyRouting,
        if (voice != null && voice!.isNotEmpty) 'voice': voice,
      };

  factory Preferences.fromJson(Map<String, dynamic> json) {
    return Preferences(
      healthConditions: json['healthConditions']?.toString() ?? '',
      accessibilityNeeds: json['accessibilityNeeds']?.toString() ?? '',
      dietPreferences: json['dietPreferences']?.toString() ?? '',
      budget: _enumFromName(
        BudgetLevel.values,
        json['budget']?.toString(),
        BudgetLevel.flexible,
      ),
      safetyRouting: json.containsKey('safetyRouting')
          ? json['safetyRouting'] == true
          : (json['safetySensitivity']?.toString() ?? 'medium') != 'low',
      voice: (json['voice']?.toString().trim().isNotEmpty ?? false)
          ? json['voice'].toString().trim()
          : null,
    );
  }
}

class Behavior {
  const Behavior({
    required this.likes,
    required this.dislikes,
  });

  factory Behavior.empty() {
    return const Behavior(likes: '', dislikes: '');
  }

  final String likes;
  final String dislikes;

  Behavior copyWith({String? likes, String? dislikes}) {
    return Behavior(
      likes: likes ?? this.likes,
      dislikes: dislikes ?? this.dislikes,
    );
  }

  Map<String, dynamic> toJson() => {'likes': likes, 'dislikes': dislikes};

  factory Behavior.fromJson(Map<String, dynamic> json) {
    return Behavior(
      likes: json['likes']?.toString() ?? '',
      dislikes: json['dislikes']?.toString() ?? '',
    );
  }
}

class Interaction {
  const Interaction({required this.style});

  factory Interaction.empty() {
    return const Interaction(style: InteractionStyle.visual);
  }

  final InteractionStyle style;

  Interaction copyWith({InteractionStyle? style}) {
    return Interaction(style: style ?? this.style);
  }

  Map<String, dynamic> toJson() => {'style': style.name};

  factory Interaction.fromJson(Map<String, dynamic> json) {
    return Interaction(
      style: _enumFromName(
        InteractionStyle.values,
        json['style']?.toString(),
        InteractionStyle.visual,
      ),
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.basic,
    required this.travelPersona,
    required this.preferences,
    required this.interaction,
    required this.behavior,
    required this.profileImageUrl,
    required this.visitedCountries,
    required this.visitedCities,
    required this.createdAt,
    required this.updatedAt,
  });

  factory UserProfile.empty() {
    final now = DateTime.now().toUtc();
    return UserProfile(
      basic: BasicProfile.empty(),
      travelPersona: TravelPersona.empty(),
      preferences: Preferences.empty(),
      interaction: Interaction.empty(),
      behavior: Behavior.empty(),
      profileImageUrl: null,
      visitedCountries: const [],
      visitedCities: const [],
      createdAt: now,
      updatedAt: now,
    );
  }

  final BasicProfile basic;
  final TravelPersona travelPersona;
  final Preferences preferences;
  final Interaction interaction;
  final Behavior behavior;
  final String? profileImageUrl;
  final List<String> visitedCountries;
  final List<String> visitedCities;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isBlank =>
      basic.name.trim().isEmpty &&
      basic.age.trim().isEmpty &&
      basic.gender.trim().isEmpty &&
      !basic.soloTraveler &&
      travelPersona.interests.isEmpty &&
      travelPersona.otherInterest.trim().isEmpty &&
      preferences.healthConditions.trim().isEmpty &&
      preferences.accessibilityNeeds.trim().isEmpty &&
      preferences.dietPreferences.trim().isEmpty &&
      (profileImageUrl == null || profileImageUrl!.trim().isEmpty) &&
      behavior.likes.trim().isEmpty &&
      behavior.dislikes.trim().isEmpty;

  UserProfile copyWith({
    BasicProfile? basic,
    TravelPersona? travelPersona,
    Preferences? preferences,
    Interaction? interaction,
    Behavior? behavior,
    String? profileImageUrl,
    bool clearProfileImageUrl = false,
    List<String>? visitedCountries,
    List<String>? visitedCities,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      basic: basic ?? this.basic,
      travelPersona: travelPersona ?? this.travelPersona,
      preferences: preferences ?? this.preferences,
      interaction: interaction ?? this.interaction,
      behavior: behavior ?? this.behavior,
      profileImageUrl:
          clearProfileImageUrl ? null : (profileImageUrl ?? this.profileImageUrl),
      visitedCountries: visitedCountries ?? this.visitedCountries,
      visitedCities: visitedCities ?? this.visitedCities,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'basic': basic.toJson(),
        'travelPersona': travelPersona.toJson(),
        'preferences': preferences.toJson(),
        'interaction': interaction.toJson(),
        'behavior': behavior.toJson(),
        'profile_image_url': profileImageUrl,
        'visited_countries': visitedCountries,
        'visited_cities': visitedCities,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final rawCountries = json['visited_countries'];
    final visitedCountries = rawCountries is List
        ? rawCountries.whereType<String>().toList()
        : <String>[];

    final rawCities = json['visited_cities'];
    final visitedCities = rawCities is List
        ? rawCities.whereType<String>().toList()
        : <String>[];

    return UserProfile(
      basic: BasicProfile.fromJson(
        Map<String, dynamic>.from(json['basic'] ?? const {}),
      ),
      travelPersona: TravelPersona.fromJson(
        Map<String, dynamic>.from(json['travelPersona'] ?? const {}),
      ),
      preferences: Preferences.fromJson(
        Map<String, dynamic>.from(json['preferences'] ?? const {}),
      ),
      interaction: Interaction.fromJson(
        Map<String, dynamic>.from(json['interaction'] ?? const {}),
      ),
      behavior: Behavior.fromJson(
        Map<String, dynamic>.from(json['behavior'] ?? const {}),
      ),
      profileImageUrl: json['profile_image_url']?.toString(),
      visitedCountries: visitedCountries,
      visitedCities: visitedCities,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }

  static List<String> travelInterestLabels() {
    return _enumNames(TravelInterest.values);
  }
}
