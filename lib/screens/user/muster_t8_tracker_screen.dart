import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/muster_roll_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';

enum _MusterSortMode {
  mostOverdue,
  oldestEndDate,
  newestEndDate,
  emrNo,
}

class MusterT8TrackerScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel currentUser;
  final bool readOnly;

  const MusterT8TrackerScreen({
    super.key,
    required this.panchayat,
    required this.currentUser,
    this.readOnly = false,
  });

  @override
  State<MusterT8TrackerScreen> createState() => _MusterT8TrackerScreenState();
}

class _MusterT8TrackerScreenState extends State<MusterT8TrackerScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _exporting = false;
  bool _showUploadPanel = true;
  bool _showWorkSummary = false;

  MusterPendingMeta? _meta;
  List<MusterRollRow> _pendingRows = [];

  MusterReportParseResult? _pickedIssued;
  MusterReportParseResult? _pickedFilled;
  MusterReportParseResult? _pickedZero;

  MusterT8Bucket? _bucketFilter; // null = All
  _MusterSortMode _sortMode = _MusterSortMode.mostOverdue;
  String _searchQuery = '';

  bool get _canUpload =>
      !widget.readOnly &&
      (widget.currentUser.isGpAdmin ||
          widget.currentUser.isOfficeStaff ||
          widget.currentUser.isSuperAdmin);

  bool get _canClear =>
      !widget.readOnly &&
      (widget.currentUser.isGpAdmin || widget.currentUser.isSuperAdmin);

  @override
  void initState() {
    super.initState();
    _loadSyncedData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSyncedData({bool forceRefresh = false}) async {
    setState(() => _loading = true);
    try {
      final data = await _firestoreService.fetchMusterPendingData(
        widget.panchayat.id,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _meta = data.meta;
        _pendingRows = data.rows;
        _showUploadPanel = _canUpload && data.meta == null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text('ডেটা লোড করতে সমস্যা: $e'),
        ),
      );
    }
  }

  Future<void> _pickFile(int slot) async {
    try {
      final res = await _excelService.pickAndParseMusterReport();
      if (res == null || !mounted) return;

      setState(() {
        if (slot == 1) {
          _pickedIssued = res;
        } else if (slot == 2) {
          _pickedFilled = res;
        } else {
          _pickedZero = res;
        }
      });

      if (_pickedIssued != null &&
          _pickedFilled != null &&
          _pickedFilled!.rows.length > _pickedIssued!.rows.length) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.orange.shade800,
            content: const Text(
              'সতর্কতা: Filled ফাইলে Issued-এর চেয়ে বেশি রো রয়েছে। ফাইল দুটি অদলবদল হয়নি তো?',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text('ফাইল পড়তে সমস্যা: $e'),
        ),
      );
    }
  }

  Future<void> _matchAndSave() async {
    if (_pickedIssued == null || _pickedFilled == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('অনুগ্রহ করে Issued এবং Filled — দুটি ফাইলই সিলেক্ট করুন।'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final pending = _excelService.matchPendingMusterRolls(
        issuedRows: _pickedIssued!.rows,
        filledRows: _pickedFilled!.rows,
        zeroAttendanceRows: _pickedZero?.rows ?? const [],
      );

      final gpLabel = _pickedIssued!.panchayatLabel.isNotEmpty
          ? _pickedIssued!.panchayatLabel
          : widget.panchayat.name;
      final fy = _pickedIssued!.financialYear.isNotEmpty
          ? _pickedIssued!.financialYear
          : _pickedFilled!.financialYear;

      final savedMeta = await _firestoreService.saveMusterPendingData(
        gpId: widget.panchayat.id,
        pendingRows: pending,
        totalIssued: _pickedIssued!.rows.length,
        totalFilled: _pickedFilled!.rows.length,
        totalZeroAttendance: _pickedZero?.rows.length ?? 0,
        issuedFileName: _pickedIssued!.fileName,
        filledFileName: _pickedFilled!.fileName,
        zeroFileName: _pickedZero?.fileName ?? '',
        panchayatLabel: gpLabel,
        financialYear: fy,
        actor: widget.currentUser,
      );

      if (!mounted) return;
      setState(() {
        _meta = savedMeta;
        _pendingRows = pending;
        _showUploadPanel = false;
        _bucketFilter = null;
        _saving = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(
            'ম্যাচিং সম্পন্ন! মোট ${pending.length} টি Pending Muster Roll সেভ হয়েছে।',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text('সেভ করতে সমস্যা: $e'),
        ),
      );
    }
  }

  Future<void> _clearSavedData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Saved Muster Data মুছবেন?'),
        content: const Text(
          'সংরক্ষিত Pending Muster Roll ডেটা মুছে ফেলা হবে। পরে আবার Excel View ফাইল আপলোড করতে পারবেন।',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('না'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('হ্যাঁ, মুছুন'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _saving = true);
    try {
      await _firestoreService.clearMusterPendingData(
        widget.panchayat.id,
        actor: widget.currentUser,
      );
      if (!mounted) return;
      setState(() {
        _meta = null;
        _pendingRows = [];
        _showUploadPanel = _canUpload;
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Error: $e')),
      );
    }
  }

  Future<void> _exportExcel(List<MusterRollRow> rowsToExport) async {
    if (_exporting || rowsToExport.isEmpty) return;
    setState(() => _exporting = true);
    try {
      final res = await _excelService.generateMusterPendingExcel(
        filePrefix: widget.panchayat.code,
        pendingRows: rowsToExport,
        panchayatName: widget.panchayat.name,
        meta: _meta,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(
            res.isWebDownload
                ? '${rowsToExport.length} টি Pending Muster Roll Excel ডাউনলোড হয়েছে!'
                : 'Excel সেভ হয়েছে:\n${res.path}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Export Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  List<MusterRollRow> _filteredSortedRows(DateTime now) {
    final q = _searchQuery.trim().toLowerCase();
    final filtered = _pendingRows.where((r) {
      if (_bucketFilter != null && r.bucketAt(now) != _bucketFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${r.emrNo} ${r.projectCode} ${r.projectName} ${r.dateFrom} ${r.dateTo} ${r.gp}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      switch (_sortMode) {
        case _MusterSortMode.mostOverdue:
          final da = a.daysSinceCloseAt(now) ?? -99999;
          final db = b.daysSinceCloseAt(now) ?? -99999;
          final c = db.compareTo(da);
          return c != 0 ? c : a.emrNo.compareTo(b.emrNo);
        case _MusterSortMode.oldestEndDate:
          final dtA = a.parsedDateTo ?? DateTime(2099);
          final dtB = b.parsedDateTo ?? DateTime(2099);
          final c = dtA.compareTo(dtB);
          return c != 0 ? c : a.emrNo.compareTo(b.emrNo);
        case _MusterSortMode.newestEndDate:
          final dtA = a.parsedDateTo ?? DateTime(1990);
          final dtB = b.parsedDateTo ?? DateTime(1990);
          final c = dtB.compareTo(dtA);
          return c != 0 ? c : a.emrNo.compareTo(b.emrNo);
        case _MusterSortMode.emrNo:
          final na = int.tryParse(a.emrNo) ?? 0;
          final nb = int.tryParse(b.emrNo) ?? 0;
          if (na != 0 && nb != 0 && na != nb) return na.compareTo(nb);
          return a.emrNo.compareTo(b.emrNo);
      }
    });
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const saffronDark = Color(0xFFBF360C);
    const saffronPrimary = Color(0xFFE65100);

    int overdueCount = 0;
    int withinT8Count = 0;
    int runningCount = 0;
    for (final r in _pendingRows) {
      switch (r.bucketAt(now)) {
        case MusterT8Bucket.overdue:
          overdueCount++;
          break;
        case MusterT8Bucket.withinT8:
          withinT8Count++;
          break;
        case MusterT8Bucket.running:
          runningCount++;
          break;
      }
    }

    final visibleRows = _filteredSortedRows(now);
    final workSummaries = _showWorkSummary
        ? MusterWorkSummary.summarize(visibleRows, now)
        : const <MusterWorkSummary>[];

    return Scaffold(
      backgroundColor: const Color(0xFFFFF8F3),
      appBar: AppBar(
        backgroundColor: saffronDark,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Muster Roll Pending & T+8 Tracker',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
            ),
            Text(
              '${widget.panchayat.name} • Unskilled e-Muster Reconciliation',
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (_canUpload && _meta != null)
            IconButton(
              tooltip: _showUploadPanel
                  ? 'আপলোড প্যানেল লুকান'
                  : 'নতুন রিপোর্ট আপলোড / আপডেট করুন',
              icon: Icon(
                _showUploadPanel ? Icons.expand_less : Icons.cloud_upload,
              ),
              onPressed: () =>
                  setState(() => _showUploadPanel = !_showUploadPanel),
            ),
          if (visibleRows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.green.shade700,
                ),
                onPressed:
                    _exporting ? null : () => _exportExcel(visibleRows),
                icon: _exporting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.download, size: 18),
                label: const Text('Excel'),
              ),
            ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : () => _loadSyncedData(forceRefresh: true),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1150),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_canUpload && _showUploadPanel) ...[
                              _buildUploadCard(saffronPrimary, saffronDark),
                              const SizedBox(height: 12),
                            ],
                            if (_meta != null) ...[
                              _buildMetaAndKpiStrip(
                                now: now,
                                overdueCount: overdueCount,
                                withinT8Count: withinT8Count,
                                runningCount: runningCount,
                              ),
                              const SizedBox(height: 10),
                              _buildToolbar(visibleRows.length),
                              const SizedBox(height: 10),
                            ],
                            Expanded(
                              child: _meta == null
                                  ? _buildEmptyState()
                                  : _showWorkSummary
                                      ? _buildWorkSummaryList(workSummaries)
                                      : _buildPendingMusterList(visibleRows, now),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildUploadCard(Color saffronPrimary, Color saffronDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.compare_arrows, color: saffronDark),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'সরকারি R4.2 রিপোর্ট ম্যাচ করুন (Unskilled Issued vs Filled)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              if (_canClear && _meta != null)
                TextButton.icon(
                  onPressed: _saving ? null : _clearSavedData,
                  icon: Icon(Icons.delete_outline,
                      size: 18, color: Colors.red.shade700),
                  label: Text(
                    'Clear',
                    style: TextStyle(color: Colors.red.shade700),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              '১) R4.2 পেজ থেকে Unskilled → Issued সংখ্যায় ক্লিক করে নিচের "Excel View" (.xls) ডাউনলোড করুন।\n'
              '২) একইভাবে Filled (এবং থাকলে Zero attendance)-এর "Excel View" ডাউনলোড করুন।\n'
              '৩) নিচের ফাইলগুলো দিয়ে Match চাপলেই Pending লিস্ট ও T+8 হিসাব সেভ হয়ে যাবে।',
              style: TextStyle(fontSize: 12.2, height: 1.4),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final cards = [
                _FileSlotTile(
                  stepLabel: '১. Issued Muster Roll *',
                  hintText: 'Unskilled Issued (.xls / .xlsx / .html)',
                  picked: _pickedIssued,
                  accentColor: Colors.indigo.shade700,
                  onTap: _saving ? null : () => _pickFile(1),
                ),
                _FileSlotTile(
                  stepLabel: '২. Filled Muster Roll *',
                  hintText: 'Unskilled Filled (.xls / .xlsx / .html)',
                  picked: _pickedFilled,
                  accentColor: Colors.green.shade700,
                  onTap: _saving ? null : () => _pickFile(2),
                ),
                _FileSlotTile(
                  stepLabel: '৩. Zero Attendance (ঐচ্ছিক)',
                  hintText: 'থাকলে দিন — Pending থেকে বাদ যাবে',
                  picked: _pickedZero,
                  accentColor: Colors.blueGrey.shade700,
                  onTap: _saving ? null : () => _pickFile(3),
                  onClear: _pickedZero == null
                      ? null
                      : () => setState(() => _pickedZero = null),
                ),
              ];

              if (constraints.maxWidth >= 760) {
                return Row(
                  children: [
                    for (int i = 0; i < cards.length; i++) ...[
                      Expanded(child: cards[i]),
                      if (i < cards.length - 1) const SizedBox(width: 10),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  cards[0],
                  const SizedBox(height: 8),
                  cards[1],
                  const SizedBox(height: 8),
                  cards[2],
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: saffronPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: (_saving ||
                          _pickedIssued == null ||
                          _pickedFilled == null)
                      ? null
                      : _matchAndSave,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.fact_check),
                  label: Text(
                    _saving
                        ? 'ম্যাচ ও সেভ হচ্ছে...'
                        : 'Match & Save Pending T+8 Report',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetaAndKpiStrip({
    required DateTime now,
    required int overdueCount,
    required int withinT8Count,
    required int runningCount,
  }) {
    final meta = _meta!;
    final uploadedText = meta.uploadedAt != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(meta.uploadedAt!)
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'রিপোর্ট GP: ${meta.panchayatLabel.isEmpty ? widget.panchayat.name : meta.panchayatLabel}'
                '${meta.financialYear.isNotEmpty ? " (FY ${meta.financialYear})" : ""}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
              Text(
                'Issued: ${meta.totalIssued}  |  Filled: ${meta.totalFilled}  |  Zero Att.: ${meta.totalZeroAttendance}',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade800),
              ),
              if (uploadedText.isNotEmpty)
                Text(
                  'আপডেট: $uploadedText (${meta.uploadedBy})',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterKpiPill(
              label: 'All Pending',
              count: _pendingRows.length,
              color: Colors.deepOrange.shade800,
              selected: _bucketFilter == null,
              onTap: () => setState(() => _bucketFilter = null),
            ),
            _FilterKpiPill(
              label: 'T+8 Crossed (Overdue)',
              count: overdueCount,
              color: Colors.red.shade700,
              selected: _bucketFilter == MusterT8Bucket.overdue,
              onTap: () => setState(() => _bucketFilter = MusterT8Bucket.overdue),
            ),
            _FilterKpiPill(
              label: 'Within T+8 (0–8 দিন)',
              count: withinT8Count,
              color: Colors.green.shade700,
              selected: _bucketFilter == MusterT8Bucket.withinT8,
              onTap: () =>
                  setState(() => _bucketFilter = MusterT8Bucket.withinT8),
            ),
            _FilterKpiPill(
              label: 'Running (শেষ হয়নি)',
              count: runningCount,
              color: Colors.blue.shade700,
              selected: _bucketFilter == MusterT8Bucket.running,
              onTap: () => setState(() => _bucketFilter = MusterT8Bucket.running),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildToolbar(int shownCount) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 320,
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
              hintText: 'E-MR No., Work Code বা কাজের নাম খুঁজুন...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade400),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<_MusterSortMode>(
              value: _sortMode,
              isDense: true,
              items: const [
                DropdownMenuItem(
                  value: _MusterSortMode.mostOverdue,
                  child: Text('বেশি দিন Pending আগে', style: TextStyle(fontSize: 13)),
                ),
                DropdownMenuItem(
                  value: _MusterSortMode.oldestEndDate,
                  child: Text('পুরনো End Date আগে', style: TextStyle(fontSize: 13)),
                ),
                DropdownMenuItem(
                  value: _MusterSortMode.newestEndDate,
                  child: Text('নতুন End Date আগে', style: TextStyle(fontSize: 13)),
                ),
                DropdownMenuItem(
                  value: _MusterSortMode.emrNo,
                  child: Text('E-MR No. অনুযায়ী', style: TextStyle(fontSize: 13)),
                ),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _sortMode = val);
              },
            ),
          ),
        ),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment<bool>(
              value: false,
              icon: Icon(Icons.list_alt, size: 17),
              label: Text('E-MR তালিকা', style: TextStyle(fontSize: 12.5)),
            ),
            ButtonSegment<bool>(
              value: true,
              icon: Icon(Icons.folder_copy_outlined, size: 17),
              label: Text('Work অনুযায়ী', style: TextStyle(fontSize: 12.5)),
            ),
          ],
          selected: {_showWorkSummary},
          onSelectionChanged: (s) =>
              setState(() => _showWorkSummary = s.first),
        ),
        Text(
          'মোট: $shownCount টি',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: Colors.grey.shade800,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.pending_actions,
                size: 48, color: Colors.orange.shade700),
            const SizedBox(height: 10),
            const Text(
              'এখনো কোনো Muster Roll Pending রিপোর্ট আপলোড করা হয়নি।',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              _canUpload
                  ? 'উপরের বক্সে সরকারি রিপোর্টের Issued ও Filled (Excel View) ফাইল আপলোড করে Match করুন।'
                  : 'GP Admin অথবা Office Staff রিপোর্ট আপলোড করলে এখানে T+8 পেন্ডিং তালিকা দেখতে পাবেন।',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingMusterList(List<MusterRollRow> rows, DateTime now) {
    if (rows.isEmpty) {
      return Center(
        child: Text(
          'এই ফিল্টারে কোনো Pending Muster Roll পাওয়া যায়নি।',
          style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 780;
        if (isWide) {
          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(12),
                    ),
                    border: Border(
                      bottom: BorderSide(color: Colors.grey.shade300),
                    ),
                  ),
                  child: const Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text('SL',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ),
                      SizedBox(
                        width: 90,
                        child: Text('E-MR No.',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text('Project / Work Name & Code',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ),
                      SizedBox(width: 10),
                      SizedBox(
                        width: 175,
                        child: Text('Period (Start → End T)',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ),
                      SizedBox(
                        width: 105,
                        child: Text('T+8 Due Date',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ),
                      SizedBox(
                        width: 190,
                        child: Text('Pending / Overdue (T+8)',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12.5)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final r = rows[idx];
                      return _DesktopMusterRow(index: idx + 1, row: r, now: now);
                    },
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, idx) {
            final r = rows[idx];
            return _MobileMusterCard(index: idx + 1, row: r, now: now);
          },
        );
      },
    );
  }

  Widget _buildWorkSummaryList(List<MusterWorkSummary> summaries) {
    if (summaries.isEmpty) {
      return Center(
        child: Text(
          'কোনো Work Summary পাওয়া যায়নি।',
          style: TextStyle(color: Colors.grey.shade700),
        ),
      );
    }

    return ListView.separated(
      itemCount: summaries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final s = summaries[idx];
        final isOverdue = s.maxOverdueDays > 0;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isOverdue ? Colors.red.shade200 : Colors.grey.shade300,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor:
                    isOverdue ? Colors.red.shade50 : Colors.orange.shade50,
                child: Text(
                  '${idx + 1}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isOverdue
                        ? Colors.red.shade800
                        : Colors.orange.shade900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (s.projectCode.isNotEmpty)
                      Text(
                        s.projectCode,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                    Text(
                      s.projectName,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.grey.shade800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _MiniTag(
                          text: 'Pending: ${s.pendingCount} টি MR',
                          bg: Colors.orange.shade50,
                          fg: Colors.deepOrange.shade900,
                        ),
                        _MiniTag(
                          text: 'T+8 Overdue: ${s.overdueCount} টি',
                          bg: s.overdueCount > 0
                              ? Colors.red.shade50
                              : Colors.green.shade50,
                          fg: s.overdueCount > 0
                              ? Colors.red.shade800
                              : Colors.green.shade800,
                        ),
                        _MiniTag(
                          text: 'সর্বপ্রথম শেষ: ${s.earliestEndDate}',
                          bg: Colors.grey.shade100,
                          fg: Colors.grey.shade800,
                        ),
                        if (s.maxOverdueDays > 0)
                          _MiniTag(
                            text:
                                'সর্বোচ্চ T+${s.maxDaysSinceClose} (${s.maxOverdueDays} দিন Overdue)',
                            bg: Colors.red.shade700,
                            fg: Colors.white,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FileSlotTile extends StatelessWidget {
  final String stepLabel;
  final String hintText;
  final MusterReportParseResult? picked;
  final Color accentColor;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  const _FileSlotTile({
    required this.stepLabel,
    required this.hintText,
    required this.picked,
    required this.accentColor,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasFile = picked != null;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: hasFile ? accentColor.withValues(alpha: 0.06) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hasFile ? accentColor : Colors.grey.shade300,
            width: hasFile ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              hasFile ? Icons.check_circle : Icons.upload_file,
              color: hasFile ? accentColor : Colors.grey.shade600,
              size: 24,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stepLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                      color: hasFile ? accentColor : Colors.grey.shade900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hasFile
                        ? '${picked!.fileName} (${picked!.rows.length} টি রো)'
                        : hintText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: hasFile ? Colors.black87 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              IconButton(
                icon: const Icon(Icons.close, size: 17),
                onPressed: onClear,
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterKpiPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _FilterKpiPill({
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : Colors.grey.shade800,
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: 0.22)
                    : color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: selected ? Colors.white : color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopMusterRow extends StatelessWidget {
  final int index;
  final MusterRollRow row;
  final DateTime now;

  const _DesktopMusterRow({
    required this.index,
    required this.row,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final badge = _T8StatusBadge(row: row, now: now);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 44,
            child: Text('$index', style: const TextStyle(fontSize: 12.5)),
          ),
          SizedBox(
            width: 90,
            child: Text(
              row.emrNo,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
                color: Color(0xFF8D2300),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (row.projectCode.isNotEmpty)
                  Text(
                    row.projectCode,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                Text(
                  row.projectName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 175,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${row.dateFrom} → ${row.dateTo}',
                  style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w600),
                ),
                Text(
                  'শেষ: ${row.dateTo}',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 105,
            child: Text(
              row.t8DueDateFormatted,
              style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w600),
            ),
          ),
          SizedBox(width: 190, child: badge),
        ],
      ),
    );
  }
}

class _MobileMusterCard extends StatelessWidget {
  final int index;
  final MusterRollRow row;
  final DateTime now;

  const _MobileMusterCard({
    required this.index,
    required this.row,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final bucket = row.bucketAt(now);
    final borderColor = bucket == MusterT8Bucket.overdue
        ? Colors.red.shade200
        : (bucket == MusterT8Bucket.withinT8
            ? Colors.green.shade200
            : Colors.blue.shade200);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '#$index  •  E-MR: ${row.emrNo}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Color(0xFF8D2300),
                ),
              ),
              const Spacer(),
              _T8StatusBadge(row: row, now: now),
            ],
          ),
          const SizedBox(height: 6),
          if (row.projectCode.isNotEmpty)
            Text(
              row.projectCode,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
            ),
          Text(
            row.projectName,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade800),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                'সময়কাল: ${row.dateFrom} – ${row.dateTo}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              Text(
                'T+8 তারিখ: ${row.t8DueDateFormatted}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _T8StatusBadge extends StatelessWidget {
  final MusterRollRow row;
  final DateTime now;

  const _T8StatusBadge({required this.row, required this.now});

  @override
  Widget build(BuildContext context) {
    final since = row.daysSinceCloseAt(now);
    if (since == null) {
      return const _MiniTag(
        text: 'তারিখ অজানা',
        bg: Color(0xFFF3F4F6),
        fg: Color(0xFF374151),
      );
    }
    if (since < 0) {
      return _MiniTag(
        text: 'চলমান (আরও ${-since} দিন)',
        bg: Colors.blue.shade50,
        fg: Colors.blue.shade800,
      );
    }
    if (since <= 8) {
      final rem = 8 - since;
      return _MiniTag(
        text: 'T+$since দিন ($rem দিন বাকি)',
        bg: since >= 6 ? Colors.amber.shade100 : Colors.green.shade50,
        fg: since >= 6 ? Colors.orange.shade900 : Colors.green.shade800,
      );
    }
    final overdue = since - 8;
    return _MiniTag(
      text: 'T+$since ($overdue দিন Overdue)',
      bg: Colors.red.shade600,
      fg: Colors.white,
    );
  }
}

class _MiniTag extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;

  const _MiniTag({
    required this.text,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }
}
