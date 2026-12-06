import 'package:cloud_firestore/cloud_firestore.dart';

class ActivityLogModel {
  final String id;
  final String action;
  final String details;
  final String actorUserId;
  final String actorName;
  final DateTime? createdAt;

  ActivityLogModel({
    required this.id,
    required this.action,
    required this.details,
    required this.actorUserId,
    this.actorName = '',
    this.createdAt,
  });

  factory ActivityLogModel.fromMap(Map<String, dynamic> map, String docId) {
    return ActivityLogModel(
      id: docId,
      action: (map['action'] ?? '').toString(),
      details: (map['details'] ?? '').toString(),
      actorUserId: (map['actorUserId'] ?? '').toString(),
      actorName: (map['actorName'] ?? '').toString(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'action': action,
      'details': details,
      'actorUserId': actorUserId,
      'actorName': actorName,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
