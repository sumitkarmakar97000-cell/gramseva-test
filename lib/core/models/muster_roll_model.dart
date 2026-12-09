import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

enum MusterT8Bucket {
  running,
  withinT8,
  overdue,
}

class MusterRollRow {
  final String district;
  final String block;
  final String gp;
  final String implementingAgency;
  final String projectName;
  final String projectCode;
  final String emrNo;
  final String dateFrom;
  final String dateTo;
  final String dateRangeRaw;

  const MusterRollRow({
    required this.district,
    required this.block,
    required this.gp,
    required this.implementingAgency,
    required this.projectName,
    required this.projectCode,
    required this.emrNo,
    required this.dateFrom,
    required this.dateTo,
    required this.dateRangeRaw,
  });

  static String _norm(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');

  static String _normMr(String value) {
    final cleaned = _norm(value);
    final noLeadingZeros = cleaned.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    return noLeadingZeros;
  }

  /// Exact composite key used for comparing Issued vs Filled / Zero-attendance.
  String get matchKey {
    final code = _norm(projectCode);
    final mr = _normMr(emrNo);
    final dates = _norm(dateRangeRaw);
    if (code.isNotEmpty) {
      return '$code|$mr|$dates';
    }
    return '$mr|$dates|${_norm(projectName)}';
  }

  /// Secondary fallback key (Work Code + E-MR No.) in case date strings differ.
  String get fallbackMatchKey {
    final code = _norm(projectCode);
    final mr = _normMr(emrNo);
    return code.isNotEmpty ? '$code|$mr' : '$mr|${_norm(projectName)}';
  }

  DateTime? get parsedDateFrom => parseDateString(dateFrom);

  DateTime? get parsedDateTo => parseDateString(dateTo);

  /// T+8 deadline = Muster End Date (DateTo) + 8 days.
  DateTime? get t8DueDate => parsedDateTo?.add(const Duration(days: 8));

  String get t8DueDateFormatted {
    final due = t8DueDate;
    if (due == null) return '-';
    return DateFormat('dd/MM/yyyy').format(due);
  }

  /// Calendar days elapsed since Muster End Date (DateTo).
  /// Negative means DateTo is still in the future (Muster Roll is running).
  int? daysSinceCloseAt([DateTime? reference]) {
    final end = parsedDateTo;
    if (end == null) return null;
    final ref = reference ?? DateTime.now();
    final refDate = DateTime(ref.year, ref.month, ref.day);
    final endDate = DateTime(end.year, end.month, end.day);
    return refDate.difference(endDate).inDays;
  }

  /// Days crossed beyond the T+8 window (`Today - (T + 8)`).
  int overdueDaysBeyondT8([DateTime? reference]) {
    final since = daysSinceCloseAt(reference);
    if (since == null || since <= 8) return 0;
    return since - 8;
  }

  /// Days remaining inside the T+8 window (`8 - (Today - T)`).
  int daysRemainingWithinT8([DateTime? reference]) {
    final since = daysSinceCloseAt(reference);
    if (since == null || since < 0 || since > 8) return 0;
    return 8 - since;
  }

  MusterT8Bucket bucketAt([DateTime? reference]) {
    final since = daysSinceCloseAt(reference);
    if (since == null || since < 0) return MusterT8Bucket.running;
    if (since <= 8) return MusterT8Bucket.withinT8;
    return MusterT8Bucket.overdue;
  }

  String statusLabelEn([DateTime? reference]) {
    final since = daysSinceCloseAt(reference);
    if (since == null) return 'Unknown Date';
    if (since < 0) return 'Running (${-since}d left)';
    if (since <= 8) return 'Within T+8 (T+$since)';
    return 'Overdue (${since - 8}d past T+8)';
  }

  static DateTime? parseDateString(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    for (final fmt in const [
      'dd/MM/yyyy',
      'd/M/yyyy',
      'dd-MM-yyyy',
      'd-M-yyyy',
      'yyyy-MM-dd',
      'yyyy/MM/dd',
    ]) {
      try {
        return DateFormat(fmt).parseStrict(s);
      } catch (_) {}
    }
    return null;
  }

  Map<String, dynamic> toCompactMap() {
    return {
      'd': district,
      'b': block,
      'g': gp,
      'a': implementingAgency,
      'pn': projectName,
      'pc': projectCode,
      'm': emrNo,
      'df': dateFrom,
      'dt': dateTo,
      'dr': dateRangeRaw,
    };
  }

  factory MusterRollRow.fromCompactMap(Map<String, dynamic> map) {
    return MusterRollRow(
      district: (map['d'] ?? '').toString(),
      block: (map['b'] ?? '').toString(),
      gp: (map['g'] ?? '').toString(),
      implementingAgency: (map['a'] ?? '').toString(),
      projectName: (map['pn'] ?? '').toString(),
      projectCode: (map['pc'] ?? '').toString(),
      emrNo: (map['m'] ?? '').toString(),
      dateFrom: (map['df'] ?? '').toString(),
      dateTo: (map['dt'] ?? '').toString(),
      dateRangeRaw: (map['dr'] ?? '').toString(),
    );
  }
}

class MusterPendingMeta {
  final int version;
  final int chunkCount;
  final int totalIssued;
  final int totalFilled;
  final int totalZeroAttendance;
  final int totalPending;
  final String issuedFileName;
  final String filledFileName;
  final String zeroFileName;
  final String panchayatLabel;
  final String financialYear;
  final String uploadedBy;
  final DateTime? uploadedAt;

