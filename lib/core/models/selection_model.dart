import 'package:cloud_firestore/cloud_firestore.dart';

class SelectionModel {
  final String id; // {batchId}_{uid}_{normalizedCardId}
  final String uid;
  final String userId;
  final String userName;
  final String panchayatId;
  final String batchId;
  final String batchName;
  final String jobCardNumber;
  final String name;
  final String sansad;
  final bool isSubmitted;
  final DateTime? selectedAt;
  final DateTime? submittedAt;

  SelectionModel({
    required this.id,
    required this.uid,
    required this.userId,
    this.userName = '',
    this.panchayatId = '',
    this.batchId = 'default',
    this.batchName = 'General Demand Batch',
    required this.jobCardNumber,
    required this.name,
    this.sansad = '',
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
      batchId: (map['batchId'] ?? 'default').toString(),
      batchName: (map['batchName'] ?? 'General Demand Batch').toString(),
      jobCardNumber: (map['jobCardNumber'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      sansad: (map['sansad'] ?? '').toString(),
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
      'batchId': batchId,
      'batchName': batchName,
      'jobCardNumber': jobCardNumber,
      'name': name,
      'sansad': sansad,
      'isSubmitted': isSubmitted,
      'selectedAt': FieldValue.serverTimestamp(),
      if (isSubmitted) 'submittedAt': FieldValue.serverTimestamp(),
    };
  }
}
