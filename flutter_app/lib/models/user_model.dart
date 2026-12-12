class UserModel {
  final String id;
  final String name;
  final String? avatarUrl;
  final String phone;
  final String exam;
  final int? targetYear;
  final String? city;
  final String? area;
  final double? lat;
  final double? lng;
  final String level;
  final String? studyTime;
  final String? studyStyle;
  final int streak;
  final bool isPublic;
  final bool isPro;

  const UserModel({
    required this.id,
    required this.name,
    this.avatarUrl,
    required this.phone,
    required this.exam,
    this.targetYear,
    this.city,
    this.area,
    this.lat,
    this.lng,
    this.level = 'beginner',
    this.studyTime,
    this.studyStyle,
    this.streak = 0,
    this.isPublic = true,
    this.isPro = false,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
        id: json['id'] as String,
        name: json['name'] ?? '',
        avatarUrl: (json['avatar_url'] ?? '').toString().trim().isEmpty
            ? null
            : json['avatar_url'].toString().trim(),
        phone: json['phone'] ?? '',
        exam: json['exam'] ?? '',
        targetYear: json['target_year'] as int?,
        city: json['city'] as String?,
        area: json['area'] as String?,
        lat: json['lat'] != null ? double.parse(json['lat'].toString()) : null,
        lng: json['lng'] != null ? double.parse(json['lng'].toString()) : null,
        level: json['level'] ?? 'beginner',
        studyTime: json['study_time'] as String?,
        studyStyle: json['study_style'] as String?,
        streak: json['streak'] ?? 0,
        isPublic: json['is_public'] == null
            ? true
            : (json['is_public'] == true || json['is_public'] == 1),
        isPro: json['is_pro'] == true || json['is_pro'] == 1,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'avatar_url': avatarUrl,
        'phone': phone,
        'exam': exam,
        'target_year': targetYear,
        'city': city,
        'area': area,
        'lat': lat,
        'lng': lng,
        'level': level,
        'study_time': studyTime,
        'study_style': studyStyle,
        'streak': streak,
        'is_public': isPublic,
        'is_pro': isPro,
      };

  UserModel copyWith({
    String? name,
    String? avatarUrl,
    String? exam,
    int? targetYear,
    String? city,
    String? area,
    double? lat,
    double? lng,
    String? level,
    String? studyTime,
    String? studyStyle,
    int? streak,
    bool? isPublic,
  }) =>
      UserModel(
        id: id,
        name: name ?? this.name,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        phone: phone,
        exam: exam ?? this.exam,
        targetYear: targetYear ?? this.targetYear,
        city: city ?? this.city,
        area: area ?? this.area,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        level: level ?? this.level,
        studyTime: studyTime ?? this.studyTime,
        studyStyle: studyStyle ?? this.studyStyle,
        streak: streak ?? this.streak,
        isPublic: isPublic ?? this.isPublic,
        isPro: isPro,
      );
}
