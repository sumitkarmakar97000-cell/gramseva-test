import 'package:cloud_firestore/cloud_firestore.dart';

class JobCardModel {
  final String id; // Normalized Job Card + Name doc ID
  final String jobCardNumber;
  final String name;
  final String sansad; // Optional Sansad / Booth / Village
  final DateTime? createdAt;
  final DateTime? updatedAt;

  JobCardModel({
    required this.id,
    required this.jobCardNumber,
    required this.name,
    this.sansad = '',
    this.createdAt,
    this.updatedAt,
  });

  factory JobCardModel.fromMap(Map<String, dynamic> map, String docId) {
    return JobCardModel(
      id: docId,
      jobCardNumber: (map['jobCardNumber'] ?? docId).toString(),
      name: (map['name'] ?? '').toString(),
      sansad: (map['sansad'] ?? '').toString(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'jobCardNumber': jobCardNumber,
      'name': name,
      'sansad': sansad,
      'searchKey':
          '${jobCardNumber.toLowerCase()} ${name.toLowerCase()} ${sansad.toLowerCase()}',
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toCacheJson() {
    return {
      'id': id,
      'jobCardNumber': jobCardNumber,
      'name': name,
      'sansad': sansad,
    };
  }

  factory JobCardModel.fromCacheJson(Map<String, dynamic> json) {
    return JobCardModel(
      id: (json['id'] ?? '').toString(),
      jobCardNumber: (json['jobCardNumber'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      sansad: (json['sansad'] ?? '').toString(),
    );
  }
}
