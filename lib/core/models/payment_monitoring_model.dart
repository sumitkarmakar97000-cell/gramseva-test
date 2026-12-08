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

  String get wagelistGroupKey =>
      '${schemeCode.trim().toLowerCase()}||${wagelistNumber.trim().toLowerCase()}';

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

class WagelistGroupSummary {
  final String groupKey;
  final String schemeCode;
  final String wagelistNumber;
  final List<PaymentMonitoringModel> rows;
  final double? wagelistAmount;
  final double ftoTotalAmount;
  final bool hasAnyFtoAmount;
  final bool hasConflictingWagelistAmounts;

  const WagelistGroupSummary({
    required this.groupKey,
    required this.schemeCode,
    required this.wagelistNumber,
    required this.rows,
    required this.wagelistAmount,
    required this.ftoTotalAmount,
    required this.hasAnyFtoAmount,
    required this.hasConflictingWagelistAmounts,
  });

  bool get canCompare =>
      wagelistAmount != null &&
      hasAnyFtoAmount &&
      !hasConflictingWagelistAmounts;

  double? get difference =>
      canCompare ? (wagelistAmount! - ftoTotalAmount) : null;

  bool get isMatched => canCompare && difference!.abs() < 0.01;

  int get ftoCount => rows.length;

  static Map<String, WagelistGroupSummary> groupRecords(
      List<PaymentMonitoringModel> records) {
    final Map<String, List<PaymentMonitoringModel>> grouped = {};
    for (final r in records) {
      grouped.putIfAbsent(r.wagelistGroupKey, () => []).add(r);
    }

    final Map<String, WagelistGroupSummary> result = {};
    grouped.forEach((key, rows) {
      double? wlAmount;
      bool conflict = false;
      double ftoSum = 0;
      bool hasFto = false;

      for (final r in rows) {
        final w = r.wagelistAmountValue;
        if (w != null) {
          if (wlAmount == null) {
            wlAmount = w;
          } else if ((wlAmount - w).abs() >= 0.01) {
            conflict = true;
          }
        }
        final f = r.ftoAmountValue;
        if (f != null) {
          ftoSum += f;
          hasFto = true;
        }
      }

      result[key] = WagelistGroupSummary(
        groupKey: key,
        schemeCode: rows.first.schemeCode,
        wagelistNumber: rows.first.wagelistNumber,
        rows: rows,
        wagelistAmount: wlAmount,
        ftoTotalAmount: ftoSum,
        hasAnyFtoAmount: hasFto,
        hasConflictingWagelistAmounts: conflict,
      );
    });
    return result;
  }
}
