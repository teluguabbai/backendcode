class User {
  final String id;
  final String username;
  final String email;
  final String? firstName;
  final String? lastName;
  final String? phone;
  final String? bio;
  final String? avatarUrl;
  final bool isOnline;
  final DateTime? lastSeen;
  final String displayName;

  const User({
    required this.id,
    required this.username,
    required this.email,
    this.firstName,
    this.lastName,
    this.phone,
    this.bio,
    this.avatarUrl,
    this.isOnline = false,
    this.lastSeen,
    required this.displayName,
  });

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: j['id'] as String,
        username: j['username'] as String,
        email: j['email'] as String? ?? '',
        firstName: j['first_name'] as String?,
        lastName: j['last_name'] as String?,
        phone: j['phone'] as String?,
        bio: j['bio'] as String?,
        avatarUrl: j['avatar_url'] as String?,
        isOnline: j['is_online'] as bool? ?? false,
        lastSeen: j['last_seen'] != null
            ? DateTime.tryParse(j['last_seen'] as String)
            : null,
        displayName: j['display_name'] as String? ?? j['username'] as String,
      );

  User copyWith({
    String? firstName,
    String? lastName,
    String? phone,
    String? bio,
    bool? isOnline,
  }) =>
      User(
        id: id,
        username: username,
        email: email,
        firstName: firstName ?? this.firstName,
        lastName: lastName ?? this.lastName,
        phone: phone ?? this.phone,
        bio: bio ?? this.bio,
        avatarUrl: avatarUrl,
        isOnline: isOnline ?? this.isOnline,
        lastSeen: lastSeen,
        displayName: displayName,
      );
}
