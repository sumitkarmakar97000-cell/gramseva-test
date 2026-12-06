import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/job_card_model.dart';
import '../models/panchayat_model.dart';
import '../models/selection_model.dart';
import '../models/user_model.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _jobCardsRef(String panchayatId) {
    return _db
        .collection('panchayats')
        .doc(panchayatId)
        .collection('job_cards');
  }

  CollectionReference<Map<String, dynamic>> _selectionsRef(
      String panchayatId) {
    return _db
        .collection('panchayats')
        .doc(panchayatId)
        .collection('selections');
  }

  String normalizeDocId(String jobCardNumber, [String name = '']) {
    final cleanCard = jobCardNumber.trim().replaceAll('/', '_');
    final cleanName =
        name.trim().replaceAll('/', '_').replaceAll(RegExp(r'\s+'), '_');
    return cleanName.isEmpty ? cleanCard : '${cleanCard}_$cleanName';
  }

  // -------------------- Panchayat / Super Admin --------------------

  Stream<PanchayatModel?> watchPanchayat(String panchayatId) {
    return _db
        .collection('panchayats')
        .doc(panchayatId)
        .snapshots()
        .map((doc) {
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
    await _db.collection('panchayats').doc(panchayatId).update({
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

  // -------------------- Job Cards (Tenant-Scoped) --------------------

  Stream<QuerySnapshot<Map<String, dynamic>>> watchJobCards(
      String panchayatId) {
    return _jobCardsRef(panchayatId).snapshots();
  }

  Future<List<JobCardModel>> fetchJobCards(String panchayatId) async {
    final snap = await _jobCardsRef(panchayatId).get();
    return snap.docs
        .map((doc) => JobCardModel.fromMap(doc.data(), doc.id))
        .toList();
  }

  Future<void> clearAllJobCards(String panchayatId) async {
    const int batchSize = 450;
    while (true) {
      final snap = await _jobCardsRef(panchayatId).limit(batchSize).get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  Future<Map<String, int>> uploadMasterJobCards(
    String panchayatId,
    List<Map<String, String>> records,
    void Function(double) onProgress,
  ) async {
    int addedCount = 0;
    int skippedDuplicateCount = 0;

    final existingSnapshot = await _jobCardsRef(panchayatId).get();
    final Set<String> existingIds =
        existingSnapshot.docs.map((doc) => doc.id).toSet();

    final List<Map<String, String>> newRecordsToInsert = [];

    for (final record in records) {
      final cardNo = (record['jobCardNumber'] ?? '').trim();
      final name = (record['name'] ?? '').trim();
      if (cardNo.isEmpty || name.isEmpty) continue;

      final docId = normalizeDocId(cardNo, name);
      if (existingIds.contains(docId)) {
        skippedDuplicateCount++;
      } else {
        existingIds.add(docId);
        newRecordsToInsert.add({'jobCardNumber': cardNo, 'name': name});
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
        final docId = normalizeDocId(cardNo, name);
        final docRef = _jobCardsRef(panchayatId).doc(docId);

        batch.set(docRef, {
          'jobCardNumber': cardNo,
          'name': name,
          'searchKey': '${cardNo.toLowerCase()} ${name.toLowerCase()}',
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

    return {
      'added': addedCount,
      'duplicates': skippedDuplicateCount,
    };
  }

  Future<void> saveSingleJobCard(
    String panchayatId,
    String jobCardNumber,
    String name, {
    bool isEdit = false,
    String? existingDocId,
  }) async {
    final docId =
        existingDocId ?? normalizeDocId(jobCardNumber, name);
    final docRef = _jobCardsRef(panchayatId).doc(docId);

    if (!isEdit) {
      final exists = await docRef.get();
      if (exists.exists) {
        throw Exception('এই Job Card ও নাম ইতিমধ্যে ডাটাবেসে আছে!');
      }
    }

    await docRef.set({
      'jobCardNumber': jobCardNumber.trim(),
      'name': name.trim(),
      'searchKey':
          '${jobCardNumber.trim().toLowerCase()} ${name.trim().toLowerCase()}',
      if (!isEdit) 'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteJobCard(String panchayatId, String docId) async {
    await _jobCardsRef(panchayatId).doc(docId).delete();
  }

  // -------------------- Users & Selections (Tenant-Scoped) --------------------

  Stream<QuerySnapshot<Map<String, dynamic>>> watchPanchayatUsers(
      String panchayatId) {
    return _db
        .collection('users')
        .where('panchayatId', isEqualTo: panchayatId)
        .where('role', isEqualTo: 'user')
        .snapshots();
  }

  Future<void> toggleUserStatus(String uid, bool currentStatus) async {
    await _db.collection('users').doc(uid).update({
      'isActive': !currentStatus,
    });
  }

  Future<List<SelectionModel>> fetchUserSelections(
      String panchayatId, String uid) async {
    final snap = await _selectionsRef(panchayatId)
        .where('uid', isEqualTo: uid)
        .get();
    return snap.docs
        .map((d) => SelectionModel.fromMap(d.data(), d.id))
        .toList();
  }

  Future<List<SelectionModel>> fetchAllPanchayatSelections(
      String panchayatId) async {
    final snap = await _selectionsRef(panchayatId).get();
    return snap.docs
        .map((d) => SelectionModel.fromMap(d.data(), d.id))
        .toList();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchAllSelections(
      String panchayatId) {
    return _selectionsRef(panchayatId).snapshots();
  }

  Future<void> saveAndSubmitUserSelections({
    required UserModel user,
    required List<JobCardModel> selectedCards,
  }) async {
    final gpId = user.panchayatId;
    if (gpId.isEmpty) {
      throw Exception('Panchayat ID পাওয়া যায়নি।');
    }

    final existingSnap =
        await _selectionsRef(gpId).where('uid', isEqualTo: user.uid).get();
    final existingDocs = existingSnap.docs;

    const int maxOpsPerBatch = 450;
    final List<void Function(WriteBatch)> ops = [];

    for (final doc in existingDocs) {
      ops.add((b) => b.delete(doc.reference));
    }

    for (final card in selectedCards) {
      final safeCardId = normalizeDocId(card.jobCardNumber, card.name);
      final selectionDocId = '${user.uid}_$safeCardId';
      final selectionRef = _selectionsRef(gpId).doc(selectionDocId);
      ops.add((b) => b.set(selectionRef, {
            'uid': user.uid,
            'userId': user.userId,
            'userName': user.userName,
            'panchayatId': gpId,
            'jobCardNumber': card.jobCardNumber,
            'name': card.name,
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
  }
}
