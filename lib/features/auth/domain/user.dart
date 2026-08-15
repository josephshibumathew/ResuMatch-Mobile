/// The two roles the backend recognizes. The value matches the `role`
/// field the API sends/expects exactly (`"student"` / `"recruiter"`).
enum UserRole {
  student,
  recruiter;

  static UserRole fromApiValue(String value) {
    return UserRole.values.firstWhere(
      (role) => role.name == value,
      orElse: () => throw FormatException('Unknown user role: $value'),
    );
  }
}

class User {
  const User({required this.username, required this.email, required this.role});

  final String username;
  final String email;
  final UserRole role;

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      username: json['username'] as String,
      email: json['email'] as String,
      role: UserRole.fromApiValue(json['role'] as String),
    );
  }
}
