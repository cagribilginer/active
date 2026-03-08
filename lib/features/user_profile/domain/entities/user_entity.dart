/// Represents user profile information
class UserEntity {
  final String id;
  final String name;
  final String email;
  final String? profileImageUrl;
  final DateTime createdAt;
  final DateTime? lastTrip;
  final Map<String, dynamic>? preferences;

  UserEntity({
    required this.id,
    required this.name,
    required this.email,
    this.profileImageUrl,
    required this.createdAt,
    this.lastTrip,
    this.preferences,
  });
}
