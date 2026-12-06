import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/activity_log_model.dart';
import '../models/demand_batch_model.dart';
import '../models/job_card_model.dart';
import '../models/panchayat_model.dart';
import '../models/scheme_model.dart';
import '../models/selection_model.dart';
import '../models/user_model.dart';

class AdminSummaryCounts {
  final int jobCardsCount;
  final int usersCount;
  final int batchSelectionsCount;
  final int pendingSchemesCount;

  const AdminSummaryCounts({
    required this.jobCardsCount,
    required this.usersCount,
    required this.batchSelectionsCount,
    required this.pendingSchemesCount,
  });
}

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _gpDoc(String gpId) =>
      _db.collection('panchayats').doc(gpId);

  CollectionReference<Map<String, dynamic>> _jobCardsRef(String gpId) =>
      _gpDoc(gpId).collection('job_cards');

  CollectionReference<Map<String, dynamic>> _selectionsRef(String gpId) =>
      _gpDoc(gpId).collection('selections');

  CollectionReference<Map<String, dynamic>> _batchesRef(String gpId) =>
      _gpDoc(gpId).collection('demand_batches');

  CollectionReference<Map<String, dynamic>> _schemesRef(String gpId) =>
      _gpDoc(gpId).collection('schemes');

  CollectionReference<Map<String, dynamic>> _applicationsRef(String gpId) =>
      _gpDoc(gpId).collection('scheme_applications');

  CollectionReference<Map<String, dynamic>> _logsRef(String gpId) =>
      _gpDoc(gpId).collection('activity_logs');

  String normalizeDocId(String jobCardNumber, [String name = '']) {
    final cleanCard = jobCardNumber.trim().replaceAll('/', '_');
    final cleanName =
        name.trim().replaceAll('/', '_').replaceAll(RegExp(r'\s+'), '_');
    return cleanName.isEmpty ? cleanCard : '${cleanCard}_$cleanName';
  }

  // -------------------- Panchayat / Super Admin --------------------

  Stream<PanchayatModel?> watchPanchayat(String gpId) {
    return _gpDoc(gpId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return PanchayatModel.fromMap(doc.data()!, doc.id);
    });
  }

  Stream<List<PanchayatModel>> watchAllPanchayats() {
    return _db
        .collection('panchayats')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => PanchayatModel.fromMap(d.data(), d.id))
            .toList());
  }

  Future<void> updatePanchayatSubscription({
    required String panchayatId,
    required String planType,
    required String subscriptionStatus,
    required bool isActive,
    required int maxUsers,
    DateTime? expiryDate,
  }) async {
    await _gpDoc(panchayatId).update({
      'planType': planType,
      'subscriptionStatus': subscriptionStatus,
      'isActive': isActive,
      'maxUsers': maxUsers,
      'expiryDate': expiryDate != null ? Timestamp.fromDate(expiryDate) : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> renewPanchayatByDays({
    required PanchayatModel panchayat,
    required int addDays,
    String? planType,
    int? maxUsers,
  }) async {
    final baseDate = (panchayat.expiryDate != null &&
            panchayat.expiryDate!.isAfter(DateTime.now()))
        ? panchayat.expiryDate!
        : DateTime.now();
    final newExpiry = baseDate.add(Duration(days: addDays));

    await updatePanchayatSubscription(
      panchayatId: panchayat.id,
      planType: planType ?? panchayat.planType,
      subscriptionStatus: 'active',
      isActive: true,
      maxUsers: maxUsers ?? panchayat.maxUsers,
      expiryDate: newExpiry,
    );
  }

  Future<void> _bumpMasterVersion(String gpId) async {
    await _gpDoc(gpId).update({
      'masterVersion': FieldValue.increment(1),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // -------------------- Admin Summary (.count() Aggregation) --------------------

  Future<AdminSummaryCounts> fetchAdminSummaryCounts({
    required String gpId,
    required String activeBatchId,
  }) async {
    final results = await Future.wait([
      _jobCardsRef(gpId).count().get(),
      _db
          .collection('users')
          .where('panchayatId', isEqualTo: gpId)
          .where('role', isEqualTo: 'user')
          .count()
          .get(),
      _selectionsRef(gpId)
          .where('batchId', isEqualTo: activeBatchId)
          .count()
          .get(),
      _applicationsRef(gpId)
          .where('status', isEqualTo: 'pending')
          .count()
          .get(),
    ]);

    return AdminSummaryCounts(
      jobCardsCount: results[0].count ?? 0,
      usersCount: results[1].count ?? 0,
      batchSelectionsCount: results[2].count ?? 0,
      pendingSchemesCount: results[3].count ?? 0,
    );
  }

  // -------------------- Job Cards + Smart Local Caching --------------------

  Future<List<JobCardModel>> fetchJobCardsCached(
    PanchayatModel panchayat, {
    bool forceRefresh = false,
  }) async {
    final gpId = panchayat.id;
    final verKey = 'cards_ver_$gpId';
    final dataKey = 'cards_cache_$gpId';

    if (!forceRefresh) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final cachedVersion = prefs.getInt(verKey);
        final cachedRaw = prefs.getString(dataKey);
        if (cachedVersion == panchayat.masterVersion &&
            cachedRaw != null &&
            cachedRaw.isNotEmpty) {
          final decoded = jsonDecode(cachedRaw) as List<dynamic>;
          return decoded
              .map((e) =>
                  JobCardModel.fromCacheJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      } catch (_) {
        // Fallback to Firestore fetch if cache read fails
      }
    }

    final snap = await _jobCardsRef(gpId).get();
    final cards =
        snap.docs.map((d) => JobCardModel.fromMap(d.data(), d.id)).toList();

    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(cards.map((c) => c.toCacheJson()).toList());
      await prefs.setString(dataKey, encoded);
      await prefs.setInt(verKey, panchayat.masterVersion);
    } catch (_) {
      // Ignore quota errors on very large datasets
    }

    return cards;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchJobCards(String gpId) {
    return _jobCardsRef(gpId).snapshots();
  }

  Future<void> clearAllJobCards(String gpId, {UserModel? actor}) async {
    const int batchSize = 450;
    int deleted = 0;
    while (true) {
      final snap = await _jobCardsRef(gpId).limit(batchSize).get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
        deleted++;
      }
      await batch.commit();
    }
    await _bumpMasterVersion(gpId);
    if (actor != null) {
      await logActivity(
        gpId,
        'Master Data Cleared',
        '$deleted টি Job Card ডিলিট করা হয়েছে।',
        actor,
      );
    }
  }

  Future<Map<String, int>> uploadMasterJobCards(
    String gpId,
    List<Map<String, String>> records,
    void Function(double) onProgress, {
    UserModel? actor,
  }) async {
    int addedCount = 0;
    int skippedDuplicateCount = 0;

    final existingSnapshot = await _jobCardsRef(gpId).get();
    final Set<String> existingIds =
        existingSnapshot.docs.map((doc) => doc.id).toSet();

    final List<Map<String, String>> newRecordsToInsert = [];

    for (final record in records) {
      final cardNo = (record['jobCardNumber'] ?? '').trim();
      final name = (record['name'] ?? '').trim();
      final sansad = (record['sansad'] ?? '').trim();
      if (cardNo.isEmpty || name.isEmpty) continue;

      final docId = normalizeDocId(cardNo, name);
      if (existingIds.contains(docId)) {
        skippedDuplicateCount++;
      } else {
        existingIds.add(docId);
        newRecordsToInsert.add({
          'jobCardNumber': cardNo,
          'name': name,
          'sansad': sansad,
        });
      }
    }

    const int batchSize = 450;
    final int total = newRecordsToInsert.length;

    for (int i = 0; i < total; i += batchSize) {
      final batch = _db.batch();
      final end = (i + batchSize < total) ? i + batchSize : total;
      final chunk = newRecordsToInsert.sublist(i, end);

      for (final item in chunk) {
        final cardNo = item['jobCardNumber']!;
        final name = item['name']!;
        final sansad = item['sansad'] ?? '';
        final docId = normalizeDocId(cardNo, name);
        final docRef = _jobCardsRef(gpId).doc(docId);

        batch.set(docRef, {
          'jobCardNumber': cardNo,
          'name': name,
          'sansad': sansad,
          'searchKey':
              '${cardNo.toLowerCase()} ${name.toLowerCase()} ${sansad.toLowerCase()}',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        addedCount++;
      }

      await batch.commit();
      if (total > 0) {
        onProgress(end / total);
      }
    }

    if (addedCount > 0) {
      await _bumpMasterVersion(gpId);
      if (actor != null) {
        await logActivity(
          gpId,
          'Master Excel Uploaded',
          'নতুন $addedCount টি Job Card আপলোড হয়েছে (ডুপ্লিকেট বাদ: $skippedDuplicateCount)।',
          actor,
        );
      }
    }

    return {
      'added': addedCount,
      'duplicates': skippedDuplicateCount,
    };
  }

  Future<void> saveSingleJobCard(
    String gpId,
    String jobCardNumber,
    String name, {
    String sansad = '',
    bool isEdit = false,
    String? existingDocId,
    UserModel? actor,
  }) async {
    final docId = existingDocId ?? normalizeDocId(jobCardNumber, name);
    final docRef = _jobCardsRef(gpId).doc(docId);

    if (!isEdit) {
      final exists = await docRef.get();
      if (exists.exists) {
        throw Exception('এই Job Card ও নাম ইতিমধ্যে ডাটাবেসে আছে!');
      }
    }

    await docRef.set({
      'jobCardNumber': jobCardNumber.trim(),
      'name': name.trim(),
      'sansad': sansad.trim(),
      'searchKey':
          '${jobCardNumber.trim().toLowerCase()} ${name.trim().toLowerCase()} ${sansad.trim().toLowerCase()}',
      if (!isEdit) 'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _bumpMasterVersion(gpId);
    if (actor != null) {
      await logActivity(
        gpId,
        isEdit ? 'Job Card Updated' : 'Job Card Added',
        '${jobCardNumber.trim()} (${name.trim()})',
        actor,
      );
    }
  }

  Future<void> deleteJobCard(String gpId, String docId,
      {UserModel? actor}) async {
    await _jobCardsRef(gpId).doc(docId).delete();
    await _bumpMasterVersion(gpId);
    if (actor != null) {
      await logActivity(gpId, 'Job Card Deleted', 'Doc ID: $docId', actor);
    }
  }

  // -------------------- Users --------------------

  Stream<QuerySnapshot<Map<String, dynamic>>> watchPanchayatUsers(String gpId) {
    return _db
        .collection('users')
        .where('panchayatId', isEqualTo: gpId)
        .where('role', isEqualTo: 'user')
        .snapshots();
  }

  Future<void> toggleUserStatus(String uid, bool currentStatus) async {
    await _db.collection('users').doc(uid).update({
      'isActive': !currentStatus,
    });
  }

  // -------------------- Demand Batches & Selections --------------------

  Stream<List<DemandBatchModel>> watchDemandBatches(String gpId) {
    return _batchesRef(gpId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => DemandBatchModel.fromMap(d.data(), d.id))
            .toList());
  }

  Future<DemandBatchModel> createDemandBatch({
    required String gpId,
    required String name,
    required String financialYear,
    required UserModel actor,
    bool setActive = true,
  }) async {
    final docRef = _batchesRef(gpId).doc();
    final batchModel = DemandBatchModel(
      id: docRef.id,
      name: name.trim(),
      financialYear: financialYear.trim(),
      status: 'open',
      createdBy: actor.userId,
    );
    await docRef.set(batchModel.toMap());

    if (setActive) {
      await setActiveBatch(
        gpId: gpId,
        batchId: docRef.id,
        batchName: batchModel.name,
        actor: actor,
      );
    } else {
      await logActivity(
        gpId,
        'Demand Batch Created',
        '${batchModel.name} (${batchModel.financialYear})',
        actor,
      );
    }

    return batchModel;
  }

  Future<void> setActiveBatch({
    required String gpId,
    required String batchId,
    required String batchName,
    required UserModel actor,
  }) async {
    await _gpDoc(gpId).update({
      'activeBatchId': batchId,
      'activeBatchName': batchName,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await logActivity(
      gpId,
      'Active Batch Changed',
      'Active Batch: $batchName',
      actor,
    );
  }

  Future<void> toggleBatchStatus({
    required String gpId,
    required String batchId,
    required String newStatus,
    required UserModel actor,
  }) async {
    await _batchesRef(gpId).doc(batchId).update({
      'status': newStatus,
      if (newStatus == 'closed') 'closedAt': FieldValue.serverTimestamp(),
    });
    await logActivity(
      gpId,
      'Batch Status Updated',
      'Batch $batchId -> ${newStatus.toUpperCase()}',
      actor,
    );
  }

  Future<List<SelectionModel>> fetchBatchSelections(
      String gpId, String batchId) async {
    final snap = await _selectionsRef(gpId)
        .where('batchId', isEqualTo: batchId)
        .get();
    final list =
        snap.docs.map((d) => SelectionModel.fromMap(d.data(), d.id)).toList();

    // Backward compatibility: include legacy docs without batchId when viewing default batch
    if (batchId == 'default') {
      final allSnap = await _selectionsRef(gpId).get();
      final seen = list.map((e) => e.id).toSet();
      for (final d in allSnap.docs) {
        if (!d.data().containsKey('batchId') && !seen.contains(d.id)) {
          list.add(SelectionModel.fromMap(d.data(), d.id));
        }
      }
    }
    return list;
  }

  Future<void> saveAndSubmitUserSelections({
    required UserModel user,
    required String batchId,
    required String batchName,
    required List<JobCardModel> selectedCards,
  }) async {
    final gpId = user.panchayatId;
    if (gpId.isEmpty) {
      throw Exception('Panchayat ID পাওয়া যায়নি।');
    }

    final existingSnap = await _selectionsRef(gpId)
        .where('uid', isEqualTo: user.uid)
        .where('batchId', isEqualTo: batchId)
        .get();

    const int maxOpsPerBatch = 450;
    final List<void Function(WriteBatch)> ops = [];

    for (final doc in existingSnap.docs) {
      ops.add((b) => b.delete(doc.reference));
    }

    for (final card in selectedCards) {
      final safeCardId = normalizeDocId(card.jobCardNumber, card.name);
      final selectionDocId = '${batchId}_${user.uid}_$safeCardId';
      final selectionRef = _selectionsRef(gpId).doc(selectionDocId);
      ops.add((b) => b.set(selectionRef, {
            'uid': user.uid,
            'userId': user.userId,
            'userName': user.userName,
            'panchayatId': gpId,
            'batchId': batchId,
            'batchName': batchName,
            'jobCardNumber': card.jobCardNumber,
            'name': card.name,
            'sansad': card.sansad,
            'isSubmitted': true,
            'selectedAt': FieldValue.serverTimestamp(),
            'submittedAt': FieldValue.serverTimestamp(),
          }));
    }

    ops.add((b) => b.set(
          _db.collection('users').doc(user.uid),
          {
            'isSubmitted': true,
            'selectedCount': selectedCards.length,
            'lastSubmittedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        ));

    for (int i = 0; i < ops.length; i += maxOpsPerBatch) {
      final batch = _db.batch();
      final end =
          (i + maxOpsPerBatch < ops.length) ? i + maxOpsPerBatch : ops.length;
      for (int j = i; j < end; j++) {
        ops[j](batch);
      }
      await batch.commit();
    }

    await logActivity(
      gpId,
      'Work Demand Submitted',
      'Batch "$batchName"-এ ${selectedCards.length} টি Job Card submit হয়েছে।',
      user,
    );
  }

  // -------------------- Schemes & Applications --------------------

  Stream<List<SchemeModel>> watchSchemes(String gpId,
      {bool activeOnly = false}) {
    Query<Map<String, dynamic>> q = _schemesRef(gpId);
    if (activeOnly) {
      q = q.where('isActive', isEqualTo: true);
    }
    return q.snapshots().map((snap) {
      final items =
          snap.docs.map((d) => SchemeModel.fromMap(d.data(), d.id)).toList();
      items.sort((a, b) => (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000)));
      return items;
    });
  }

  Future<void> createScheme(
    String gpId,
    String title,
    String description,
    UserModel actor,
  ) async {
    final docRef = _schemesRef(gpId).doc();
    await docRef.set(SchemeModel(
      id: docRef.id,
      title: title,
      description: description,
      isActive: true,
    ).toMap());
    await logActivity(gpId, 'Scheme Created', title.trim(), actor);
  }

  Future<void> toggleSchemeStatus(
      String gpId, String schemeId, bool currentStatus) async {
    await _schemesRef(gpId).doc(schemeId).update({'isActive': !currentStatus});
  }

  Stream<List<SchemeApplicationModel>> watchSchemeApplications(
    String gpId, {
    String? submittedByUid,
  }) {
    Query<Map<String, dynamic>> q = _applicationsRef(gpId);
    if (submittedByUid != null) {
      q = q.where('submittedByUid', isEqualTo: submittedByUid);
    }
    return q.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => SchemeApplicationModel.fromMap(d.data(), d.id))
          .toList();
      list.sort((a, b) => (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000)));
      return list;
    });
  }

  Future<void> submitSchemeApplication(
    String gpId,
    SchemeApplicationModel app,
    UserModel actor,
  ) async {
    final docRef = _applicationsRef(gpId).doc();
    await docRef.set(app.toMap());
    await logActivity(
      gpId,
      'Scheme Application Submitted',
      '${app.schemeTitle}: ${app.applicantName}',
      actor,
    );
  }

  Future<void> updateApplicationStatus(
    String gpId,
    String appId,
    String status,
    UserModel actor,
  ) async {
    await _applicationsRef(gpId).doc(appId).update({
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await logActivity(
      gpId,
      'Scheme Application ${status.toUpperCase()}',
      'Application ID: $appId',
      actor,
    );
  }

  // -------------------- Activity Logs --------------------

  Future<void> logActivity(
    String gpId,
    String action,
    String details,
    UserModel actor,
  ) async {
    try {
      await _logsRef(gpId).add(ActivityLogModel(
        id: '',
        action: action,
        details: details,
        actorUserId: actor.userId,
        actorName: actor.userName,
      ).toMap());
    } catch (_) {
      // Never block main operation if audit logging fails
    }
  }

  Stream<List<ActivityLogModel>> watchActivityLogs(String gpId) {
    return _logsRef(gpId)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => ActivityLogModel.fromMap(d.data(), d.id))
            .toList());
  }
}