  const MusterPendingMeta({
    required this.version,
    required this.chunkCount,
    required this.totalIssued,
    required this.totalFilled,
    required this.totalZeroAttendance,
    required this.totalPending,
    required this.issuedFileName,
    required this.filledFileName,
    required this.zeroFileName,
    required this.panchayatLabel,
    required this.financialYear,
    required this.uploadedBy,
    this.uploadedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'version': version,
      'chunkCount': chunkCount,
      'totalIssued': totalIssued,
      'totalFilled': totalFilled,
      'totalZeroAttendance': totalZeroAttendance,
      'totalPending': totalPending,
      'issuedFileName': issuedFileName,
      'filledFileName': filledFileName,
      'zeroFileName': zeroFileName,
      'panchayatLabel': panchayatLabel,
      'financialYear': financialYear,
      'uploadedBy': uploadedBy,
      'uploadedAt': FieldValue.serverTimestamp(),
    };
  }

  factory MusterPendingMeta.fromMap(Map<String, dynamic> map) {
    final ts = map['uploadedAt'];
    DateTime? parsedAt;
    if (ts is Timestamp) parsedAt = ts.toDate();
    if (ts is DateTime) parsedAt = ts;

    return MusterPendingMeta(
      version: (map['version'] as num?)?.toInt() ?? 1,
      chunkCount: (map['chunkCount'] as num?)?.toInt() ?? 0,
      totalIssued: (map['totalIssued'] as num?)?.toInt() ?? 0,
      totalFilled: (map['totalFilled'] as num?)?.toInt() ?? 0,
      totalZeroAttendance: (map['totalZeroAttendance'] as num?)?.toInt() ?? 0,
      totalPending: (map['totalPending'] as num?)?.toInt() ?? 0,
      issuedFileName: (map['issuedFileName'] ?? '').toString(),
      filledFileName: (map['filledFileName'] ?? '').toString(),
      zeroFileName: (map['zeroFileName'] ?? '').toString(),
      panchayatLabel: (map['panchayatLabel'] ?? '').toString(),
      financialYear: (map['financialYear'] ?? '').toString(),
      uploadedBy: (map['uploadedBy'] ?? '').toString(),
      uploadedAt: parsedAt,
    );
  }
}

class MusterWorkSummary {
  final String projectCode;
  final String projectName;
  final int pendingCount;
  final int overdueCount;
  final int maxDaysSinceClose;
  final int maxOverdueDays;
  final String earliestEndDate;

  const MusterWorkSummary({
    required this.projectCode,
    required this.projectName,
    required this.pendingCount,
    required this.overdueCount,
    required this.maxDaysSinceClose,
    required this.maxOverdueDays,
    required this.earliestEndDate,
  });

  static List<MusterWorkSummary> summarize(
    List<MusterRollRow> pendingRows, [
    DateTime? reference,
  ]) {
    final ref = reference ?? DateTime.now();
    final Map<String, List<MusterRollRow>> grouped = {};
    for (final row in pendingRows) {
      final key = row.projectCode.trim().isNotEmpty
          ? row.projectCode.trim()
          : row.projectName.trim();
      grouped.putIfAbsent(key, () => []).add(row);
    }

    final list = <MusterWorkSummary>[];
    for (final entry in grouped.entries) {
      final rows = entry.value;
      int overdue = 0;
      int maxSince = -99999;
      int maxOverdue = 0;
      DateTime? earliestDt;
      String earliestStr = '';

      for (final r in rows) {
        final since = r.daysSinceCloseAt(ref);
        if (since != null) {
          if (since > maxSince) maxSince = since;
          if (since > 8) {
            overdue++;
            if (since - 8 > maxOverdue) maxOverdue = since - 8;
          }
        }
        final dt = r.parsedDateTo;
        if (dt != null && (earliestDt == null || dt.isBefore(earliestDt))) {
          earliestDt = dt;
          earliestStr = r.dateTo;
        }
      }

      list.add(MusterWorkSummary(
        projectCode: rows.first.projectCode,
        projectName: rows.first.projectName,
        pendingCount: rows.length,
        overdueCount: overdue,
        maxDaysSinceClose: maxSince == -99999 ? 0 : maxSince,
        maxOverdueDays: maxOverdue,
        earliestEndDate: earliestStr.isEmpty ? '-' : earliestStr,
      ));
    }

    list.sort((a, b) {
      final cmpOver = b.maxOverdueDays.compareTo(a.maxOverdueDays);
      if (cmpOver != 0) return cmpOver;
      final cmpSince = b.maxDaysSinceClose.compareTo(a.maxDaysSinceClose);
      if (cmpSince != 0) return cmpSince;
      return b.pendingCount.compareTo(a.pendingCount);
    });
    return list;
  }
}
