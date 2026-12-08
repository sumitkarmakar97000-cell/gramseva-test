import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentMonitoringModel {
  final String id;
  final String schemeCode;
  final String wagelistNumber;
  final String wagelistAmount;
  final String ftoNumber;
  final String ftoAmount;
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
    this.wagelistAmount = '',
    required this.ftoNumber,
    this.ftoAmount = '',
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

  static double? parseAmount(String raw) {
    final clean = raw.replaceAll(',', '').replaceAll('₹', '').trim();
    if (clean.isEmpty) return null;
    return double.tryParse(clean);
  }

  double? get wagelistAmountValue => parseAmount(wagelistAmount);
  double? get ftoAmountValue => parseAmount(ftoAmount);

  bool get hasBothAmounts =>
      wagelistAmountValue != null && ftoAmountValue != null;

  double? get amountDifference {
    final w = wagelistAmountValue;
    final f = ftoAmountValue;
    if (w == null || f == null) return null;
    return w - f;
  }

  bool get isAmountMatched {
    final diff = amountDifference;
    if (diff == null) return false;
    return diff.abs() < 0.01;
  }

  bool matchesQuery(String lowerQuery) {
    if (lowerQuery.isEmpty) return true;
    return schemeCode.toLowerCase().contains(lowerQuery) ||
        wagelistNumber.toLowerCase().contains(lowerQuery) ||
        wagelistAmount.toLowerCase().contains(lowerQuery) ||
        ftoNumber.toLowerCase().contains(lowerQuery) ||
        ftoAmount.toLowerCase().contains(lowerQuery) ||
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
      wagelistAmount: (map['wagelistAmount'] ?? '').toString(),
      ftoNumber: (map['ftoNumber'] ?? '').toString(),
      ftoAmount: (map['ftoAmount'] ?? '').toString(),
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
      'wagelistAmount': wagelistAmount.trim(),
      'ftoNumber': ftoNumber.trim(),
      'ftoAmount': ftoAmount.trim(),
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
