class UserAccount {
  const UserAccount({
    required this.id,
    required this.email,
    required this.nickname,
    required this.passwordSalt,
    required this.passwordHash,
    required this.createdAtMs,
    required this.lastLoginAtMs,
  });

  factory UserAccount.fromJson(Map<String, dynamic> json) {
    return UserAccount(
      id: (json['id'] as String?) ?? '',
      email: ((json['email'] as String?) ?? '').trim().toLowerCase(),
      nickname: (json['nickname'] as String?)?.trim().isNotEmpty == true
          ? (json['nickname'] as String).trim()
          : 'Игрок',
      passwordSalt: (json['passwordSalt'] as String?) ?? '',
      passwordHash: (json['passwordHash'] as String?) ?? '',
      createdAtMs: (json['createdAtMs'] as int?) ?? 0,
      lastLoginAtMs: (json['lastLoginAtMs'] as int?) ?? 0,
    );
  }

  final String id;
  final String email;
  final String nickname;
  final String passwordSalt;
  final String passwordHash;
  final int createdAtMs;
  final int lastLoginAtMs;

  UserAccount copyWith({
    String? id,
    String? email,
    String? nickname,
    String? passwordSalt,
    String? passwordHash,
    int? createdAtMs,
    int? lastLoginAtMs,
  }) {
    return UserAccount(
      id: id ?? this.id,
      email: email ?? this.email,
      nickname: nickname ?? this.nickname,
      passwordSalt: passwordSalt ?? this.passwordSalt,
      passwordHash: passwordHash ?? this.passwordHash,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      lastLoginAtMs: lastLoginAtMs ?? this.lastLoginAtMs,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'email': email,
        'nickname': nickname,
        'passwordSalt': passwordSalt,
        'passwordHash': passwordHash,
        'createdAtMs': createdAtMs,
        'lastLoginAtMs': lastLoginAtMs,
      };
}
