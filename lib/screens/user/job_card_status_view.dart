import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/job_card_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/selection_model.dart';
import '../../core/services/firestore_service.dart';

enum StatusFilter { all, currentSubmitted, currentPending, hasHistory }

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
  final VoidCallback? onApplyForWorkTap;

  const JobCardStatusView({
    super.key,
    required this.panchayat,
    this.initialCards,
    this.initialQuery = '',
    this.onApplyForWorkTap,
  });

  @override
  State<JobCardStatusView> createState() => _JobCardStatusViewState();
}

class _JobCardStatusViewState extends State<JobCardStatusView> {
  final FirestoreService _firestoreService = FirestoreService();
  late final TextEditingController _searchController;

  List<JobCardModel> _cards = [];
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
    });
    try {
      final cardsFuture = (!forceRefresh &&
              widget.initialCards != null &&
              widget.initialCards!.isNotEmpty)
          ? Future.value(List<JobCardModel>.from(widget.initialCards!))
          : _firestoreService.fetchJobCardsCached(
              widget.panchayat,
              forceRefresh: forceRefresh,
            );

      final results = await Future.wait([
        cardsFuture,
        _firestoreService.fetchAllGpSelections(widget.panchayat.id),
      ]);

      final cards = List<JobCardModel>.from(results[0] as List<JobCardModel>);
      cards.sort((a, b) {
        final c = a.jobCardNumber.compareTo(b.jobCardNumber);
        return c != 0 ? c : a.name.compareTo(b.name);
      });

      final selections = results[1] as List<SelectionModel>;
      final map = <String, List<SelectionModel>>{};
      for (final sel in selections) {
        final key = _lookupKey(sel.jobCardNumber, sel.name);
        map.putIfAbsent(key, () => []).add(sel);
      }

      if (!mounted) return;
      setState(() {
        _cards = cards;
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
