import 'package:cloud_firestore/cloud_firestore.dart';

class PanchayatModel {
  final String id; // Normalized lowercase GP code (e.g., 'kazigram')
  final String code; // Uppercase GP code (e.g., 'KAZIGRAM')
  final String name;
  final String block;
  final String district;
  final String state;
  final String planType; // 'trial', 'basic', 'standard', 'pro'
  final String subscriptionStatus; // 'active', 'expired', 'suspended'
  final bool isActive;
  final int maxUsers;
  final int masterVersion;
  final String activeBatchId;
  final String activeBatchName;
  final DateTime? startDate;
  final DateTime? expiryDate;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  PanchayatModel({
    required this.id,
    required this.code,
    required this.name,
    this.block = '',
    this.district = '',
    this.state = 'West Bengal',
    this.planType = 'trial',
    this.subscriptionStatus = 'active',
    this.isActive = true,
    this.maxUsers = 30,
    this.masterVersion = 1,
    this.activeBatchId = '',
    this.activeBatchName = '',
    this.startDate,
    this.expiryDate,
    this.createdAt,
    this.updatedAt,
  });

  bool get isExpired {
    if (expiryDate == null) return false;
    return DateTime.now().isAfter(expiryDate!);
  }

  bool get isSubscriptionValid {
    return isActive && subscriptionStatus == 'active' && !isExpired;
  }

  int get daysRemaining {
    if (expiryDate == null) return 365;
    final diff = expiryDate!.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff;
  }

  String get effectiveBatchId =>
      activeBatchId.isEmpty ? 'default' : activeBatchId;

  String get effectiveBatchName =>
      activeBatchName.isEmpty ? 'General Demand Batch' : activeBatchName;

  int get effectiveMaxUsers =>
      (planType != 'trial' && maxUsers < 30) ? 30 : maxUsers;

  static int _parseInt(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value == null) return fallback;
    return int.tryParse(value.toString()) ?? fallback;
  }

  factory PanchayatModel.fromMap(Map<String, dynamic> map, String docId) {
    return PanchayatModel(
      id: docId,
      code: (map['code'] ?? docId).toString().toUpperCase(),
      name: (map['name'] ?? '').toString(),
      block: (map['block'] ?? '').toString(),
      district: (map['district'] ?? '').toString(),
      state: (map['state'] ?? 'West Bengal').toString(),
      planType: (map['planType'] ?? 'trial').toString(),
      subscriptionStatus: (map['subscriptionStatus'] ?? 'active').toString(),
      isActive: map['isActive'] ?? true,
      maxUsers: _parseInt(map['maxUsers'], 30),
      masterVersion: _parseInt(map['masterVersion'], 1),
      activeBatchId: (map['activeBatchId'] ?? '').toString(),
      activeBatchName: (map['activeBatchName'] ?? '').toString(),
      startDate: (map['startDate'] as Timestamp?)?.toDate(),
      expiryDate: (map['expiryDate'] as Timestamp?)?.toDate(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'code': code.trim().toUpperCase(),
      'name': name.trim(),
      'block': block.trim(),
      'district': district.trim(),
      'state': state.trim(),
      'planType': planType,
      'subscriptionStatus': subscriptionStatus,
      'isActive': isActive,
      'maxUsers': maxUsers,
      'masterVersion': masterVersion,
      'activeBatchId': activeBatchId,
      'activeBatchName': activeBatchName,
      'startDate': startDate != null
          ? Timestamp.fromDate(startDate!)
          : FieldValue.serverTimestamp(),
      'expiryDate': expiryDate != null ? Timestamp.fromDate(expiryDate!) : null,
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
