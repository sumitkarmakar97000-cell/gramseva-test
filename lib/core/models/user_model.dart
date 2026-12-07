import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  static const List<String> gpTeamRoles = [
    'supervisor',
    'member',
    'pradhan',
    'office_staff',
    'user',
  ];

  final String uid;
  final String userId;
  final String userName;
  final String role; // 'super_admin', 'admin', 'pradhan', 'office_staff', 'supervisor', 'member', 'user'
  final String panchayatId;
  final String panchayatCode;
  final String panchayatName;
  final String assignedSansad; // Optional Sansad/Village scope for Member/Supervisor
  final bool isActive;
  final int selectedCount;
  final bool isSubmitted;
  final DateTime? createdAt;

  UserModel({
    required this.uid,
    required this.userId,
    required this.userName,
    required this.role,
    this.panchayatId = '',
    this.panchayatCode = '',
    this.panchayatName = '',
    this.assignedSansad = '',
    required this.isActive,
    this.selectedCount = 0,
    this.isSubmitted = false,
    this.createdAt,
  });

  bool get isSuperAdmin => role == 'super_admin';
  bool get isGpAdmin => role == 'admin';
  bool get isPradhan => role == 'pradhan';
  bool get isOfficeStaff => role == 'office_staff';
  bool get isSupervisor => role == 'supervisor';
  bool get isMember => role == 'member';
  bool get canManageOfficeSchemes =>
      role == 'admin' || role == 'office_staff';

  String get roleDisplayLabel {
    switch (role) {
      case 'super_admin':
        return 'Super Admin';
      case 'admin':
        return 'GP Admin';
      case 'pradhan':
        return 'Panchayat Pradhan';
      case 'office_staff':
        return 'Office Staff';
      case 'supervisor':
        return 'VB-G RAM-G Supervisor';
      case 'member':
        return 'Panchayat Member';
      default:
        return 'Field Staff';
    }
  }

  factory UserModel.fromMap(Map<String, dynamic> map, String docId) {
    return UserModel(
      uid: docId,
      userId: (map['userId'] ?? '').toString(),
      userName: (map['userName'] ?? '').toString(),
      role: (map['role'] ?? 'user').toString().trim().toLowerCase(),
      panchayatId: (map['panchayatId'] ?? '').toString(),
      panchayatCode: (map['panchayatCode'] ?? '').toString(),
      panchayatName: (map['panchayatName'] ?? '').toString(),
      assignedSansad: (map['assignedSansad'] ?? '').toString(),
      isActive: map['isActive'] != false,
      selectedCount: map['selectedCount'] is num
          ? (map['selectedCount'] as num).toInt()
          : int.tryParse(map['selectedCount']?.toString() ?? '0') ?? 0,
      isSubmitted: map['isSubmitted'] ?? false,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'userId': userId,
      'userName': userName,
      'role': role,
      'panchayatId': panchayatId,
      'panchayatCode': panchayatCode,
      'panchayatName': panchayatName,
      if (assignedSansad.isNotEmpty) 'assignedSansad': assignedSansad,
      'isActive': isActive,
      'selectedCount': selectedCount,
      'isSubmitted': isSubmitted,
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
    };
  }
}
