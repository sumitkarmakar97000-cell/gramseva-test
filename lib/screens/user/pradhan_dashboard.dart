import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/job_card_status_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/scheme_entry_model.dart';
import '../../core/models/selection_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/services/pdf_service.dart';
import '../admin/activity_log_screen.dart';
import '../admin/admin_schemes_screen.dart';
import '../auth/subscription_blocked_screen.dart';
import '../home/home_screen.dart';
import 'job_card_status_view.dart';
import 'payment_monitoring_screen.dart';

class PradhanDashboard extends StatefulWidget {
  final UserModel pradhanUser;
  final PanchayatModel panchayat;

  const PradhanDashboard({
    super.key,
    required this.pradhanUser,
    required this.panchayat,
  });

  @override
  State<PradhanDashboard> createState() => _PradhanDashboardState();
}

class _PradhanDashboardState extends State<PradhanDashboard> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();
  final PdfService _pdfService = PdfService();

  bool _loading = true;
  bool _exporting = false;
  String? _loadedBatchId;
  AdminSummaryCounts? _counts;
  JobCardStatusMeta? _statusMeta;
  List<SelectionModel> _batchSelections = [];

  @override
  void initState() {
    super.initState();
    _loadOverview(widget.panchayat.effectiveBatchId);
  }

  Future<void> _loadOverview(String batchId) async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _firestoreService.fetchAdminSummaryCounts(
          gpId: widget.panchayat.id,
          activeBatchId: batchId,
        ),
        _firestoreService
            .fetchJobCardStatusMeta(widget.panchayat.id)
            .catchError((_) => null),
        _firestoreService.fetchBatchSelections(widget.panchayat.id, batchId),
      ]);

      if (!mounted) return;
      setState(() {
        _counts = results[0] as AdminSummaryCounts;
        _statusMeta = results[1] as JobCardStatusMeta?;
        _batchSelections = results[2] as List<SelectionModel>;
        _loadedBatchId = batchId;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _exportBatch(PanchayatModel liveGp,
      {required bool asPdf}) async {
    if (_exporting) return;
    if (_batchSelections.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '"${liveGp.effectiveBatchName}"-এ এখনো কোনো Work Demand নেই।'),
        ),
      );
      return;
    }

    setState(() => _exporting = true);
    try {
      final res = asPdf
          ? await _pdfService.generateWorkDemandPdf(
              panchayat: liveGp,
              batchName: liveGp.effectiveBatchName,
              generatedBy:
                  '${widget.pradhanUser.userName} (${widget.pradhanUser.roleDisplayLabel})',
              selections: _batchSelections,
              filePrefix: '${liveGp.code}_${liveGp.effectiveBatchName}',
            )
          : await _excelService.generateSelectedExcel(
              filePrefix: '${liveGp.code}_${liveGp.effectiveBatchName}',
              selections: _batchSelections,
              panchayatName: liveGp.name,
              batchName: liveGp.effectiveBatchName,
            );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? '${_batchSelections.length} টি কার্ডের ${asPdf ? "PDF" : "Excel"} ডাউনলোড হয়েছে!'
              : '${_batchSelections.length} টি কার্ড সেভ হয়েছে:\n${res.path}'),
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
    const pradhanAccent = Color(0xFF7C2D12);

    return StreamBuilder<PanchayatModel?>(
      stream: _firestoreService.watchPanchayat(widget.panchayat.id),
      builder: (context, gpSnap) {
        final liveGp = gpSnap.data ?? widget.panchayat;
        if (gpSnap.hasData &&
            (gpSnap.data == null || !gpSnap.data!.isSubscriptionValid)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => SubscriptionBlockedScreen(
                  user: widget.pradhanUser,
                  panchayat: gpSnap.data,
                ),
              ),
            );
          });
        }

        if (_loadedBatchId != null &&
            _loadedBatchId != liveGp.effectiveBatchId &&
            !_loading) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _loadOverview(liveGp.effectiveBatchId);
          });
        }

        // Group batch selections by submitting Member / Supervisor
        final Map<String, int> bySubmitter = {};
        for (final sel in _batchSelections) {
          final label = sel.userName.isEmpty
              ? sel.userId
              : '${sel.userName} (${sel.userId})';
          bySubmitter[label] = (bySubmitter[label] ?? 0) + 1;
        }
        final submitters = bySubmitter.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        final expiryText = liveGp.expiryDate != null
            ? DateFormat('dd MMM yyyy').format(liveGp.expiryDate!)
            : 'N/A';

        return Scaffold(
          backgroundColor: const Color(0xFFFDF6F0),
          appBar: AppBar(
            backgroundColor: pradhanAccent,
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(liveGp.name, style: const TextStyle(fontSize: 16)),
                Text(
                  'Panchayat Pradhan • ${widget.pradhanUser.userName}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh Overview',
                onPressed: () => _loadOverview(liveGp.effectiveBatchId),
              ),
              IconButton(
                icon: const Icon(Icons.logout),
                tooltip: 'Logout',
                onPressed: () async {
                  await AuthService().logout();
                  if (!context.mounted) return;
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (_) => const HomeScreen()),
                    (_) => false,
                  );
                },
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Executive Welcome Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [pradhanAccent, saffronPrimary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'স্বাগতম, ${widget.pradhanUser.userName} (প্রধান)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${liveGp.name} (${liveGp.code}) • Active Batch: ${liveGp.effectiveBatchName}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Plan: ${liveGp.planType.toUpperCase()} • Valid till $expiryText (${liveGp.daysRemaining} days left)',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // KPI Grid
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 680;
                        final cards = [
                          _KpiTile(
                            title: 'Active Batch Demands',
                            value: _loading
                                ? '...'
                                : '${_counts?.batchSelectionsCount ?? 0}',
                            subtitle: liveGp.effectiveBatchName,
                            icon: Icons.work_history,
                            color: Colors.green.shade700,
                          ),
                          _KpiTile(
                            title: 'Pending Schemes (Q–AN)',
                            value: _loading
                                ? '...'
                                : '${_counts?.pendingSchemesCount ?? 0}',
                            subtitle: 'Office verification বাকি',
                            icon: Icons.pending_actions,
                            color: Colors.purple.shade700,
                          ),
                          _KpiTile(
                            title: 'Status Register Cards',
                            value: _loading
                                ? '...'
                                : '${_statusMeta?.totalRecords ?? _counts?.jobCardsCount ?? 0}',
                            subtitle: _statusMeta != null
                                ? '${_statusMeta!.totalHouseholds} টি পরিবার (${_statusMeta!.villages.length} গ্রাম)'
                                : 'Master Job Cards',
                            icon: Icons.badge,
                            color: const Color(0xFF0284C7),
                          ),
                          _KpiTile(
                            title: 'GP Team Members',
                            value: _loading
                                ? '...'
                                : '${_counts?.usersCount ?? 0}',
                            subtitle: 'Supervisor / Member / Staff',
                            icon: Icons.groups,
                            color: saffronPrimary,
                          ),
                        ];

                        if (isWide) {
                          return Row(
                            children: [
                              for (int i = 0; i < cards.length; i++) ...[
                                Expanded(child: cards[i]),
                                if (i < cards.length - 1)
                                  const SizedBox(width: 10),
                              ],
                            ],
                          );
                        }
                        return Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: cards[0]),
                                const SizedBox(width: 10),
                                Expanded(child: cards[1]),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: cards[2]),
                                const SizedBox(width: 10),
                                Expanded(child: cards[3]),
                              ],
                            ),
                          ],
                        );
                      },
                    ),

                    if (_statusMeta != null &&
                        _statusMeta!.statusCounts.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'e-KYC ও Job Card স্ট্যাটাস সামারি',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: _statusMeta!.statusCounts.entries
                                    .map((e) => Chip(
                                          visualDensity: VisualDensity.compact,
                                          label: Text('${e.key}: ${e.value}'),
                                        ))
                                    .toList(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Live Schemes Summary Stream
                    StreamBuilder<List<SchemeEntryModel>>(
                      stream: _firestoreService.watchSchemeEntries(liveGp.id),
                      builder: (context, schemeSnap) {
                        final entries = schemeSnap.data ?? const [];
                        final pendingCount = entries
                            .where((e) => e.status == 'submitted_by_user')
                            .length;
                        final doneCount = entries
                            .where((e) => e.status == 'office_completed')
                            .length;

                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Colors.green.shade700,
                              child: const Icon(Icons.assignment_turned_in,
                                  color: Colors.white),
                            ),
                            title: const Text(
                              'VB-G RAM-G Schemes Overview',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              'মোট Scheme: ${entries.length} টি • Office Completed: $doneCount • Pending Q–AN: $pendingCount',
                            ),
                            trailing:
                                const Icon(Icons.arrow_forward_ios, size: 16),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AdminSchemesScreen(
                                  panchayat: liveGp,
                                  adminUser: widget.pradhanUser,
                                  readOnly: true,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 8),

                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFF0284C7),
                          child: Icon(Icons.fact_check_outlined,
                              color: Colors.white),
                        ),
                        title: const Text(
                          'Job Card & e-KYC Status Check',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text(
                          'গ্রাম/সংসদ, নাম বা Job Card নম্বর দিয়ে e-KYC, Deleted ও Work Demand ইতিহাস দেখুন',
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                JobCardStatusScreen(panchayat: liveGp),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFF0F766E),
                          child: Icon(Icons.payments_outlined,
                              color: Colors.white),
                        ),
                        title: const Text(
                          'VB-G RAM-G Payment Monitoring System',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text(
                          'Wagelist, FTO ও Sanction তালিকা দেখুন এবং FTO Copy / Excel ডাউনলোড করুন',
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PaymentMonitoringScreen(
                              panchayat: liveGp,
                              currentUser: widget.pradhanUser,
                              readOnly: true,
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Colors.brown,
                          child: Icon(Icons.history, color: Colors.white),
                        ),
                        title: const Text(
                          'GP Activity Audit Log',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text(
                          'কোন Member, Supervisor বা Staff কখন কী কাজ করলো দেখুন',
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ActivityLogScreen(panchayat: liveGp),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Active Batch Breakdown + Quick Exports
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Active Batch Work Demand (${_batchSelections.length})',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.table_view, size: 18),
                              label: const Text('Excel'),
                              onPressed: _exporting
                                  ? null
                                  : () => _exportBatch(liveGp, asPdf: false),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.teal.shade700,
                                foregroundColor: Colors.white,
                              ),
                              icon:
                                  const Icon(Icons.picture_as_pdf, size: 18),
                              label: const Text('Form 4A PDF'),
                              onPressed: _exporting
                                  ? null
                                  : () => _exportBatch(liveGp, asPdf: true),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (submitters.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            '"${liveGp.effectiveBatchName}" ব্যাচে এখনো কোনো Member বা Supervisor Work Demand জমা দেননি।',
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        ),
                      )
                    else
                      Card(
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: submitters.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final entry = submitters[index];
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor: Colors.orange.shade100,
                                child: Text(
                                  '${index + 1}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: saffronPrimary,
                                  ),
                                ),
                              ),
                              title: Text(
                                entry.key,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              trailing: Chip(
                                label: Text(
                                  '${entry.value} টি কার্ড',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            );
                          },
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

class _KpiTile extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _KpiTile({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1.5,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
