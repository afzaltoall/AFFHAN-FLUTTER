class MobileUser {
  final String id;
  final String name;
  final String email;
  final String authProvider;
  final String? profileImage;

  MobileUser({
    required this.id,
    required this.name,
    required this.email,
    required this.authProvider,
    this.profileImage,
  });

  factory MobileUser.fromJson(Map<String, dynamic> json) {
    return MobileUser(
      id: json['id'],
      name: json['name'],
      email: json['email'],
      authProvider: json['authProvider'],
      profileImage: json['profileImage'],
    );
  }
}
