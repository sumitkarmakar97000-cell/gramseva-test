import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/demand_batch_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/services/pdf_service.dart';

class DemandBatchesScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel adminUser;

  const DemandBatchesScreen({
    super.key,
    required this.panchayat,
    required this.adminUser,
  });

  @override
  State<DemandBatchesScreen> createState() => _DemandBatchesScreenState();
}

class _DemandBatchesScreenState extends State<DemandBatchesScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();
  final PdfService _pdfService = PdfService();
  bool _exporting = false;

  void _showCreateBatchDialog() {
    final nameCtrl = TextEditingController();
    final fyCtrl = TextEditingController(text: '2026-27');
    bool setActive = true;
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('নতুন Work Demand Batch তৈরি করুন'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Batch Name (যেমন: May Road Work / Batch-1)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: fyCtrl,
                decoration: const InputDecoration(
                  labelText: 'Financial Year (যেমন: 2026-27)',
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: setActive,
                title: const Text('এখনই Active Batch হিসেবে সেট করুন'),
                onChanged: (v) => setDialogState(() => setActive = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('বাতিল'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      setDialogState(() => saving = true);
                      try {
                        await _firestoreService.createDemandBatch(
                          gpId: widget.panchayat.id,
                          name: nameCtrl.text,
                          financialYear: fyCtrl.text.trim().isEmpty
                              ? '2026-27'
                              : fyCtrl.text,
                          actor: widget.adminUser,
                          setActive: setActive,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('তৈরি করুন'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportBatch({
    required String batchId,
    required String batchName,
    required bool asPdf,
  }) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final list = await _firestoreService.fetchBatchSelections(
        widget.panchayat.id,
        batchId,
      );
      if (list.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"$batchName"-এ কোনো Selection পাওয়া যায়নি।')),
        );
        return;
      }

      final res = asPdf
          ? await _pdfService.generateWorkDemandPdf(
              panchayat: widget.panchayat,
              batchName: batchName,
              generatedBy:
                  '${widget.adminUser.userName} (${widget.adminUser.userId})',
              selections: list,
              filePrefix: '${widget.panchayat.code}_$batchName',
            )
          : await _excelService.generateSelectedExcel(
              filePrefix: '${widget.panchayat.code}_$batchName',
              selections: list,
              panchayatName: widget.panchayat.name,
              batchName: batchName,
            );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? '${list.length} টি কার্ডের ${asPdf ? "PDF" : "Excel"} ডাউনলোড হয়েছে!'
              : '${list.length} টি কার্ড সেভ হয়েছে:\n${res.path}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _clearActiveBatch(PanchayatModel liveGp) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('"${liveGp.effectiveBatchName}"-এর ডাটা মুছবেন?'),
        content: const Text(
          'এই Batch-এ Supervisor/Member-দের জমা দেওয়া সব Work Demand ডাটা ডিলিট হয়ে যাবে।',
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

    setState(() => _exporting = true);
    try {
      final count = await _firestoreService.clearBatchSelections(
        gpId: liveGp.id,
        batchId: liveGp.effectiveBatchId,
        batchName: liveGp.effectiveBatchName,
        resetTeamCounts: true,
        actor: widget.adminUser,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(
              '"${liveGp.effectiveBatchName}" থেকে $count টি Demand ডাটা মুছে ফেলা হয়েছে!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _clearAllOldAndCurrentDemandData(PanchayatModel liveGp) async {
    bool deleteBatchesToo = true;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('সব পুরনো ও বর্তমান Demand ডাটা ডিলিট করবেন?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'এতে Supervisor ও Member-দের জমা দেওয়া বর্তমান ও পুরনো সব Work Demand ডাটা পুরোপুরি মুছে যাবে (Master Job Card ঠিক থাকবে)।',
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteBatchesToo,
                title: const Text(
                  'তৈরি করা সব Demand Batch-ও ডিলিট করুন',
                  style: TextStyle(fontSize: 13),
                ),
                onChanged: (v) =>
                    setDialogState(() => deleteBatchesToo = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('বাতিল'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('সব ডিলিট করুন'),
            ),
          ],
        ),
      ),
    );
    if (confirm != true) return;

    setState(() => _exporting = true);
    try {
      final res = await _firestoreService.clearAllDemandData(
        gpId: liveGp.id,
        alsoDeleteCustomBatches: deleteBatchesToo,
        actor: widget.adminUser,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(
            '${res.deletedSelections} টি Demand ডাটা ও ${res.deletedBatches} টি Batch ডিলিট হয়েছে!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _confirmDeleteBatch(
    PanchayatModel liveGp,
    DemandBatchModel batch,
    bool isActive,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Batch "${batch.name}" ডিলিট করবেন?'),
        content: Text(
          isActive
              ? 'এটি বর্তমান Active Batch। ডিলিট করলে এই Batch এবং এর ভেতরের সব Work Demand ডাটা মুছে যাবে এবং পোর্টাল "General Demand Batch"-এ ফিরে যাবে।'
              : 'এই Batch এবং এর ভেতরের সব Work Demand ডাটা স্থায়ীভাবে মুছে যাবে।',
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
            child: const Text('হ্যাঁ, Batch ডিলিট করুন'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _exporting = true);
    try {
      final deletedSel = await _firestoreService.deleteDemandBatch(
        gpId: liveGp.id,
        batchModel: batch,
        isActiveBatch: isActive,
        actor: widget.adminUser,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(
            'Batch "${batch.name}" ও $deletedSel টি Demand ডাটা ডিলিট হয়েছে!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return StreamBuilder<PanchayatModel?>(
      stream: _firestoreService.watchPanchayat(widget.panchayat.id),
      builder: (context, gpSnap) {
        final liveGp = gpSnap.data ?? widget.panchayat;

        return Scaffold(
          appBar: AppBar(
            title: Text('Work Demand Batches (${liveGp.code})'),
            backgroundColor: saffronPrimary,
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'সব পুরনো ও বর্তমান Demand ডাটা ডিলিট করুন',
                icon: const Icon(Icons.delete_sweep),
                onPressed: _exporting
                    ? null
                    : () => _clearAllOldAndCurrentDemandData(liveGp),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: saffronPrimary,
            foregroundColor: Colors.white,
            onPressed: _showCreateBatchDialog,
            icon: const Icon(Icons.add),
            label: const Text('New Batch'),
          ),
          body: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                color: Colors.orange.shade50,
                child: Row(
                  children: [
                    const Icon(Icons.layers, color: saffronPrimary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Active Batch: ${liveGp.effectiveBatchName}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const Text(
                            'Staff-রা এখন এই Batch-এ Job Card submit করবে।',
                            style: TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _exporting
                          ? null
                          : () => _exportBatch(
                                batchId: liveGp.effectiveBatchId,
                                batchName: liveGp.effectiveBatchName,
                                asPdf: true,
                              ),
                      child: const Text('4A PDF'),
                    ),
                    TextButton(
                      onPressed: _exporting
                          ? null
                          : () => _exportBatch(
                                batchId: liveGp.effectiveBatchId,
                                batchName: liveGp.effectiveBatchName,
                                asPdf: false,
                              ),
                      child: const Text('EXCEL'),
                    ),
                    IconButton(
                      tooltip: 'এই Batch-এর জমা দেওয়া ডাটা ডিলিট করুন',
                      icon: Icon(Icons.delete_outline,
                          color: Colors.red.shade700),
                      onPressed:
                          _exporting ? null : () => _clearActiveBatch(liveGp),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<List<DemandBatchModel>>(
                  stream: _firestoreService.watchDemandBatches(liveGp.id),
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Center(child: Text('Error: ${snap.error}'));
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final batches = snap.data!;
                    if (batches.isEmpty) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'এখনো কোনো আলাদা Batch তৈরি করা হয়নি।\nবর্তমানে "General Demand Batch" চলছে — চাইলে "+ New Batch" ক্লিক করে নতুন Batch শুরু করুন।',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
                      itemCount: batches.length,
                      itemBuilder: (context, index) {
                        final batch = batches[index];
                        final isActive = liveGp.activeBatchId == batch.id;
                        final dateStr = batch.createdAt != null
                            ? DateFormat('dd MMM yyyy').format(batch.createdAt!)
                            : '-';

                        return Card(
                          color: isActive ? Colors.green.shade50 : null,
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            batch.name,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            'FY: ${batch.financialYear} • Created: $dateStr',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isActive)
                                      Chip(
                                        backgroundColor: Colors.green.shade700,
                                        label: const Text(
                                          'ACTIVE',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      )
                                    else
                                      Chip(
                                        label: Text(
                                          batch.status.toUpperCase(),
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if (!isActive && batch.isOpen)
                                      ElevatedButton.icon(
                                        icon: const Icon(Icons.check, size: 16),
                                        label: const Text('Set Active'),
                                        onPressed: () =>
                                            _firestoreService.setActiveBatch(
                                          gpId: liveGp.id,
                                          batchId: batch.id,
                                          batchName: batch.name,
                                          actor: widget.adminUser,
                                        ),
                                      ),
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.picture_as_pdf,
                                          size: 16),
                                      label: const Text('Form 4A PDF'),
                                      onPressed: _exporting
                                          ? null
                                          : () => _exportBatch(
                                                batchId: batch.id,
                                                batchName: batch.name,
                                                asPdf: true,
                                              ),
                                    ),
                                    OutlinedButton.icon(
                                      icon:
                                          const Icon(Icons.table_view, size: 16),
                                      label: const Text('Excel'),
                                      onPressed: _exporting
                                          ? null
                                          : () => _exportBatch(
                                                batchId: batch.id,
                                                batchName: batch.name,
                                                asPdf: false,
                                              ),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          _firestoreService.toggleBatchStatus(
                                        gpId: liveGp.id,
                                        batchId: batch.id,
                                        newStatus:
                                            batch.isOpen ? 'closed' : 'open',
                                        actor: widget.adminUser,
                                      ),
                                      child: Text(batch.isOpen
                                          ? 'Close Batch'
                                          : 'Re-open'),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.red.shade700,
                                        side: BorderSide(
                                            color: Colors.red.shade300),
                                      ),
                                      icon: const Icon(Icons.delete_outline,
                                          size: 16),
                                      label: const Text('Delete Batch'),
                                      onPressed: _exporting
                                          ? null
                                          : () => _confirmDeleteBatch(
                                                liveGp,
                                                batch,
                                                isActive,
                                              ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
