import 'package:cloud_firestore/cloud_firestore.dart';

class JobCardStatusEntry {
  final String sNo;
  final String village;
  final String headOfHousehold;
  final String caste;
  final String applicantName;
  final String fatherOrHusbandName;
  final String gender;
  final String jobCardNumber;
  final String issueDate;
  final String status;
  final String aadhaarSeeded;
  final String abpsEnabled;

  // Precomputed lowercase blob for fast filtering across 15k+ rows
  late final String _searchBlob = [
    jobCardNumber,
    applicantName,
    headOfHousehold,
    fatherOrHusbandName,
    village,
    caste,
    status,
  ].join(' ').toLowerCase();

  JobCardStatusEntry({
    this.sNo = '',
    this.village = '',
    this.headOfHousehold = '',
    this.caste = '',
    required this.applicantName,
    this.fatherOrHusbandName = '',
    this.gender = '',
    required this.jobCardNumber,
    this.issueDate = '',
    this.status = '',
    this.aadhaarSeeded = '',
    this.abpsEnabled = '',
  });

  bool matchesQuery(String lowerQuery) {
    if (lowerQuery.isEmpty) return true;
    return _searchBlob.contains(lowerQuery);
  }

  String get normalizedStatus => status.trim().toLowerCase();

  bool get isKycDone {
    final s = normalizedStatus;
    return s.contains('kyc done') || s == 'active' || s == 'done';
  }

  bool get isKycPending {
    final s = normalizedStatus;
    return s.contains('pending');
  }

  bool get isDeleted {
    final s = normalizedStatus;
    return s.contains('deleted') || s.contains('cancel');
  }

  Map<String, dynamic> toCompactMap() {
    final map = <String, dynamic>{
      'jc': jobCardNumber,
      'n': applicantName,
    };
    if (sNo.isNotEmpty) map['sn'] = sNo;
    if (village.isNotEmpty) map['v'] = village;
    if (headOfHousehold.isNotEmpty) map['hh'] = headOfHousehold;
    if (caste.isNotEmpty) map['c'] = caste;
    if (fatherOrHusbandName.isNotEmpty) map['fh'] = fatherOrHusbandName;
    if (gender.isNotEmpty) map['g'] = gender;
    if (issueDate.isNotEmpty) map['dt'] = issueDate;
    if (status.isNotEmpty) map['st'] = status;
    if (aadhaarSeeded.isNotEmpty) map['aa'] = aadhaarSeeded;
    if (abpsEnabled.isNotEmpty) map['ab'] = abpsEnabled;
    return map;
  }

  factory JobCardStatusEntry.fromCompactMap(Map<String, dynamic> map) {
    return JobCardStatusEntry(
      sNo: (map['sn'] ?? '').toString(),
      village: (map['v'] ?? '').toString(),
      headOfHousehold: (map['hh'] ?? '').toString(),
      caste: (map['c'] ?? '').toString(),
      applicantName: (map['n'] ?? '').toString(),
      fatherOrHusbandName: (map['fh'] ?? '').toString(),
      gender: (map['g'] ?? '').toString(),
      jobCardNumber: (map['jc'] ?? '').toString(),
      issueDate: (map['dt'] ?? '').toString(),
      status: (map['st'] ?? '').toString(),
      aadhaarSeeded: (map['aa'] ?? '').toString(),
      abpsEnabled: (map['ab'] ?? '').toString(),
    );
  }
}

class JobCardStatusMeta {
  final int totalRecords;
  final int totalHouseholds;
  final int chunkCount;
  final int version;
  final String fileName;
  final String uploadedBy;
  final DateTime? uploadedAt;
  final Map<String, int> statusCounts;
  final List<String> villages;
  final bool hasAadhaarSheet;

  const JobCardStatusMeta({
    this.totalRecords = 0,
    this.totalHouseholds = 0,
    this.chunkCount = 0,
    this.version = 0,
    this.fileName = '',
    this.uploadedBy = '',
    this.uploadedAt,
    this.statusCounts = const {},
    this.villages = const [],
    this.hasAadhaarSheet = false,
  });

  static int _parseInt(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value == null) return fallback;
    return int.tryParse(value.toString()) ?? fallback;
  }

  factory JobCardStatusMeta.fromMap(Map<String, dynamic> map) {
    final rawCounts = map['statusCounts'];
    final counts = <String, int>{};
    if (rawCounts is Map) {
      rawCounts.forEach((k, v) {
        counts[k.toString()] = _parseInt(v, 0);
      });
    }

    final rawVillages = map['villages'];
    final villages = <String>[];
    if (rawVillages is List) {
      for (final v in rawVillages) {
        final s = v.toString().trim();
        if (s.isNotEmpty) villages.add(s);
      }
    }

    return JobCardStatusMeta(
      totalRecords: _parseInt(map['totalRecords'], 0),
      totalHouseholds: _parseInt(map['totalHouseholds'], 0),
      chunkCount: _parseInt(map['chunkCount'], 0),
      version: _parseInt(map['version'], 0),
      fileName: (map['fileName'] ?? '').toString(),
      uploadedBy: (map['uploadedBy'] ?? '').toString(),
      uploadedAt: (map['uploadedAt'] as Timestamp?)?.toDate(),
      statusCounts: counts,
      villages: villages,
      hasAadhaarSheet: map['hasAadhaarSheet'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'totalRecords': totalRecords,
      'totalHouseholds': totalHouseholds,
      'chunkCount': chunkCount,
      'version': version,
      'fileName': fileName,
      'uploadedBy': uploadedBy,
      'uploadedAt': FieldValue.serverTimestamp(),
      'statusCounts': statusCounts,
      'villages': villages,
      'hasAadhaarSheet': hasAadhaarSheet,
    };
  }
}
