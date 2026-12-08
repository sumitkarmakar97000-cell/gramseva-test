import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentMonitoringModel {
  final String id;
  final String schemeCode;
  final String wagelistNumber;
  final String ftoNumber;
  final String ftoDate;
  final String ftoSanctionNumber;
  final bool hasFtoCopy;
  final String ftoFileName;
  final String ftoMimeType;
  final String createdByUid;
  final String createdByUserId;
  final String createdByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  PaymentMonitoringModel({
    required this.id,
    required this.schemeCode,
    required this.wagelistNumber,
    required this.ftoNumber,
    required this.ftoDate,
    this.ftoSanctionNumber = '',
    this.hasFtoCopy = false,
    this.ftoFileName = '',
    this.ftoMimeType = '',
    this.createdByUid = '',
    this.createdByUserId = '',
    this.createdByName = '',
    this.createdAt,
    this.updatedAt,
  });

  bool matchesQuery(String lowerQuery) {
    if (lowerQuery.isEmpty) return true;
    return schemeCode.toLowerCase().contains(lowerQuery) ||
        wagelistNumber.toLowerCase().contains(lowerQuery) ||
        ftoNumber.toLowerCase().contains(lowerQuery) ||
        ftoDate.toLowerCase().contains(lowerQuery) ||
        ftoSanctionNumber.toLowerCase().contains(lowerQuery) ||
        ftoFileName.toLowerCase().contains(lowerQuery);
  }

  factory PaymentMonitoringModel.fromMap(
      Map<String, dynamic> map, String docId) {
    return PaymentMonitoringModel(
      id: docId,
      schemeCode: (map['schemeCode'] ?? '').toString(),
      wagelistNumber: (map['wagelistNumber'] ?? '').toString(),
      ftoNumber: (map['ftoNumber'] ?? '').toString(),
      ftoDate: (map['ftoDate'] ?? '').toString(),
      ftoSanctionNumber: (map['ftoSanctionNumber'] ?? '').toString(),
      hasFtoCopy: map['hasFtoCopy'] == true,
      ftoFileName: (map['ftoFileName'] ?? '').toString(),
      ftoMimeType: (map['ftoMimeType'] ?? '').toString(),
      createdByUid: (map['createdByUid'] ?? '').toString(),
      createdByUserId: (map['createdByUserId'] ?? '').toString(),
      createdByName: (map['createdByName'] ?? '').toString(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap({bool isNew = false}) {
    return {
      'schemeCode': schemeCode.trim(),
      'wagelistNumber': wagelistNumber.trim(),
      'ftoNumber': ftoNumber.trim(),
      'ftoDate': ftoDate.trim(),
      'ftoSanctionNumber': ftoSanctionNumber.trim(),
      'hasFtoCopy': hasFtoCopy,
      'ftoFileName': ftoFileName.trim(),
      'ftoMimeType': ftoMimeType.trim(),
      'createdByUid': createdByUid,
      'createdByUserId': createdByUserId,
      'createdByName': createdByName,
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
