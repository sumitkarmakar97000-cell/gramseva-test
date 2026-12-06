import 'package:cloud_firestore/cloud_firestore.dart';

class SchemeModel {
  final String id;
  final String title;
  final String description;
  final bool isActive;
  final DateTime? createdAt;

  SchemeModel({
    required this.id,
    required this.title,
    this.description = '',
    this.isActive = true,
    this.createdAt,
  });

  factory SchemeModel.fromMap(Map<String, dynamic> map, String docId) {
    return SchemeModel(
      id: docId,
      title: (map['title'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      isActive: map['isActive'] ?? true,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title.trim(),
      'description': description.trim(),
      'isActive': isActive,
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
    };
  }
}

class SchemeApplicationModel {
  final String id;
  final String schemeId;
  final String schemeTitle;
  final String applicantName;
  final String jobCardNumber;
  final String phone;
  final String sansad;
  final String remarks;
  final String status; // 'pending', 'approved', 'rejected'
  final String submittedByUid;
  final String submittedByUserId;
  final String submittedByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  SchemeApplicationModel({
    required this.id,
    required this.schemeId,
    required this.schemeTitle,
    required this.applicantName,
    this.jobCardNumber = '',
    this.phone = '',
    this.sansad = '',
    this.remarks = '',
    this.status = 'pending',
    required this.submittedByUid,
    required this.submittedByUserId,
    this.submittedByName = '',
    this.createdAt,
    this.updatedAt,
  });

  factory SchemeApplicationModel.fromMap(
      Map<String, dynamic> map, String docId) {
    return SchemeApplicationModel(
      id: docId,
      schemeId: (map['schemeId'] ?? '').toString(),
      schemeTitle: (map['schemeTitle'] ?? '').toString(),
      applicantName: (map['applicantName'] ?? '').toString(),
      jobCardNumber: (map['jobCardNumber'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      sansad: (map['sansad'] ?? '').toString(),
      remarks: (map['remarks'] ?? '').toString(),
      status: (map['status'] ?? 'pending').toString(),
      submittedByUid: (map['submittedByUid'] ?? '').toString(),
      submittedByUserId: (map['submittedByUserId'] ?? '').toString(),
      submittedByName: (map['submittedByName'] ?? '').toString(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'schemeId': schemeId,
      'schemeTitle': schemeTitle,
      'applicantName': applicantName.trim(),
      'jobCardNumber': jobCardNumber.trim(),
      'phone': phone.trim(),
      'sansad': sansad.trim(),
      'remarks': remarks.trim(),
      'status': status,
      'submittedByUid': submittedByUid,
      'submittedByUserId': submittedByUserId,
      'submittedByName': submittedByName,
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
