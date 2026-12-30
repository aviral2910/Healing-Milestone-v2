enum UserRole {
  member,
  healthcareProfessional,
  organization,
}

UserRole parseUserRole(dynamic role) {
  if (role is UserRole) return role;
  if (role == null) return UserRole.member;
  final normalized = role.toString().trim().toLowerCase();
  if (normalized.contains('healthcareprofessional') ||
      normalized.contains('healthcare_professional') ||
      normalized == 'doctor') {
    return UserRole.healthcareProfessional;
  }
  if (normalized.contains('organi') || normalized == 'org') {
    return UserRole.organization;
  }
  return UserRole.member;
}

class UserModel {
  final String userId;
  final String email;
  final String? phoneNumber;
  final List<String> likedStories;
  final List<String> bookmarkedStories;
  final List<String> taggedStories;
  final List<String> comments;
  final List<String> ownStories;
  final bool isVerified;
  final String? profilePicture;
  final int followersCount;
  final int followingCount;
  final List<String> followersList;
  final List<String> followingList;
  final String displayName;
  final String? username;
  final String? bio;
  final UserRole role;
  
  // Professional fields
  final String? specialty;
  final String? licenseNumber;
  
  // Organization fields
  final String? services;
  final String? registrationNumber;
  
  final bool appliedForVerification;
  final String status; // 'active', 'suspended', 'banned'
  final int gratitudeScore;
  final String hydrationStatus; // 'fresh', 'thirsty', 'dry'
  final bool wateredToday;
  final int daysSinceWatered;
  final List<String> interests;

  UserModel({
    required this.userId,
    required this.email,
    required this.displayName,
    this.username,
    this.bio,
    this.role = UserRole.member,
    this.phoneNumber,
    this.likedStories = const [],
    this.bookmarkedStories = const [],
    this.taggedStories = const [],
    this.comments = const [],
    this.ownStories = const [],
    this.isVerified = false,
    this.profilePicture,
    this.followersCount = 0,
    this.followingCount = 0,
    this.followersList = const [],
    this.followingList = const [],
    this.specialty,
    this.licenseNumber,
    this.services,
    this.registrationNumber,
    this.appliedForVerification = false,
    this.status = 'active',
    this.gratitudeScore = 20,
    this.hydrationStatus = 'fresh',
    this.wateredToday = false,
    this.daysSinceWatered = 0,
    this.interests = const [],
  });

  UserModel copyWith({
    String? userId,
    String? email,
    String? phoneNumber,
    List<String>? likedStories,
    List<String>? bookmarkedStories,
    List<String>? taggedStories,
    List<String>? comments,
    List<String>? ownStories,
    bool? isVerified,
    String? profilePicture,
    int? followersCount,
    int? followingCount,
    List<String>? followersList,
    List<String>? followingList,
    String? displayName,
    String? username,
    String? bio,
    UserRole? role,
    String? specialty,
    String? licenseNumber,
    String? services,
    String? registrationNumber,
    bool? appliedForVerification,
    String? status,
    int? gratitudeScore,
    String? hydrationStatus,
    bool? wateredToday,
    int? daysSinceWatered,
    List<String>? interests,
  }) {
    return UserModel(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      bio: bio ?? this.bio,
      role: role ?? this.role,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      likedStories: likedStories ?? this.likedStories,
      bookmarkedStories: bookmarkedStories ?? this.bookmarkedStories,
      taggedStories: taggedStories ?? this.taggedStories,
      comments: comments ?? this.comments,
      ownStories: ownStories ?? this.ownStories,
      isVerified: isVerified ?? this.isVerified,
      profilePicture: profilePicture ?? this.profilePicture,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
      followersList: followersList ?? this.followersList,
      followingList: followingList ?? this.followingList,
      specialty: specialty ?? this.specialty,
      licenseNumber: licenseNumber ?? this.licenseNumber,
      services: services ?? this.services,
      registrationNumber: registrationNumber ?? this.registrationNumber,
      appliedForVerification: appliedForVerification ?? this.appliedForVerification,
      status: status ?? this.status,
      gratitudeScore: gratitudeScore ?? this.gratitudeScore,
      hydrationStatus: hydrationStatus ?? this.hydrationStatus,
      wateredToday: wateredToday ?? this.wateredToday,
      daysSinceWatered: daysSinceWatered ?? this.daysSinceWatered,
      interests: interests ?? this.interests,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'email': email,
      'phoneNumber': phoneNumber,
      'likedStories': likedStories,
      'bookmarkedStories': bookmarkedStories,
      'taggedStories': taggedStories,
      'comments': comments,
      'ownStories': ownStories,
      'isVerified': isVerified,
      'profilePicture': profilePicture,
      'followersCount': followersCount,
      'followingCount': followingCount,
      'followersList': followersList,
      'followingList': followingList,
      'displayName': displayName,
      'username': username,
      'bio': bio,
      'role': role.name,
      'specialty': specialty,
      'licenseNumber': licenseNumber,
      'services': services,
      'registrationNumber': registrationNumber,
      'appliedForVerification': appliedForVerification,
      'status': status,
      'gratitudeScore': gratitudeScore,
      'hydrationStatus': hydrationStatus,
      'wateredToday': wateredToday,
      'daysSinceWatered': daysSinceWatered,
      'interests': interests,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      userId: map['id'] ?? map['userId'] ?? map['user_id'] ?? '',
      email: map['email'] ?? '',
      phoneNumber: map['phoneNumber'] ?? map['phone_number'],
      likedStories: List<String>.from(map['likedStories'] ?? map['liked_stories'] ?? []),
      bookmarkedStories: List<String>.from(map['bookmarkedStories'] ?? map['bookmarked_stories'] ?? []),
      taggedStories: List<String>.from(map['taggedStories'] ?? map['tagged_stories'] ?? []),
      comments: List<String>.from(map['comments'] ?? []),
      ownStories: List<String>.from(map['ownStories'] ?? map['own_stories'] ?? []),
      isVerified: map['isVerified'] ?? map['is_verified'] ?? false,
      profilePicture: map['profilePicture'] ?? map['profile_picture'],
      followersCount: (map['followersCount'] ?? map['followers_count'])?.toInt() ?? 0,
      followingCount: (map['followingCount'] ?? map['following_count'])?.toInt() ?? 0,
      followersList: List<String>.from(map['followersList'] ?? map['followers_list'] ?? []),
      followingList: List<String>.from(map['followingList'] ?? map['following_list'] ?? []),
      displayName: map['displayName'] ?? map['display_name'] ?? '',
      username: map['username'],
      bio: map['bio'],
      role: parseUserRole(map['role']),
      specialty: map['specialty'],
      licenseNumber: map['licenseNumber'] ?? map['license_number'],
      services: map['services'],
      registrationNumber: map['registrationNumber'] ?? map['registration_number'],
      appliedForVerification: map['appliedForVerification'] ?? map['applied_for_verification'] ?? false,
      status: map['status'] ?? 'active',
      gratitudeScore: map['gratitudeScore'] ?? map['gratitude_score'] ?? 20,
      hydrationStatus: map['hydrationStatus'] ?? map['hydration_status'] ?? 'fresh',
      wateredToday: map['wateredToday'] ?? map['watered_today'] ?? false,
      daysSinceWatered: (map['daysSinceWatered'] ?? map['days_since_watered'])?.toInt() ?? 0,
      interests: List<String>.from(map['interests'] ?? []),
    );
  }
}
