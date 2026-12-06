import 'package:cloud_firestore/cloud_firestore.dart';

class DemandBatchModel {
  final String id;
  final String name;
  final String financialYear;
  final String status; // 'open' or 'closed'
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? closedAt;

  DemandBatchModel({
    required this.id,
    required this.name,
    required this.financialYear,
    this.status = 'open',
    this.createdBy = '',
    this.createdAt,
    this.closedAt,
  });

  bool get isOpen => status == 'open';

  factory DemandBatchModel.fromMap(Map<String, dynamic> map, String docId) {
    return DemandBatchModel(
      id: docId,
      name: (map['name'] ?? '').toString(),
      financialYear: (map['financialYear'] ?? '').toString(),
      status: (map['status'] ?? 'open').toString(),
      createdBy: (map['createdBy'] ?? '').toString(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      closedAt: (map['closedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name.trim(),
      'financialYear': financialYear.trim(),
      'status': status,
      'createdBy': createdBy,
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
      if (closedAt != null) 'closedAt': Timestamp.fromDate(closedAt!),
    };
  }
}
