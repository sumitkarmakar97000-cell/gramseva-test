import 'package:flutter/material.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/services/pdf_service.dart';
import '../../core/widgets/portal_shell.dart';
import 'demand_batches_screen.dart';
import 'excel_upload_screen.dart';
import 'job_card_manage.dart';

class AdminDemandScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel adminUser;

  const AdminDemandScreen({
    super.key,
    required this.panchayat,
    required this.adminUser,
  });

  @override
  State<AdminDemandScreen> createState() => _AdminDemandScreenState();
}

class _AdminDemandScreenState extends State<AdminDemandScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();
  final PdfService _pdfService = PdfService();

  AdminSummaryCounts? _counts;
  bool _loading = true;
  bool _exporting = false;
  bool _isChunked = true;
  bool _optimizing = false;
  double _optimizeProgress = 0.0;
  String? _lastBatchId;

  @override
  void initState() {
    super.initState();
    _refreshCounts(widget.panchayat.effectiveBatchId);
  }

  Future<void> _refreshCounts(String batchId) async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _firestoreService.fetchAdminSummaryCounts(
          gpId: widget.panchayat.id,
          activeBatchId: batchId,
        ),
        _firestoreService.isMasterCardsChunked(widget.panchayat.id),
      ]);
      if (mounted) {
        setState(() {
          _counts = results[0] as AdminSummaryCounts;
          _isChunked = results[1] as bool;
          _lastBatchId = batchId;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _optimizeToChunks(PanchayatModel liveGp) async {
    if (_optimizing) return;
    setState(() {
      _optimizing = true;
      _optimizeProgress = 0.0;
    });
    try {
      final migrated =
          await _firestoreService.migrateLegacyMasterCardsToChunks(
        liveGp.id,
        actor: widget.adminUser,
        onProgress: (p) {
          if (mounted) setState(() => _optimizeProgress = p);
        },
      );
      await _refreshCounts(liveGp.effectiveBatchId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(
            migrated == 0
                ? 'কোনো Legacy কার্ড পাওয়া যায়নি।'
                : 'সফল! $migrated টি Job Card এখন Fast Chunk মোডে কনভার্ট হয়েছে (৭০০ গুণ কম Read খরচ)।',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red,
          content: Text('Optimize Error: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _optimizing = false);
    }
  }

  Future<void> _exportActiveBatch(PanchayatModel liveGp,
      {required bool asPdf}) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final selections = await _firestoreService.fetchBatchSelections(
        liveGp.id,
        liveGp.effectiveBatchId,
      );
      if (selections.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '"${liveGp.effectiveBatchName}"-এ এখনো কোনো Selection নেই।'),
          ),
        );
        return;
      }

      final res = asPdf
          ? await _pdfService.generateWorkDemandPdf(
              panchayat: liveGp,
              batchName: liveGp.effectiveBatchName,
              generatedBy:
                  '${widget.adminUser.userName} (${widget.adminUser.userId})',
              selections: selections,
              filePrefix: '${liveGp.code}_${liveGp.effectiveBatchName}',
            )
          : await _excelService.generateSelectedExcel(
              filePrefix: '${liveGp.code}_${liveGp.effectiveBatchName}',
              selections: selections,
              panchayatName: liveGp.name,
              batchName: liveGp.effectiveBatchName,
            );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? '${selections.length} টি কার্ডের ${asPdf ? "PDF" : "Excel"} ডাউনলোড হয়েছে!'
              : '${selections.length} টি কার্ড সেভ হয়েছে:\n${res.path}'),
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

  Future<void> _clearActiveBatchDemand(PanchayatModel liveGp) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('"${liveGp.effectiveBatchName}" Demand মুছবেন?'),
        content: const Text(
          'শুধুমাত্র এই Batch-এ Supervisor/Member-দের জমা দেওয়া Work Demand ডাটা ডিলিট হবে।\n\nআপনার Master Job Card লিস্ট সম্পূর্ণ নিরাপদ ও অক্ষত থাকবে।',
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
            child: const Text('Demand ডিলিট করুন'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _exporting = true);
    try {
      final count = await _firestoreService.clearBatchSelections(
        gpId: liveGp.id,
        batchId: liveGp.effectiveBatchId,
        batchName: liveGp.effectiveBatchName,
        resetTeamCounts: true,
        actor: widget.adminUser,
      );
      await _refreshCounts(liveGp.effectiveBatchId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(
            '"${liveGp.effectiveBatchName}" থেকে $count টি Work Demand ডিলিট হয়েছে! Master Job Card অক্ষত আছে।',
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

  Future<void> _deleteOldMasterData(PanchayatModel liveGp) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('সতর্কতা: সব Master Job Card মুছবেন?'),
        content: Text(
          'এতে ${liveGp.name}-এর আপলোড করা সব Master Job Card (৭,০০০+ মূল লিস্ট) মুছে যাবে!\n\n'
          '• শুধু Supervisor/Member-দের জমা দেওয়া Demand মুছতে চাইলে "বাতিল" করে "CLEAR BATCH DEMAND" চাপুন।\n'
          '• কেবল পুরো নতুন Master Excel আপলোড করতে চাইলেই এটি ডিলিট করুন।',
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
            child: const Text('হ্যাঁ, Master Cards মুছুন'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    await _firestoreService.clearAllJobCards(
      liveGp.id,
      actor: widget.adminUser,
    );
    await _refreshCounts(liveGp.effectiveBatchId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'সব Master Job Card ডিলিট হয়েছে! এখন নতুন Master Excel আপলোড করুন।'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return StreamBuilder<PanchayatModel?>(
      stream: _firestoreService.watchPanchayat(widget.panchayat.id),
      builder: (context, gpSnap) {
        final liveGp = gpSnap.data ?? widget.panchayat;
        if (_lastBatchId != null &&
            _lastBatchId != liveGp.effectiveBatchId &&
            !_loading) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _refreshCounts(liveGp.effectiveBatchId);
          });
        }

        return Scaffold(
          backgroundColor: const Color(0xFFFDF6F0),
          appBar: AppBar(
            backgroundColor: saffronPrimary,
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'VB-G RAM-G Demand Management',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${liveGp.name} • Active Batch: ${liveGp.effectiveBatchName}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => _refreshCounts(liveGp.effectiveBatchId),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Active Batch Selector Card
                    Card(
                      elevation: 0,
                      color: Colors.orange.shade50,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: Colors.orange.shade200),
                      ),
                      child: ListTile(
                        leading:
                            const Icon(Icons.layers, color: saffronPrimary),
                        title: Text(
                          'Active Batch: ${liveGp.effectiveBatchName}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'Master Cache Version: v${liveGp.masterVersion} • ট্যাপ করে Batch পরিবর্তন করুন',
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DemandBatchesScreen(
                              panchayat: liveGp,
                              adminUser: widget.adminUser,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    if (_counts?.errorNote != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.amber.shade400),
                        ),
                        child: Text(
                          'Count Sync Info: ${_counts!.errorNote}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange.shade900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!_loading && !_isChunked) ...[
                      Card(
                        color: Colors.blue.shade50,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: Colors.blue.shade200),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.bolt, color: Colors.blue.shade800),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Firebase Quota বাঁচাতে Master Data Optimize করুন',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'বর্তমানে প্রতিটি কার্ড আলাদা ডকুমেন্টে আছে। ১-ক্লিকে Chunk মোডে নিলে প্রতি লগইনে ৭,০০০+ Read-এর বদলে মাত্র ~১০টি Read খরচ হবে।',
                                style: TextStyle(fontSize: 12.5),
                              ),
                              if (_optimizing) ...[
                                const SizedBox(height: 10),
                                LinearProgressIndicator(
                                    value: _optimizeProgress),
                              ] else ...[
                                const SizedBox(height: 10),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blue.shade700,
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.auto_fix_high,
                                      size: 18),
                                  label: const Text(
                                      'OPTIMIZE TO FAST CHUNKS (1-CLICK)'),
                                  onPressed: () => _optimizeToChunks(liveGp),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // KPI Cards
                    Row(
                      children: [
                        Expanded(
                          child: PortalKpiCard(
                            title: 'Master Job Cards',
                            value: _loading
                                ? '...'
                                : '${_counts?.jobCardsCount ?? 0}',
                            subtitle: 'Apply for Work List',
                            icon: Icons.credit_card,
                            color: Colors.blue.shade700,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PortalKpiCard(
                            title: 'Batch Selections',
                            value: _loading
                                ? '...'
                                : '${_counts?.batchSelectionsCount ?? 0}',
                            subtitle: liveGp.effectiveBatchName,
                            icon: Icons.check_circle,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Export & Clear Action Strip
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 620;
                        final exportExcelBtn = ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: saffronPrimary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.table_view),
                          label: const Text('EXPORT EXCEL'),
                          onPressed: _exporting
                              ? null
                              : () => _exportActiveBatch(liveGp, asPdf: false),
                        );

                        final form4aBtn = ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.picture_as_pdf),
                          label: const Text('FORM 4A PDF'),
                          onPressed: _exporting
                              ? null
                              : () => _exportActiveBatch(liveGp, asPdf: true),
                        );

                        final clearDemandBtn = OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red.shade700,
                            side: BorderSide(color: Colors.red.shade300),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.cleaning_services_outlined),
                          label: const Text('CLEAR BATCH DEMAND'),
                          onPressed: _exporting
                              ? null
                              : () => _clearActiveBatchDemand(liveGp),
                        );

                        if (isWide) {
                          return Row(
                            children: [
                              Expanded(child: exportExcelBtn),
                              const SizedBox(width: 10),
                              Expanded(child: form4aBtn),
                              const SizedBox(width: 10),
                              Expanded(child: clearDemandBtn),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: exportExcelBtn),
                                const SizedBox(width: 10),
                                Expanded(child: form4aBtn),
                              ],
                            ),
                            const SizedBox(height: 10),
                            clearDemandBtn,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 22),

                    const Text(
                      'Work Demand Tools',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 12),

                    PortalCardGrid(
                      maxColumns: 3,
                      cards: [
                        PortalServiceCard(
                          icon: Icons.layers,
                          accentColor: saffronPrimary,
                          title: 'Work Demand Batches & History',
                          subtitle:
                              'নতুন Batch তৈরি, Active Batch পরিবর্তন এবং পুরনো Batch-এর Demand ডাটা ডিলিট করুন।',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DemandBatchesScreen(
                                panchayat: liveGp,
                                adminUser: widget.adminUser,
                              ),
                            ),
                          ),
                        ),
                        PortalServiceCard(
                          icon: Icons.upload_file,
                          accentColor: Colors.teal.shade700,
                          title: 'Upload Master Excel (.xlsx)',
                          subtitle:
                              'Col A (Job Card), Col B (Name) ও Col C (Sansad/Booth) আপলোড করুন।',
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ExcelUploadScreen(
                                  panchayat: liveGp,
                                  adminUser: widget.adminUser,
                                ),
                              ),
                            );
                            _refreshCounts(liveGp.effectiveBatchId);
                          },
                        ),
                        PortalServiceCard(
                          icon: Icons.edit_document,
                          accentColor: Colors.deepPurple,
                          title: 'Job Card Management',
                          subtitle:
                              'একক Job Card যোগ, Sansad পরিবর্তন অথবা ডিলিট করুন।',
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => JobCardManageScreen(
                                  panchayat: liveGp,
                                  adminUser: widget.adminUser,
                                ),
                              ),
                            );
                            _refreshCounts(liveGp.effectiveBatchId);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Master Job Card Reset (সতর্কতা)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red.shade900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'শুধুমাত্র পুরো Master Job Card লিস্ট মুছে নতুন Excel দিতে চাইলে এটি ব্যবহার করুন।',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.red.shade800,
                                ),
                              ),
                            ],
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade800,
                              side: BorderSide(color: Colors.red.shade400),
                            ),
                            icon: const Icon(Icons.delete_forever, size: 18),
                            label: const Text('Delete All Master Job Cards'),
                            onPressed: () => _deleteOldMasterData(liveGp),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
