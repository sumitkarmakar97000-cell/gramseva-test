import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/job_card_model.dart';
import '../../core/models/job_card_status_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/selection_model.dart';
import '../../core/services/firestore_service.dart';

enum StatusFilter { all, currentSubmitted, currentPending, hasHistory }

enum RegisterStatusFilter { all, kycDone, kycPending, deleted, withDemand }

class JobCardStatusScreen extends StatelessWidget {
  final PanchayatModel panchayat;
  final List<JobCardModel>? initialCards;
  final String initialQuery;

  const JobCardStatusScreen({
    super.key,
    required this.panchayat,
    this.initialCards,
    this.initialQuery = '',
  });

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);
    return Scaffold(
      backgroundColor: const Color(0xFFFDF6F0),
      appBar: AppBar(
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Job Card Status Check',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              '${panchayat.name} • ${panchayat.effectiveBatchName}',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      body: JobCardStatusView(
        panchayat: panchayat,
        initialCards: initialCards,
        initialQuery: initialQuery,
      ),
    );
  }
}

class JobCardStatusView extends StatefulWidget {
  final PanchayatModel panchayat;
  final List<JobCardModel>? initialCards;
  final String initialQuery;
  final String initialVillage;
  final VoidCallback? onApplyForWorkTap;

  const JobCardStatusView({
    super.key,
    required this.panchayat,
    this.initialCards,
    this.initialQuery = '',
    this.initialVillage = '',
    this.onApplyForWorkTap,
  });

  @override
  State<JobCardStatusView> createState() => _JobCardStatusViewState();
}

class _JobCardStatusViewState extends State<JobCardStatusView> {
  final FirestoreService _firestoreService = FirestoreService();
  late final TextEditingController _searchController;

  // Fallback Master Job Cards (when 9-col Status Excel hasn't been uploaded)
  List<JobCardModel> _cards = [];

  // 9-Column Official Status Register
  JobCardStatusMeta? _statusMeta;
  List<JobCardStatusEntry> _statusEntries = [];
  Map<String, List<JobCardStatusEntry>> _entriesByJobCard = {};
  List<String> _villages = ['All'];
  String _selectedVillage = 'All';
  RegisterStatusFilter _registerFilter = RegisterStatusFilter.all;
  String? _statusLoadNotice;

  Map<String, List<SelectionModel>> _historyByKey = {};
  bool _loading = true;
  String? _error;
  String _query = '';
  StatusFilter _filter = StatusFilter.all;

