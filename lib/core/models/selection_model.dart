import 'package:cloud_firestore/cloud_firestore.dart';

class SelectionModel {
  final String id; // {uid}_{normalizedCardId}
  final String uid;
  final String userId;
  final String userName;
  final String panchayatId;
  final String jobCardNumber;
  final String name;
  final bool isSubmitted;
  final DateTime? selectedAt;
  final DateTime? submittedAt;

  SelectionModel({
    required this.id,
    required this.uid,
    required this.userId,
    this.userName = '',
    this.panchayatId = '',
    required this.jobCardNumber,
    required this.name,
    this.isSubmitted = false,
    this.selectedAt,
    this.submittedAt,
  });

  factory SelectionModel.fromMap(Map<String, dynamic> map, String docId) {
    return SelectionModel(
      id: docId,
      uid: (map['uid'] ?? '').toString(),
      userId: (map['userId'] ?? '').toString(),
      userName: (map['userName'] ?? '').toString(),
      panchayatId: (map['panchayatId'] ?? '').toString(),
      jobCardNumber: (map['jobCardNumber'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      isSubmitted: map['isSubmitted'] ?? false,
      selectedAt: (map['selectedAt'] as Timestamp?)?.toDate(),
      submittedAt: (map['submittedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'userId': userId,
      'userName': userName,
      'panchayatId': panchayatId,
      'jobCardNumber': jobCardNumber,
      'name': name,
      'isSubmitted': isSubmitted,
      'selectedAt': FieldValue.serverTimestamp(),
      if (isSubmitted) 'submittedAt': FieldValue.serverTimestamp(),
    };
  }
}
