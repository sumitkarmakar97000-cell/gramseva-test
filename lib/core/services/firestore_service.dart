import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/activity_log_model.dart';
import '../models/demand_batch_model.dart';
import '../models/job_card_model.dart';
import '../models/job_card_status_model.dart';
import '../models/muster_roll_model.dart';
import '../models/panchayat_model.dart';
import '../models/payment_monitoring_model.dart';
import '../models/scheme_entry_model.dart';
import '../models/scheme_model.dart';
import '../models/selection_model.dart';
import '../models/user_model.dart';
import 'excel_service.dart' show StatusExcelParseResult;

class JobCardStatusRegisterData {
  final JobCardStatusMeta? meta;
  final List<JobCardStatusEntry> entries;

  const JobCardStatusRegisterData({
    required this.meta,
    required this.entries,
  });
}

class MusterPendingData {
  final MusterPendingMeta? meta;
  final List<MusterRollRow> rows;

  const MusterPendingData({
    required this.meta,
    required this.rows,
  });
}

class AdminSummaryCounts {
  final int jobCardsCount;
  final int usersCount;
  final int batchSelectionsCount;
  final int pendingSchemesCount;
  final String? errorNote;

  const AdminSummaryCounts({
    required this.jobCardsCount,
    required this.usersCount,
    required this.batchSelectionsCount,
    required this.pendingSchemesCount,
    this.errorNote,
  });
}

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _gpDoc(String gpId) =>
      _db.collection('panchayats').doc(gpId);

  CollectionReference<Map<String, dynamic>> _jobCardsRef(String gpId) =>
      _gpDoc(gpId).collection('job_cards');

  CollectionReference<Map<String, dynamic>> _masterChunksRef(String gpId) =>
      _gpDoc(gpId).collection('job_cards_chunks');

  static final Map<String, ({int version, List<JobCardModel> cards})>
      _masterMemoryCache = {};

  CollectionReference<Map<String, dynamic>> _selectionsRef(String gpId) =>
      _gpDoc(gpId).collection('selections');

  CollectionReference<Map<String, dynamic>> _batchesRef(String gpId) =>
      _gpDoc(gpId).collection('demand_batches');

  CollectionReference<Map<String, dynamic>> _schemesRef(String gpId) =>
      _gpDoc(gpId).collection('schemes');

  CollectionReference<Map<String, dynamic>> _applicationsRef(String gpId) =>
      _gpDoc(gpId).collection('scheme_applications');

  CollectionReference<Map<String, dynamic>> _schemeEntriesRef(String gpId) =>
      _gpDoc(gpId).collection('scheme_entries');

  CollectionReference<Map<String, dynamic>> _logsRef(String gpId) =>
      _gpDoc(gpId).collection('activity_logs');

  CollectionReference<Map<String, dynamic>> _paymentMonitoringRef(
          String gpId) =>
      _gpDoc(gpId).collection('payment_monitoring');

  CollectionReference<Map<String, dynamic>> _statusChunksRef(String gpId) =>
      _gpDoc(gpId).collection('job_card_status_chunks');

  static final Map<String, JobCardStatusRegisterData> _statusMemoryCache = {};

  CollectionReference<Map<String, dynamic>> _musterChunksRef(String gpId) =>
      _gpDoc(gpId).collection('muster_pending_chunks');

  static final Map<String, MusterPendingData> _musterMemoryCache = {};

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

  Future<int> _safeCount(
    String label,
    List<String> errors,
    Future<int> Function() loader,
  ) async {
    try {
      return await loader();
    } catch (e) {
      errors.add('$label: $e');
      return 0;
    }
  }

  Future<AdminSummaryCounts> fetchAdminSummaryCounts({
    required String gpId,
    required String activeBatchId,
  }) async {
    final errors = <String>[];
    final results = await Future.wait([
      _safeCount('jobCards', errors, () async {
        try {
          final metaDoc = await _masterChunksRef(gpId).doc('meta').get();
          if (metaDoc.exists && metaDoc.data() != null) {
            return (metaDoc.data()!['totalCards'] as num?)?.toInt() ?? 0;
          }
        } catch (_) {
          // Fallback to legacy job_cards count if chunks/rules aren't active yet
        }
        final agg = await _jobCardsRef(gpId).count().get();
        return agg.count ?? 0;
      }),
      _safeCount('users', errors, () async {
        final snap = await _db
            .collection('users')
            .where('panchayatId', isEqualTo: gpId)
            .get();
        return snap.docs.where((d) {
          final role = (d.data()['role'] ?? '').toString().trim().toLowerCase();
          return UserModel.gpTeamRoles.contains(role);
        }).length;
      }),
      _safeCount('selections', errors, () async {
        try {
          final agg = await _selectionsRef(gpId)
              .where('batchId', isEqualTo: activeBatchId)
              .count()
              .get();
          final c = agg.count ?? 0;
          if (c > 0 || activeBatchId != 'default') return c;
        } catch (_) {
          // Fallback to .get() below if aggregate count fails on web
        }
        final allSnap = await _selectionsRef(gpId).get();
        return allSnap.docs.where((d) {
          final b = d.data()['batchId']?.toString();
          if (activeBatchId == 'default') {
            return b == null || b.isEmpty || b == 'default';
          }
          return b == activeBatchId;
        }).length;
      }),
      _safeCount('schemes', errors, () async {
        try {
          final agg = await _schemeEntriesRef(gpId)
              .where('status', isEqualTo: 'submitted_by_user')
              .count()
              .get();
          return agg.count ?? 0;
        } catch (_) {
          final snap = await _schemeEntriesRef(gpId)
              .where('status', isEqualTo: 'submitted_by_user')
              .get();
          return snap.docs.length;
        }
      }),
    ]);

    return AdminSummaryCounts(
      jobCardsCount: results[0],
      usersCount: results[1],
      batchSelectionsCount: results[2],
      pendingSchemesCount: results[3],
      errorNote: errors.isEmpty ? null : errors.join(' | '),
    );
  }

  // -------------------- Job Cards (Chunked + Smart Local Caching) --------------------

  String _masterChunkDocId(int index) =>
      'chunk_${index.toString().padLeft(4, '0')}';

  Future<bool> isMasterCardsChunked(String gpId) async {
    try {
      final doc = await _masterChunksRef(gpId).doc('meta').get();
      return doc.exists && doc.data() != null;
    } catch (_) {
      return false;
    }
  }

  Future<List<JobCardModel>?> _fetchChunkedMasterCards(String gpId) async {
    try {
      final metaDoc = await _masterChunksRef(gpId).doc('meta').get();
      if (!metaDoc.exists || metaDoc.data() == null) return null;

      final meta = metaDoc.data()!;
      final totalCards = (meta['totalCards'] as num?)?.toInt() ?? 0;
      final metaVersion = (meta['version'] as num?)?.toInt();
      if (totalCards == 0) return const [];

      final snap = await _masterChunksRef(gpId).get();
      final chunkDocs = snap.docs
          .where((d) => d.id.startsWith('chunk_'))
          .toList()
        ..sort((a, b) {
          final ai = (a.data()['index'] as num?)?.toInt() ?? 0;
          final bi = (b.data()['index'] as num?)?.toInt() ?? 0;
          return ai.compareTo(bi);
        });

      final cards = <JobCardModel>[];
      for (final doc in chunkDocs) {
        final data = doc.data();
        final docVer = (data['version'] as num?)?.toInt();
        if (metaVersion != null && docVer != null && docVer != metaVersion) {
          continue;
        }
        final items = data['items'];
        if (items is List) {
          for (final raw in items) {
            if (raw is Map) {
              final jc = (raw['jc'] ?? '').toString();
              final n = (raw['n'] ?? '').toString();
              final s = (raw['s'] ?? '').toString();
              final id = (raw['id'] ?? normalizeDocId(jc, n)).toString();
              cards.add(JobCardModel(
                id: id,
                jobCardNumber: jc,
                name: n,
                sansad: s,
              ));
            }
          }
        }
      }
      return cards;
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveMasterCache(
      String gpId, int masterVersion, List<JobCardModel> cards) async {
    _masterMemoryCache[gpId] = (version: masterVersion, cards: cards);
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(cards.map((c) => c.toCacheJson()).toList());
      await prefs.setString('cards_cache_$gpId', encoded);
      await prefs.setInt('cards_ver_$gpId', masterVersion);
    } catch (_) {
      // Ignore storage quota errors
    }
  }

  Future<void> _writeMasterCardChunks(
    String gpId,
    List<JobCardModel> cards, {
    void Function(double)? onProgress,
  }) async {
    final metaDoc = await _masterChunksRef(gpId).doc('meta').get();
    final nextVersion =
        ((metaDoc.data()?['version'] as num?)?.toInt() ?? 0) + 1;

    final existingSnap = await _masterChunksRef(gpId).get();
    final existingChunkIds = existingSnap.docs
        .where((d) => d.id.startsWith('chunk_'))
        .map((d) => d.id)
        .toSet();

    const int cardsPerChunk = 800;
    const int chunksPerBatch = 8;
    final int total = cards.length;
    final int totalChunks = total == 0 ? 0 : (total / cardsPerChunk).ceil();
    final newChunkIds = <String>{};

    for (int chunkStart = 0;
        chunkStart < totalChunks;
        chunkStart += chunksPerBatch) {
      final chunkEnd = (chunkStart + chunksPerBatch < totalChunks)
          ? chunkStart + chunksPerBatch
          : totalChunks;
      final batch = _db.batch();

      for (int c = chunkStart; c < chunkEnd; c++) {
        final startIdx = c * cardsPerChunk;
        final endIdx =
            (startIdx + cardsPerChunk < total) ? startIdx + cardsPerChunk : total;
        final items = cards.sublist(startIdx, endIdx).map((card) {
          return {
            'id': card.id,
            'jc': card.jobCardNumber,
            'n': card.name,
            if (card.sansad.isNotEmpty) 's': card.sansad,
          };
        }).toList();

        final docId = _masterChunkDocId(c);
        newChunkIds.add(docId);
        batch.set(_masterChunksRef(gpId).doc(docId), {
          'index': c,
          'version': nextVersion,
          'count': items.length,
          'items': items,
        });
      }

      await batch.commit();
      if (totalChunks > 0) {
        onProgress?.call(chunkEnd / totalChunks);
      }
    }

    final leftoverIds = existingChunkIds.difference(newChunkIds).toList();
    for (int i = 0; i < leftoverIds.length; i += 400) {
      final end =
          (i + 400 < leftoverIds.length) ? i + 400 : leftoverIds.length;
      final delBatch = _db.batch();
      for (int j = i; j < end; j++) {
        delBatch.delete(_masterChunksRef(gpId).doc(leftoverIds[j]));
      }
      await delBatch.commit();
    }

    await _masterChunksRef(gpId).doc('meta').set({
      'totalCards': total,
      'chunkCount': totalChunks,
      'version': nextVersion,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (totalChunks == 0) {
      onProgress?.call(1.0);
    }
  }

  Future<List<JobCardModel>> _loadAllCurrentMasterCards(String gpId) async {
    final chunked = await _fetchChunkedMasterCards(gpId);
    if (chunked != null) return List<JobCardModel>.from(chunked);

    final snap = await _jobCardsRef(gpId).get();
    return snap.docs.map((d) => JobCardModel.fromMap(d.data(), d.id)).toList();
  }

  Future<List<JobCardModel>> fetchJobCardsCached(
    PanchayatModel panchayat, {
    bool forceRefresh = false,
  }) async {
    final gpId = panchayat.id;
    final verKey = 'cards_ver_$gpId';
    final dataKey = 'cards_cache_$gpId';

    if (!forceRefresh) {
      final mem = _masterMemoryCache[gpId];
      if (mem != null && mem.version == panchayat.masterVersion) {
        return mem.cards;
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        final cachedVersion = prefs.getInt(verKey);
        final cachedRaw = prefs.getString(dataKey);
        if (cachedVersion == panchayat.masterVersion &&
            cachedRaw != null &&
            cachedRaw.isNotEmpty) {
          final decoded = jsonDecode(cachedRaw) as List<dynamic>;
          final cards = decoded
              .map((e) =>
                  JobCardModel.fromCacheJson(Map<String, dynamic>.from(e as Map)))
              .toList();
          _masterMemoryCache[gpId] =
              (version: panchayat.masterVersion, cards: cards);
          return cards;
        }
      } catch (_) {
        // Fallback to Firestore fetch if cache read fails
      }
    }

    final chunked = await _fetchChunkedMasterCards(gpId);
    final List<JobCardModel> cards;
    if (chunked != null) {
      cards = chunked;
    } else {
      final snap = await _jobCardsRef(gpId).get();
      cards =
          snap.docs.map((d) => JobCardModel.fromMap(d.data(), d.id)).toList();
    }

    await _saveMasterCache(gpId, panchayat.masterVersion, cards);
    return cards;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchJobCards(String gpId) {
    return _jobCardsRef(gpId).snapshots();
  }

  Future<void> clearAllJobCards(String gpId, {UserModel? actor}) async {
    const int batchSize = 450;
    int deleted = 0;

    // Clear chunked master cards
    while (true) {
      final chunkSnap = await _masterChunksRef(gpId).limit(batchSize).get();
      if (chunkSnap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in chunkSnap.docs) {
        if (doc.id.startsWith('chunk_')) {
          deleted += (doc.data()['count'] as num?)?.toInt() ?? 0;
        }
        batch.delete(doc.reference);
      }
      await batch.commit();
    }

    // Clear legacy individual docs if any exist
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

    _masterMemoryCache.remove(gpId);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('cards_cache_$gpId');
      await prefs.remove('cards_ver_$gpId');
    } catch (_) {}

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

  Future<int> migrateLegacyMasterCardsToChunks(
    String gpId, {
    UserModel? actor,
    void Function(double)? onProgress,
  }) async {
    final snap = await _jobCardsRef(gpId).get();
    final cards =
        snap.docs.map((d) => JobCardModel.fromMap(d.data(), d.id)).toList();
    if (cards.isEmpty) return 0;

    await _writeMasterCardChunks(
      gpId,
      cards,
      onProgress: (p) => onProgress?.call(p * 0.7),
    );

    // Delete legacy individual documents so future fetches never read 7k docs
    const int batchSize = 450;
    final total = snap.docs.length;
    for (int i = 0; i < total; i += batchSize) {
      final end = (i + batchSize < total) ? i + batchSize : total;
      final batch = _db.batch();
      for (int j = i; j < end; j++) {
        batch.delete(snap.docs[j].reference);
      }
      await batch.commit();
      onProgress?.call(0.7 + (end / total) * 0.3);
    }

    _masterMemoryCache.remove(gpId);
    await _bumpMasterVersion(gpId);
    if (actor != null) {
      await logActivity(
        gpId,
        'Master Data Optimized (Chunked)',
        '${cards.length} টি Job Card Chunk মোডে কনভার্ট হয়েছে।',
        actor,
      );
    }
    return cards.length;
  }

  Future<Map<String, int>> uploadMasterJobCards(
    String gpId,
    List<Map<String, String>> records,
    void Function(double) onProgress, {
    UserModel? actor,
  }) async {
    int addedCount = 0;
    int skippedDuplicateCount = 0;

    final existingCards = await _loadAllCurrentMasterCards(gpId);
    final Set<String> existingIds = existingCards.map((c) => c.id).toSet();
    final List<JobCardModel> mergedCards = List<JobCardModel>.from(existingCards);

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
        mergedCards.add(JobCardModel(
          id: docId,
          jobCardNumber: cardNo,
          name: name,
          sansad: sansad,
        ));
        addedCount++;
      }
    }

    if (addedCount > 0) {
      await _writeMasterCardChunks(
        gpId,
        mergedCards,
        onProgress: onProgress,
      );
      _masterMemoryCache.remove(gpId);
      await _bumpMasterVersion(gpId);
      if (actor != null) {
        await logActivity(
          gpId,
          'Master Excel Uploaded',
          'নতুন $addedCount টি Job Card Chunk মোডে আপলোড হয়েছে (ডুপ্লিকেট বাদ: $skippedDuplicateCount)।',
          actor,
        );
      }
    } else {
      onProgress(1.0);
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
    final cards = await _loadAllCurrentMasterCards(gpId);
    final existingIndex = cards.indexWhere((c) => c.id == docId);

    if (!isEdit && existingIndex >= 0) {
      throw Exception('এই Job Card ও নাম ইতিমধ্যে ডাটাবেসে আছে!');
    }

    final updated = JobCardModel(
      id: docId,
      jobCardNumber: jobCardNumber.trim(),
      name: name.trim(),
      sansad: sansad.trim(),
    );

    if (existingIndex >= 0) {
      cards[existingIndex] = updated;
    } else {
      cards.add(updated);
    }

    await _writeMasterCardChunks(gpId, cards);
    _masterMemoryCache.remove(gpId);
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
    final cards = await _loadAllCurrentMasterCards(gpId);
    cards.removeWhere((c) => c.id == docId);
    await _writeMasterCardChunks(gpId, cards);
    try {
      await _jobCardsRef(gpId).doc(docId).delete();
    } catch (_) {}

    _masterMemoryCache.remove(gpId);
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
        .snapshots();
  }

  Future<void> toggleUserStatus(String uid, bool currentStatus) async {
    await _db.collection('users').doc(uid).update({
      'isActive': !currentStatus,
    });
  }

  Future<void> updateUserRoleAndSansad({
    required String uid,
    required String role,
    required String assignedSansad,
  }) async {
    await _db.collection('users').doc(uid).update({
      'role': role,
      'assignedSansad': assignedSansad.trim(),
    });
  }

  Future<void> deleteTeamUser({
    required String gpId,
    required UserModel targetUser,
    UserModel? actor,
  }) async {
    if (targetUser.isGpAdmin || targetUser.isSuperAdmin) {
      throw Exception('Admin অ্যাকাউন্ট এখান থেকে ডিলিট করা যাবে না।');
    }
    await _db.collection('users').doc(targetUser.uid).delete();
    if (actor != null) {
      await logActivity(
        gpId,
        'Team User ID Deleted',
        '${targetUser.userName} (${targetUser.userId}, ${targetUser.roleDisplayLabel}) ডিলিট করা হয়েছে।',
        actor,
      );
    }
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

  Future<void> _resetGpTeamSubmissionCounts(String gpId) async {
    final usersSnap = await _db
        .collection('users')
        .where('panchayatId', isEqualTo: gpId)
        .get();
    final teamDocs = usersSnap.docs.where((d) {
      final role = (d.data()['role'] ?? '').toString().trim().toLowerCase();
      return UserModel.gpTeamRoles.contains(role);
    }).toList();

    const int maxOps = 400;
    for (int i = 0; i < teamDocs.length; i += maxOps) {
      final end = (i + maxOps < teamDocs.length) ? i + maxOps : teamDocs.length;
      final batch = _db.batch();
      for (int j = i; j < end; j++) {
        batch.update(teamDocs[j].reference, {
          'isSubmitted': false,
          'selectedCount': 0,
        });
      }
      await batch.commit();
    }
  }

  Future<int> clearBatchSelections({
    required String gpId,
    required String batchId,
    required String batchName,
    required bool resetTeamCounts,
    required UserModel actor,
  }) async {
    final toDelete = <DocumentReference<Map<String, dynamic>>>[];
    final snap = await _selectionsRef(gpId)
        .where('batchId', isEqualTo: batchId)
        .get();
    final seenIds = <String>{};
    for (final doc in snap.docs) {
      seenIds.add(doc.id);
      toDelete.add(doc.reference);
    }

    if (batchId == 'default') {
      final allSnap = await _selectionsRef(gpId).get();
      for (final doc in allSnap.docs) {
        if (!doc.data().containsKey('batchId') && !seenIds.contains(doc.id)) {
          toDelete.add(doc.reference);
        }
      }
    }

    const int maxOps = 400;
    for (int i = 0; i < toDelete.length; i += maxOps) {
      final end = (i + maxOps < toDelete.length) ? i + maxOps : toDelete.length;
      final batch = _db.batch();
      for (int j = i; j < end; j++) {
        batch.delete(toDelete[j]);
      }
      await batch.commit();
    }

    if (resetTeamCounts) {
      await _resetGpTeamSubmissionCounts(gpId);
    }

    await logActivity(
      gpId,
      'Batch Selections Cleared',
      '"$batchName" থেকে ${toDelete.length} টি Work Demand ডাটা ডিলিট করা হয়েছে।',
      actor,
    );
    return toDelete.length;
  }

  Future<({int deletedSelections, int deletedBatches})> clearAllDemandData({
    required String gpId,
    required bool alsoDeleteCustomBatches,
    required UserModel actor,
  }) async {
    int deletedSel = 0;
    const int batchSize = 400;
    while (true) {
      final snap = await _selectionsRef(gpId).limit(batchSize).get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
        deletedSel++;
      }
      await batch.commit();
    }

    int deletedBatches = 0;
    if (alsoDeleteCustomBatches) {
      while (true) {
        final snap = await _batchesRef(gpId).limit(batchSize).get();
        if (snap.docs.isEmpty) break;
        final batch = _db.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
          deletedBatches++;
        }
        await batch.commit();
      }
      await _gpDoc(gpId).update({
        'activeBatchId': 'default',
        'activeBatchName': 'General Demand Batch',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    await _resetGpTeamSubmissionCounts(gpId);

    await logActivity(
      gpId,
      'All Demand Data Cleared',
      '$deletedSel টি Work Demand ডাটা এবং $deletedBatches টি Batch ডিলিট করা হয়েছে।',
      actor,
    );
    return (
      deletedSelections: deletedSel,
      deletedBatches: deletedBatches,
    );
  }

  Future<int> deleteDemandBatch({
    required String gpId,
    required DemandBatchModel batchModel,
    required bool isActiveBatch,
    required UserModel actor,
  }) async {
    final deletedSelections = await clearBatchSelections(
      gpId: gpId,
      batchId: batchModel.id,
      batchName: batchModel.name,
      resetTeamCounts: isActiveBatch,
      actor: actor,
    );

    await _batchesRef(gpId).doc(batchModel.id).delete();

    if (isActiveBatch) {
      await _gpDoc(gpId).update({
        'activeBatchId': 'default',
        'activeBatchName': 'General Demand Batch',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    await logActivity(
      gpId,
      'Demand Batch Deleted',
      'Batch "${batchModel.name}" এবং এর $deletedSelections টি Demand ডিলিট করা হয়েছে।',
      actor,
    );
    return deletedSelections;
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

  Future<List<SelectionModel>> fetchAllGpSelections(String gpId) async {
    final snap = await _selectionsRef(gpId).get();
    final list =
        snap.docs.map((d) => SelectionModel.fromMap(d.data(), d.id)).toList();
    list.sort((a, b) => (b.submittedAt ?? b.selectedAt ?? DateTime(2000))
        .compareTo(a.submittedAt ?? a.selectedAt ?? DateTime(2000)));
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

  // -------------------- VB-G RAM G Scheme Entries (54-col + Photos) --------------------

  Stream<List<SchemeEntryModel>> watchSchemeEntries(
    String gpId, {
    String? submittedByUid,
  }) {
    Query<Map<String, dynamic>> q = _schemeEntriesRef(gpId);
    if (submittedByUid != null) {
      q = q.where('submittedByUid', isEqualTo: submittedByUid);
    }
    return q.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => SchemeEntryModel.fromMap(d.data(), d.id))
          .toList();
      list.sort((a, b) => (b.updatedAt ?? b.createdAt ?? DateTime(2000))
          .compareTo(a.updatedAt ?? a.createdAt ?? DateTime(2000)));
      return list;
    });
  }

  Future<List<SchemePhotoItem>> fetchSchemeEntryPhotos(
    String gpId,
    String entryId,
  ) async {
    final snap =
        await _schemeEntriesRef(gpId).doc(entryId).collection('photos').get();
    final photos = <SchemePhotoItem>[];
    for (int i = 0; i < snap.docs.length; i++) {
      final doc = snap.docs[i];
      photos.add(SchemePhotoItem.fromMap(doc.data(), i));
    }
    photos.sort((a, b) => a.index.compareTo(b.index));
    return photos;
  }

  Future<String> saveSchemeEntry({
    required String gpId,
    required SchemeEntryModel entry,
    required List<SchemePhotoItem> photos,
    required UserModel actor,
  }) async {
    final isNew = entry.id.isEmpty;
    final docRef =
        isNew ? _schemeEntriesRef(gpId).doc() : _schemeEntriesRef(gpId).doc(entry.id);

    await docRef.set(entry.toMap(isNew: isNew), SetOptions(merge: true));

    final photosRef = docRef.collection('photos');
    final existingPhotos = await photosRef.get();
    final batch = _db.batch();
    for (final d in existingPhotos.docs) {
      batch.delete(d.reference);
    }
    for (int i = 0; i < photos.length; i++) {
      final item = SchemePhotoItem(
        index: i,
        lat: photos[i].lat,
        lng: photos[i].lng,
        base64Jpg: photos[i].base64Jpg,
      );
      batch.set(photosRef.doc('photo_$i'), item.toMap());
    }
    await batch.commit();

    await logActivity(
      gpId,
      isNew ? 'Scheme Entry Submitted' : 'Scheme Entry Updated',
      '${entry.schemeName} (${photos.length} photos)',
      actor,
    );

    return docRef.id;
  }

  Future<void> deleteSchemeEntry(
    String gpId,
    String entryId,
    UserModel actor,
  ) async {
    final photosSnap =
        await _schemeEntriesRef(gpId).doc(entryId).collection('photos').get();
    final batch = _db.batch();
    for (final d in photosSnap.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_schemeEntriesRef(gpId).doc(entryId));
    await batch.commit();

    await logActivity(gpId, 'Scheme Entry Deleted', 'ID: $entryId', actor);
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

  // -------------------- Job Card Status Register (Chunked 9-Col) --------------------

  String _chunkDocId(int index) =>
      'chunk_${index.toString().padLeft(4, '0')}';

  Future<JobCardStatusMeta?> fetchJobCardStatusMeta(String gpId) async {
    final doc = await _statusChunksRef(gpId).doc('meta').get();
    if (!doc.exists || doc.data() == null) return null;
    return JobCardStatusMeta.fromMap(doc.data()!);
  }

  Future<JobCardStatusRegisterData> fetchJobCardStatusRegister(
    String gpId, {
    bool forceRefresh = false,
  }) async {
    final meta = await fetchJobCardStatusMeta(gpId);
    if (meta == null || meta.totalRecords == 0) {
      _statusMemoryCache.remove(gpId);
      return const JobCardStatusRegisterData(meta: null, entries: []);
    }

    final cached = _statusMemoryCache[gpId];
    if (!forceRefresh &&
        cached != null &&
        cached.meta?.version == meta.version &&
        cached.entries.isNotEmpty) {
      return cached;
    }

    final snap = await _statusChunksRef(gpId).get();
    final chunkDocs = snap.docs
        .where((d) => d.id.startsWith('chunk_'))
        .toList()
      ..sort((a, b) {
        final ai = (a.data()['index'] as num?)?.toInt() ?? 0;
        final bi = (b.data()['index'] as num?)?.toInt() ?? 0;
        return ai.compareTo(bi);
      });

    final entries = <JobCardStatusEntry>[];
    for (final doc in chunkDocs) {
      final data = doc.data();
      final docVer = (data['version'] as num?)?.toInt();
      if (docVer != null && docVer != meta.version) continue;
      final items = data['items'];
      if (items is List) {
        for (final raw in items) {
          if (raw is Map) {
            entries.add(
              JobCardStatusEntry.fromCompactMap(Map<String, dynamic>.from(raw)),
            );
          }
        }
      }
    }

    final result = JobCardStatusRegisterData(meta: meta, entries: entries);
    _statusMemoryCache[gpId] = result;
    return result;
  }

  Future<JobCardStatusMeta> uploadJobCardStatusRegister({
    required String gpId,
    required StatusExcelParseResult parsed,
    required UserModel actor,
    required void Function(double progress, String label) onProgress,
  }) async {
    if (parsed.entries.isEmpty) {
      throw Exception('আপলোড করার মতো কোনো বৈধ রেকর্ড পাওয়া যায়নি।');
    }

    onProgress(0.02, 'পুরনো স্ট্যাটাস রেজিস্টার পরীক্ষা করা হচ্ছে...');
    final existingMeta = await fetchJobCardStatusMeta(gpId);
    final nextVersion = (existingMeta?.version ?? 0) + 1;

    final existingSnap = await _statusChunksRef(gpId).get();
    final existingChunkIds = existingSnap.docs
        .where((d) => d.id.startsWith('chunk_'))
        .map((d) => d.id)
        .toSet();

    const int recordsPerChunk = 800;
    const int chunksPerBatch = 8;

    final totalEntries = parsed.entries.length;
    final totalChunks = (totalEntries / recordsPerChunk).ceil();
    final newChunkIds = <String>{};

    for (int chunkStart = 0;
        chunkStart < totalChunks;
        chunkStart += chunksPerBatch) {
      final chunkEnd = (chunkStart + chunksPerBatch < totalChunks)
          ? chunkStart + chunksPerBatch
          : totalChunks;

      final batch = _db.batch();
      for (int c = chunkStart; c < chunkEnd; c++) {
        final startIdx = c * recordsPerChunk;
        final endIdx = (startIdx + recordsPerChunk < totalEntries)
            ? startIdx + recordsPerChunk
            : totalEntries;

        final chunkItems = parsed.entries
            .sublist(startIdx, endIdx)
            .map((e) => e.toCompactMap())
            .toList();

        final docId = _chunkDocId(c);
        newChunkIds.add(docId);
        batch.set(_statusChunksRef(gpId).doc(docId), {
          'index': c,
          'version': nextVersion,
          'count': chunkItems.length,
          'items': chunkItems,
        });
      }

      onProgress(
        chunkEnd / (totalChunks + 1),
        'ডেটাবেসে আপলোড হচ্ছে ($chunkEnd/$totalChunks অংশ)...',
      );
      await batch.commit();
    }

    // Delete any leftover chunks from a larger previous upload & write meta
    final leftoverIds = existingChunkIds.difference(newChunkIds).toList();
    const int maxDeletePerBatch = 400;
    for (int i = 0; i < leftoverIds.length; i += maxDeletePerBatch) {
      final end = (i + maxDeletePerBatch < leftoverIds.length)
          ? i + maxDeletePerBatch
          : leftoverIds.length;
      final delBatch = _db.batch();
      for (int j = i; j < end; j++) {
        delBatch.delete(_statusChunksRef(gpId).doc(leftoverIds[j]));
      }
      await delBatch.commit();
    }

    final newMeta = JobCardStatusMeta(
      totalRecords: totalEntries,
      totalHouseholds: parsed.totalHouseholds,
      chunkCount: totalChunks,
      version: nextVersion,
      fileName: parsed.fileName,
      uploadedBy: '${actor.userName} (${actor.userId})',
      uploadedAt: DateTime.now(),
      statusCounts: parsed.statusCounts,
      villages: parsed.villages,
      hasAadhaarSheet: parsed.hasAadhaarSheet,
    );

    await _statusChunksRef(gpId).doc('meta').set(newMeta.toMap());
    onProgress(1.0, 'আপলোড সম্পন্ন!');

    _statusMemoryCache[gpId] = JobCardStatusRegisterData(
      meta: newMeta,
      entries: parsed.entries,
    );

    await logActivity(
      gpId,
      'Job Card Status Excel Uploaded',
      '${parsed.fileName}: $totalEntries টি রেকর্ড (${parsed.totalHouseholds} টি Job Card) আপলোড ও রিপ্লেস হয়েছে।',
      actor,
    );

    return newMeta;
  }

  Future<void> clearJobCardStatusRegister(
    String gpId, {
    UserModel? actor,
  }) async {
    const int batchSize = 400;
    int deleted = 0;
    while (true) {
      final snap = await _statusChunksRef(gpId).limit(batchSize).get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
        deleted++;
      }
      await batch.commit();
    }
    _statusMemoryCache.remove(gpId);
    if (actor != null) {
      await logActivity(
        gpId,
        'Job Card Status Data Cleared',
        '$deleted টি Status Chunk ডকুমেন্ট মুছে ফেলা হয়েছে।',
        actor,
      );
    }
  }

  // -------------------- VB-G RAM-G Payment Monitoring --------------------

  Stream<List<PaymentMonitoringModel>> watchPaymentMonitoring(String gpId) {
    return _paymentMonitoringRef(gpId).snapshots().map((snap) {
      final list = snap.docs
          .map((d) => PaymentMonitoringModel.fromMap(d.data(), d.id))
          .toList();
      list.sort((a, b) => (b.updatedAt ?? b.createdAt ?? DateTime(2000))
          .compareTo(a.updatedAt ?? a.createdAt ?? DateTime(2000)));
      return list;
    });
  }

  Future<String> savePaymentMonitoringRecord({
    required String gpId,
    required PaymentMonitoringModel record,
    required UserModel actor,
    String? ftoBase64Data,
    bool removeExistingFtoCopy = false,
  }) async {
    final isNew = record.id.isEmpty;
    final docRef = isNew
        ? _paymentMonitoringRef(gpId).doc()
        : _paymentMonitoringRef(gpId).doc(record.id);

    await docRef.set(record.toMap(isNew: isNew), SetOptions(merge: true));

    final fileDocRef = docRef.collection('files').doc('fto_copy');
    if (ftoBase64Data != null && ftoBase64Data.isNotEmpty) {
      await fileDocRef.set({
        'fileName': record.ftoFileName,
        'mimeType': record.ftoMimeType,
        'base64Data': ftoBase64Data,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else if (removeExistingFtoCopy) {
      await fileDocRef.delete();
    }

    await logActivity(
      gpId,
      isNew ? 'Payment FTO Added' : 'Payment FTO Updated',
      'Scheme: ${record.schemeCode} • Wagelist: ${record.wagelistNumber} • FTO: ${record.ftoNumber}',
      actor,
    );

    return docRef.id;
  }

  Future<({String fileName, String mimeType, String base64Data})?>
      fetchPaymentFtoCopy(String gpId, String recordId) async {
    final doc = await _paymentMonitoringRef(gpId)
        .doc(recordId)
        .collection('files')
        .doc('fto_copy')
        .get();
    if (!doc.exists || doc.data() == null) return null;
    final data = doc.data()!;
    final b64 = (data['base64Data'] ?? '').toString();
    if (b64.isEmpty) return null;
    return (
      fileName: (data['fileName'] ?? 'fto_copy').toString(),
      mimeType: (data['mimeType'] ?? 'application/octet-stream').toString(),
      base64Data: b64,
    );
  }

  Future<void> deletePaymentMonitoringRecord(
    String gpId,
    String recordId,
    UserModel actor,
  ) async {
    final docRef = _paymentMonitoringRef(gpId).doc(recordId);
    final batch = _db.batch();
    batch.delete(docRef.collection('files').doc('fto_copy'));
    batch.delete(docRef);
    await batch.commit();

    await logActivity(
      gpId,
      'Payment FTO Deleted',
      'Record ID: $recordId',
      actor,
    );
  }

  // -------------------- Muster Roll Pending & T+8 (Chunked) --------------------

  Future<MusterPendingMeta?> fetchMusterPendingMeta(String gpId) async {
    final doc = await _musterChunksRef(gpId).doc('meta').get();
    if (!doc.exists || doc.data() == null) return null;
    return MusterPendingMeta.fromMap(doc.data()!);
  }

  Future<MusterPendingData> fetchMusterPendingData(
    String gpId, {
    bool forceRefresh = false,
  }) async {
    final meta = await fetchMusterPendingMeta(gpId);
    if (meta == null) {
      _musterMemoryCache.remove(gpId);
      return const MusterPendingData(meta: null, rows: []);
    }

    final cached = _musterMemoryCache[gpId];
    if (!forceRefresh && cached != null && cached.meta?.version == meta.version) {
      return cached;
    }

    if (meta.totalPending == 0) {
      final emptyResult = MusterPendingData(meta: meta, rows: const []);
      _musterMemoryCache[gpId] = emptyResult;
      return emptyResult;
    }

    final snap = await _musterChunksRef(gpId).get();
    final chunkDocs = snap.docs
        .where((d) => d.id.startsWith('chunk_'))
        .toList()
      ..sort((a, b) {
        final ai = (a.data()['index'] as num?)?.toInt() ?? 0;
        final bi = (b.data()['index'] as num?)?.toInt() ?? 0;
        return ai.compareTo(bi);
      });

    final rows = <MusterRollRow>[];
    for (final doc in chunkDocs) {
      final data = doc.data();
      final docVer = (data['version'] as num?)?.toInt();
      if (docVer != null && docVer != meta.version) continue;
      final items = data['items'];
      if (items is List) {
        for (final raw in items) {
          if (raw is Map) {
            rows.add(MusterRollRow.fromCompactMap(Map<String, dynamic>.from(raw)));
          }
        }
      }
    }

    final result = MusterPendingData(meta: meta, rows: rows);
    _musterMemoryCache[gpId] = result;
    return result;
  }

  Future<MusterPendingMeta> saveMusterPendingData({
    required String gpId,
    required List<MusterRollRow> pendingRows,
    required int totalIssued,
    required int totalFilled,
    required int totalZeroAttendance,
    required String issuedFileName,
    required String filledFileName,
    required String zeroFileName,
    required String panchayatLabel,
    required String financialYear,
    required UserModel actor,
  }) async {
    final existingMeta = await fetchMusterPendingMeta(gpId);
    final nextVersion = (existingMeta?.version ?? 0) + 1;

    final existingSnap = await _musterChunksRef(gpId).get();
    final existingChunkIds = existingSnap.docs
        .where((d) => d.id.startsWith('chunk_'))
        .map((d) => d.id)
        .toSet();

    const int rowsPerChunk = 600;
    const int chunksPerBatch = 8;
    final totalPending = pendingRows.length;
    final totalChunks =
        totalPending == 0 ? 0 : (totalPending / rowsPerChunk).ceil();
    final newChunkIds = <String>{};

    for (int chunkStart = 0;
        chunkStart < totalChunks;
        chunkStart += chunksPerBatch) {
      final chunkEnd = (chunkStart + chunksPerBatch < totalChunks)
          ? chunkStart + chunksPerBatch
          : totalChunks;

      final batch = _db.batch();
      for (int c = chunkStart; c < chunkEnd; c++) {
        final startIdx = c * rowsPerChunk;
        final endIdx = (startIdx + rowsPerChunk < totalPending)
            ? startIdx + rowsPerChunk
            : totalPending;

        final chunkItems = pendingRows
            .sublist(startIdx, endIdx)
            .map((e) => e.toCompactMap())
            .toList();

        final docId = _chunkDocId(c);
        newChunkIds.add(docId);
        batch.set(_musterChunksRef(gpId).doc(docId), {
          'index': c,
          'version': nextVersion,
          'count': chunkItems.length,
          'items': chunkItems,
        });
      }
      await batch.commit();
    }

    final leftoverIds = existingChunkIds.difference(newChunkIds).toList();
    const int maxDeletePerBatch = 400;
    for (int i = 0; i < leftoverIds.length; i += maxDeletePerBatch) {
      final end = (i + maxDeletePerBatch < leftoverIds.length)
          ? i + maxDeletePerBatch
          : leftoverIds.length;
      final delBatch = _db.batch();
      for (int j = i; j < end; j++) {
        delBatch.delete(_musterChunksRef(gpId).doc(leftoverIds[j]));
      }
      await delBatch.commit();
    }

    final newMeta = MusterPendingMeta(
      version: nextVersion,
      chunkCount: totalChunks,
      totalIssued: totalIssued,
      totalFilled: totalFilled,
      totalZeroAttendance: totalZeroAttendance,
      totalPending: totalPending,
      issuedFileName: issuedFileName,
      filledFileName: filledFileName,
      zeroFileName: zeroFileName,
      panchayatLabel: panchayatLabel,
      financialYear: financialYear,
      uploadedBy: '${actor.userName} (${actor.userId})',
      uploadedAt: DateTime.now(),
    );

    await _musterChunksRef(gpId).doc('meta').set(newMeta.toMap());
    _musterMemoryCache[gpId] = MusterPendingData(meta: newMeta, rows: pendingRows);

    await logActivity(
      gpId,
      'Muster Roll Pending Synced',
      'Issued: $totalIssued, Filled: $totalFilled, Zero: $totalZeroAttendance → Pending: $totalPending',
      actor,
    );

    return newMeta;
  }

  Future<void> clearMusterPendingData(
    String gpId, {
    UserModel? actor,
  }) async {
    const int batchSize = 400;
    while (true) {
      final snap = await _musterChunksRef(gpId).limit(batchSize).get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
    _musterMemoryCache.remove(gpId);
    if (actor != null) {
      await logActivity(
        gpId,
        'Muster Roll Pending Cleared',
        'Saved pending muster data cleared',
        actor,
      );
    }
  }
}