  String _lookupKey(String cardNo, String name) =>
      '${cardNo.trim().toLowerCase()}||${name.trim().toLowerCase()}';

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery.trim();
    _searchController = TextEditingController(text: widget.initialQuery);
    _loadData();
  }

  @override
  void didUpdateWidget(covariant JobCardStatusView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != oldWidget.initialQuery &&
        widget.initialQuery.trim() != _query) {
      _query = widget.initialQuery.trim();
      _searchController.text = widget.initialQuery;
    }
    if (widget.initialCards != null &&
        widget.initialCards != oldWidget.initialCards) {
      _cards = List<JobCardModel>.from(widget.initialCards!);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
      _statusLoadNotice = null;
    });
    try {
      JobCardStatusRegisterData statusData =
          const JobCardStatusRegisterData(meta: null, entries: []);
      String? statusNotice;

      final statusFuture = _firestoreService
          .fetchJobCardStatusRegister(
            widget.panchayat.id,
            forceRefresh: forceRefresh,
          )
          .catchError((Object e) {
        final msg = e.toString();
        if (msg.contains('permission-denied') ||
            msg.contains('Missing or insufficient permissions')) {
          statusNotice =
              '৯-কলাম Status Register পড়ার জন্য Firebase Firestore Rules আপডেট প্রয়োজন। আপাতত Master Job Card তালিকা দেখানো হচ্ছে।';
        }
        return const JobCardStatusRegisterData(meta: null, entries: []);
      });

      final selectionsFuture =
          _firestoreService.fetchAllGpSelections(widget.panchayat.id);

      final results = await Future.wait([statusFuture, selectionsFuture]);
      statusData = results[0] as JobCardStatusRegisterData;
      final selections = results[1] as List<SelectionModel>;

      final map = <String, List<SelectionModel>>{};
      for (final sel in selections) {
        final key = _lookupKey(sel.jobCardNumber, sel.name);
        map.putIfAbsent(key, () => []).add(sel);
      }

      List<JobCardModel> fallbackCards = const [];
      if (statusData.entries.isEmpty) {
        fallbackCards = (!forceRefresh &&
                widget.initialCards != null &&
                widget.initialCards!.isNotEmpty)
            ? List<JobCardModel>.from(widget.initialCards!)
            : await _firestoreService.fetchJobCardsCached(
                widget.panchayat,
                forceRefresh: forceRefresh,
              );
        fallbackCards.sort((a, b) {
          final c = a.jobCardNumber.compareTo(b.jobCardNumber);
          return c != 0 ? c : a.name.compareTo(b.name);
        });
      }

      final byJc = <String, List<JobCardStatusEntry>>{};
      final villageSet = <String>{};
      for (final entry in statusData.entries) {
        final jcKey = entry.jobCardNumber.trim().toLowerCase();
        byJc.putIfAbsent(jcKey, () => []).add(entry);
        if (entry.village.isNotEmpty) {
          villageSet.add(entry.village);
        }
      }

      final villageList = <String>[
        'All',
        ...(statusData.meta != null && statusData.meta!.villages.isNotEmpty
            ? statusData.meta!.villages
            : villageSet.toList()),
      ];

      if (!mounted) return;
      final preferredVillage = widget.initialVillage.trim().toLowerCase();
      var resolvedVillage = _selectedVillage;
      if (resolvedVillage == 'All' && preferredVillage.isNotEmpty) {
        final match = villageList.where(
          (v) => v != 'All' && v.toLowerCase() == preferredVillage,
        );
        if (match.isNotEmpty) {
          resolvedVillage = match.first;
        }
      }
      if (!villageList.contains(resolvedVillage)) {
        resolvedVillage = 'All';
      }

      setState(() {
        _statusMeta = statusData.meta;
        _statusEntries = statusData.entries;
        _entriesByJobCard = byJc;
        _villages = villageList;
        _selectedVillage = resolvedVillage;
        _statusLoadNotice = statusNotice;
        _cards = fallbackCards;
        _historyByKey = map;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  bool _matchesQuery(JobCardModel card, String q) {
    if (q.isEmpty) return true;
    final lowerQ = q.toLowerCase();
    return card.jobCardNumber.toLowerCase().contains(lowerQ) ||
        card.name.toLowerCase().contains(lowerQ) ||
        card.sansad.toLowerCase().contains(lowerQ);
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'তারিখ অজানা';
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
  }

  ({Color bg, Color fg, IconData icon}) _statusStyle(String status) {
    final lower = status.toLowerCase();
    if (lower.contains('done') || lower == 'active') {
      return (
        bg: Colors.green.shade100,
        fg: Colors.green.shade900,
        icon: Icons.verified,
      );
    }
    if (lower.contains('pending')) {
      return (
        bg: Colors.amber.shade100,
        fg: Colors.orange.shade900,
        icon: Icons.hourglass_top,
      );
    }
    if (lower.contains('deleted') || lower.contains('cancel')) {
      return (
        bg: Colors.red.shade100,
        fg: Colors.red.shade900,
        icon: Icons.cancel_outlined,
      );
    }
    return (
      bg: Colors.blueGrey.shade100,
      fg: Colors.blueGrey.shade900,
      icon: Icons.badge_outlined,
    );
  }

  List<SelectionModel> _findWorkHistoryForEntry(JobCardStatusEntry entry) {
    final exact = _historyByKey[_lookupKey(
        entry.jobCardNumber, entry.applicantName)];
    if (exact != null && exact.isNotEmpty) return exact;

    final cleanName = entry.applicantName.replaceAll('*', '').trim();
    if (cleanName != entry.applicantName) {
      final cleanHits =
          _historyByKey[_lookupKey(entry.jobCardNumber, cleanName)];
      if (cleanHits != null && cleanHits.isNotEmpty) return cleanHits;
    }
    return const [];
  }

  void _showStatusEntryDetails(JobCardStatusEntry entry) {
    final family = _entriesByJobCard[entry.jobCardNumber.trim().toLowerCase()] ??
        [entry];
    final history = _findWorkHistoryForEntry(entry);
    final style = _statusStyle(entry.status);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => SingleChildScrollView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: style.bg,
                    child: Icon(style.icon, color: style.fg),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.applicantName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          entry.jobCardNumber,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Colors.grey.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: style.bg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      entry.status.isEmpty ? 'Unknown' : entry.status,
                      style: TextStyle(
                        color: style.fg,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Column(
                  children: [
                    _DetailRow(
                      label: 'S.No.',
                      value: entry.sNo.isEmpty ? '-' : entry.sNo,
                    ),
                    _DetailRow(
                      label: 'Village / Sansad',
                      value: entry.village.isEmpty ? '-' : entry.village,
                    ),
                    _DetailRow(
                      label: 'Head of HouseHold',
                      value: entry.headOfHousehold.isEmpty
                          ? '-'
                          : entry.headOfHousehold,
                    ),
                    _DetailRow(
                      label: 'Father / Husband',
                      value: entry.fatherOrHusbandName.isEmpty
                          ? '-'
                          : entry.fatherOrHusbandName,
                    ),
                    _DetailRow(
                      label: 'Caste',
                      value: entry.caste.isEmpty ? '-' : entry.caste,
                    ),
                    _DetailRow(
                      label: 'Gender',
                      value: entry.gender.isEmpty ? '-' : entry.gender,
                    ),
                    _DetailRow(
                      label: 'Job-card Issue Date',
                      value: entry.issueDate.isEmpty ? '-' : entry.issueDate,
                    ),
                    if (entry.aadhaarSeeded.isNotEmpty)
                      _DetailRow(
                        label: 'Aadhaar Seeded',
                        value: entry.aadhaarSeeded,
                      ),
                    if (entry.abpsEnabled.isNotEmpty)
                      _DetailRow(
                        label: 'Enabled for ABPS',
                        value: entry.abpsEnabled,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Family / Same Job Card Members (${family.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              ...family.map((member) {
                final mStyle = _statusStyle(member.status);
                final isCurrent = member.applicantName == entry.applicantName &&
                    member.sNo == entry.sNo;
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isCurrent ? Colors.blue.shade50 : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isCurrent
                          ? Colors.blue.shade300
                          : Colors.grey.shade300,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              member.applicantName,
                              style: TextStyle(
                                fontWeight: isCurrent
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            Text(
                              'Gender: ${member.gender.isEmpty ? '-' : member.gender}'
                              '${member.fatherOrHusbandName.isNotEmpty ? ' • Father/Husband: ${member.fatherOrHusbandName}' : ''}',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: mStyle.bg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          member.status.isEmpty ? '-' : member.status,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: mStyle.fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(height: 24),
              Text(
                'Work Demand History (${history.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (history.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'এই আবেদনকারীর নামে এখনো কোনো Work Demand আবেদন জমা পড়েনি।',
                    style: TextStyle(fontSize: 13),
                  ),
                )
              else
                ...history.map((sel) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.green.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sel.batchName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Submitted by: ${sel.userName.isEmpty ? sel.userId : '${sel.userName} (${sel.userId})'}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          Text(
                            'তারিখ: ${_formatDate(sel.submittedAt ?? sel.selectedAt)}',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade700),
                          ),
                        ],
                      ),
                    )),
              if (widget.onApplyForWorkTap != null && !entry.isDeleted) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE65100),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.work_outline),
                    label: const Text('Apply for Work পেজে যান'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      widget.onApplyForWorkTap!();
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showCardDetails(
    JobCardModel card,
    List<SelectionModel> history,
    List<SelectionModel> currentBatchSelections,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => SingleChildScrollView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: currentBatchSelections.isNotEmpty
                        ? Colors.green.shade100
                        : Colors.orange.shade100,
                    child: Icon(
                      currentBatchSelections.isNotEmpty
                          ? Icons.verified
                          : Icons.badge_outlined,
                      color: currentBatchSelections.isNotEmpty
                          ? Colors.green.shade800
                          : const Color(0xFFE65100),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          card.jobCardNumber,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Colors.grey.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (card.sansad.isNotEmpty)
                    Chip(
                      avatar: const Icon(Icons.location_on, size: 16),
                      label: Text('Sansad/Booth: ${card.sansad}'),
                    ),
                  Chip(
                    avatar: Icon(
                      currentBatchSelections.isNotEmpty
                          ? Icons.check_circle
                          : Icons.hourglass_empty,
                      size: 16,
                      color: currentBatchSelections.isNotEmpty
                          ? Colors.green.shade800
                          : Colors.orange.shade800,
                    ),
                    backgroundColor: currentBatchSelections.isNotEmpty
                        ? Colors.green.shade50
                        : Colors.orange.shade50,
                    label: Text(
                      currentBatchSelections.isNotEmpty
                          ? 'Current Batch: Submitted'
                          : 'Current Batch: Pending',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Panchayat: ${widget.panchayat.name}'
                '${widget.panchayat.block.isNotEmpty ? ' • Block: ${widget.panchayat.block}' : ''}'
                '${widget.panchayat.district.isNotEmpty ? ' • Dist: ${widget.panchayat.district}' : ''}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
              ),
              const Divider(height: 24),
              Text(
                'Work Demand History (${history.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              if (history.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'এই Job Card-এ এখনো কোনো Work Demand জমা পড়েনি।',
                    style: TextStyle(fontSize: 13),
                  ),
                )
              else
                ...history.map((sel) {
                  final isCurrent =
                      sel.batchId == widget.panchayat.effectiveBatchId;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? Colors.green.shade50
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isCurrent
                            ? Colors.green.shade300
                            : Colors.grey.shade300,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                sel.batchName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: sel.isSubmitted
                                    ? Colors.green.shade700
                                    : Colors.orange.shade700,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                sel.isSubmitted ? 'Submitted' : 'Selected',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Submitted by: ${sel.userName.isEmpty ? sel.userId : '${sel.userName} (${sel.userId})'}',
                          style: TextStyle(
                            color: Colors.grey.shade800,
                            fontSize: 12.5,
                          ),
                        ),
                        Text(
                          'তারিখ: ${_formatDate(sel.submittedAt ?? sel.selectedAt)}',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              if (widget.onApplyForWorkTap != null &&
                  currentBatchSelections.isEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE65100),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.work_outline),
                    label: const Text('Apply for Work পেজে যান'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      widget.onApplyForWorkTap!();
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusRegisterBody() {
    const skyBlue = Color(0xFF0284C7);
    final lowerQ = _query.toLowerCase();

    int villageAllCount = 0;
    int doneCount = 0;
    int pendingCount = 0;
    int deletedCount = 0;
    int withDemandCount = 0;

    final filtered = <JobCardStatusEntry>[];

    for (final entry in _statusEntries) {
      if (_selectedVillage != 'All' && entry.village != _selectedVillage) {
        continue;
      }
      villageAllCount++;
      if (entry.isKycDone) doneCount++;
      if (entry.isKycPending) pendingCount++;
      if (entry.isDeleted) deletedCount++;

      final hasDemand = _findWorkHistoryForEntry(entry).isNotEmpty;
      if (hasDemand) withDemandCount++;

      if (!entry.matchesQuery(lowerQ)) continue;

      switch (_registerFilter) {
        case RegisterStatusFilter.all:
          break;
        case RegisterStatusFilter.kycDone:
          if (!entry.isKycDone) continue;
        case RegisterStatusFilter.kycPending:
          if (!entry.isKycPending) continue;
        case RegisterStatusFilter.deleted:
          if (!entry.isDeleted) continue;
        case RegisterStatusFilter.withDemand:
          if (!hasDemand) continue;
      }

      filtered.add(entry);
    }

    final householdsCount = _statusMeta?.totalHouseholds ?? _entriesByJobCard.length;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Job Card Status Register (${_statusEntries.length} জন)',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        Text(
                          '$householdsCount টি Job Card (পরিবার)'
                          '${_statusMeta?.fileName.isNotEmpty == true ? ' • ${_statusMeta!.fileName}' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _loadData(forceRefresh: true),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search, color: skyBlue),
                        hintText:
                            'নাম, Head of Household, পিতা/স্বামী বা Job Card নম্বর...',
                        filled: true,
                        fillColor: const Color(0xFFF9FAFB),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                              )
                            : null,
                      ),
                      onChanged: (v) => setState(() => _query = v.trim()),
                    ),
                  ),
                  if (_villages.length > 2) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 170,
                      child: DropdownButtonFormField<String>(
                        initialValue: _selectedVillage,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Village',
                          filled: true,
                          fillColor: const Color(0xFFF9FAFB),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: _villages
                            .map((v) => DropdownMenuItem(
                                  value: v,
                                  child: Text(
                                    v == 'All' ? 'All Villages' : v,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _selectedVillage = v);
                          }
                        },
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('সবগুলো ($villageAllCount)'),
                      selected: _registerFilter == RegisterStatusFilter.all,
                      onSelected: (_) => setState(
                          () => _registerFilter = RegisterStatusFilter.all),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('e-KYC Done ($doneCount)'),
                      selected: _registerFilter == RegisterStatusFilter.kycDone,
                      selectedColor: Colors.green.shade100,
                      onSelected: (_) => setState(
                          () => _registerFilter = RegisterStatusFilter.kycDone),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('e-KYC Pending ($pendingCount)'),
                      selected:
                          _registerFilter == RegisterStatusFilter.kycPending,
                      selectedColor: Colors.amber.shade100,
                      onSelected: (_) => setState(() =>
                          _registerFilter = RegisterStatusFilter.kycPending),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Deleted ($deletedCount)'),
                      selected: _registerFilter == RegisterStatusFilter.deleted,
                      selectedColor: Colors.red.shade100,
                      onSelected: (_) => setState(
                          () => _registerFilter = RegisterStatusFilter.deleted),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Work Demand ($withDemandCount)'),
                      selected:
                          _registerFilter == RegisterStatusFilter.withDemand,
                      selectedColor: Colors.blue.shade100,
                      onSelected: (_) => setState(() =>
                          _registerFilter = RegisterStatusFilter.withDemand),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _query.isEmpty
                          ? 'এই ফিল্টারে কোনো Job Card পাওয়া যায়নি।'
                          : '"$_query" দিয়ে কোনো নাম বা Job Card পাওয়া যায়নি।',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final entry = filtered[index];
                    final style = _statusStyle(entry.status);
                    final hasDemand =
                        _findWorkHistoryForEntry(entry).isNotEmpty;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      elevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: entry.isDeleted
                              ? Colors.red.shade200
                              : entry.isKycDone
                                  ? Colors.green.shade200
                                  : Colors.orange.shade200,
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        onTap: () => _showStatusEntryDetails(entry),
                        leading: CircleAvatar(
                          backgroundColor: style.bg,
                          child: Icon(style.icon, color: style.fg, size: 20),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.applicantName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: style.bg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                entry.status.isEmpty ? '-' : entry.status,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: style.fg,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${entry.jobCardNumber}'
                                '${entry.village.isNotEmpty ? ' • ${entry.village}' : ''}',
                                style: TextStyle(
                                  color: Colors.grey.shade900,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (entry.headOfHousehold.isNotEmpty)
                                    'Head: ${entry.headOfHousehold}',
                                  if (entry.fatherOrHusbandName.isNotEmpty)
                                    'F/H: ${entry.fatherOrHusbandName}',
                                  if (entry.caste.isNotEmpty) entry.caste,
                                  if (entry.gender.isNotEmpty) entry.gender,
                                  if (entry.issueDate.isNotEmpty)
                                    'Issue: ${entry.issueDate}',
                                ].join(' • '),
                                style: TextStyle(
                                  color: Colors.grey.shade700,
                                  fontSize: 12,
                                ),
                              ),
                              if (entry.aadhaarSeeded.isNotEmpty ||
                                  entry.abpsEnabled.isNotEmpty ||
                                  hasDemand)
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (entry.aadhaarSeeded.isNotEmpty)
                                        _MiniTag(
                                          text:
                                              'Aadhaar: ${entry.aadhaarSeeded}',
                                          isGood: entry.aadhaarSeeded
                                                  .toLowerCase() ==
                                              'yes',
                                        ),
                                      if (entry.abpsEnabled.isNotEmpty)
                                        _MiniTag(
                                          text: 'ABPS: ${entry.abpsEnabled}',
                                          isGood:
                                              entry.abpsEnabled.toLowerCase() ==
                                                  'yes',
                                        ),
                                      if (hasDemand)
                                        const _MiniTag(
                                          text: 'Work Demand Recorded',
                                          isGood: true,
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const skyBlue = Color(0xFF0284C7);
    final currentBatchId = widget.panchayat.effectiveBatchId;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 42),
              const SizedBox(height: 10),
              Text('স্ট্যাটাস লোড করতে সমস্যা হয়েছে:\n$_error',
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => _loadData(forceRefresh: true),
                icon: const Icon(Icons.refresh),
                label: const Text('পুনরায় চেষ্টা করুন'),
              ),
            ],
          ),
        ),
      );
    }

    // Use 9-column Status Register when available
    if (_statusEntries.isNotEmpty) {
      return _buildStatusRegisterBody();
    }

    int submittedCurrentCount = 0;
    int pendingCurrentCount = 0;
    int historyCount = 0;

    final filtered = <JobCardModel>[];
    for (final card in _cards) {
      final hist = _historyByKey[_lookupKey(card.jobCardNumber, card.name)] ??
          const <SelectionModel>[];
      final currentHits =
          hist.where((s) => s.batchId == currentBatchId).toList();
      final isCurrentSubmitted = currentHits.isNotEmpty;

      if (isCurrentSubmitted) {
        submittedCurrentCount++;
      } else {
        pendingCurrentCount++;
      }
      if (hist.isNotEmpty) {
        historyCount++;
      }

      if (!_matchesQuery(card, _query)) continue;
      if (_filter == StatusFilter.currentSubmitted && !isCurrentSubmitted) {
        continue;
      }
      if (_filter == StatusFilter.currentPending && isCurrentSubmitted) {
        continue;
      }
      if (_filter == StatusFilter.hasHistory && hist.isEmpty) {
        continue;
      }
      filtered.add(card);
    }

    return Column(
      children: [
        if (_statusLoadNotice != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.amber.shade100,
            child: Text(
              _statusLoadNotice!,
              style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
            ),
          ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Job Card Status Check (${_cards.length} টি কার্ড)',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _loadData(forceRefresh: true),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, color: skyBlue),
                  hintText:
                      'শ্রমিকের নাম অথবা Job Card নম্বর লিখে খুঁজুন...',
                  filled: true,
                  fillColor: const Color(0xFFF9FAFB),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('সবগুলো (${_cards.length})'),
                      selected: _filter == StatusFilter.all,
                      onSelected: (_) =>
                          setState(() => _filter = StatusFilter.all),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                          'Submitted in Batch ($submittedCurrentCount)'),
                      selected: _filter == StatusFilter.currentSubmitted,
                      selectedColor: Colors.green.shade100,
                      onSelected: (_) => setState(
                          () => _filter = StatusFilter.currentSubmitted),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Pending ($pendingCurrentCount)'),
                      selected: _filter == StatusFilter.currentPending,
                      selectedColor: Colors.orange.shade100,
                      onSelected: (_) =>
                          setState(() => _filter = StatusFilter.currentPending),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('With History ($historyCount)'),
                      selected: _filter == StatusFilter.hasHistory,
                      selectedColor: Colors.blue.shade100,
                      onSelected: (_) =>
                          setState(() => _filter = StatusFilter.hasHistory),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _query.isEmpty
                          ? 'এই ফিল্টারে কোনো Job Card পাওয়া যায়নি।'
                          : '"$_query" দিয়ে কোনো নাম বা Job Card পাওয়া যায়নি।',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final card = filtered[index];
                    final hist = _historyByKey[
                            _lookupKey(card.jobCardNumber, card.name)] ??
                        const <SelectionModel>[];
                    final currentHits =
                        hist.where((s) => s.batchId == currentBatchId).toList();
                    final isCurrentSubmitted = currentHits.isNotEmpty;
                    final latest = hist.isNotEmpty ? hist.first : null;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      elevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isCurrentSubmitted
                              ? Colors.green.shade300
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        onTap: () =>
                            _showCardDetails(card, hist, currentHits),
                        leading: CircleAvatar(
                          backgroundColor: isCurrentSubmitted
                              ? Colors.green.shade50
                              : Colors.blue.shade50,
                          child: Icon(
                            isCurrentSubmitted
                                ? Icons.check_circle
                                : Icons.badge_outlined,
                            color: isCurrentSubmitted
                                ? Colors.green.shade700
                                : skyBlue,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                card.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isCurrentSubmitted
                                    ? Colors.green.shade100
                                    : Colors.orange.shade50,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                isCurrentSubmitted
                                    ? 'Submitted'
                                    : 'Not Applied',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isCurrentSubmitted
                                      ? Colors.green.shade900
                                      : Colors.orange.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Job Card: ${card.jobCardNumber}'
                                '${card.sansad.isNotEmpty ? ' • ${card.sansad}' : ''}',
                                style: TextStyle(
                                  color: Colors.grey.shade800,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13,
                                ),
                              ),
                              if (latest != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    'সর্বশেষ আবেদন: ${latest.batchName} (${latest.userName.isEmpty ? latest.userId : latest.userName})',
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 135,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const Text(': ', style: TextStyle(fontWeight: FontWeight.bold)),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1F2937),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final String text;
  final bool isGood;

  const _MiniTag({required this.text, required this.isGood});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isGood ? Colors.teal.shade50 : Colors.orange.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isGood ? Colors.teal.shade200 : Colors.orange.shade200,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: isGood ? Colors.teal.shade900 : Colors.orange.shade900,
        ),
      ),
    );
  }
}
