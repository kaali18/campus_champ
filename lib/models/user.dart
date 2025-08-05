class User {
  final String id;
  final String name;
  final String email;
  final String campus;
  final int points;
  final String referralCode;

  User({
    required this.id,
    required this.name,
    required this.email,
    required this.campus,
    required this.points,
    required this.referralCode,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['_id'],
      name: json['name'],
      email: json['email'],
      campus: json['campus'],
      points: json['points'],
      referralCode: json['referralCode'],
    );
  }
}