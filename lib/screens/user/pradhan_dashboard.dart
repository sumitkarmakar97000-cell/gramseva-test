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
import '../../core/widgets/portal_shell.dart';
import '../admin/activity_log_screen.dart';
import '../admin/admin_schemes_screen.dart';
import '../auth/subscription_blocked_screen.dart';
import '../home/home_screen.dart';
import 'job_card_status_view.dart';
import 'muster_t8_tracker_screen.dart';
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

  Future<void> _logout() async {
    await AuthService().logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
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

  void _openSchemes(PanchayatModel liveGp) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminSchemesScreen(
          panchayat: liveGp,
          adminUser: widget.pradhanUser,
          readOnly: true,
        ),
      ),
    );
  }

  void _openPayment(PanchayatModel liveGp) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentMonitoringScreen(
          panchayat: liveGp,
          currentUser: widget.pradhanUser,
          readOnly: true,
        ),
      ),
    );
  }

  void _openMusterT8(PanchayatModel liveGp) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MusterT8TrackerScreen(
          panchayat: liveGp,
          currentUser: widget.pradhanUser,
          readOnly: true,
        ),
      ),
    );
  }

  void _openStatus(PanchayatModel liveGp) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobCardStatusScreen(panchayat: liveGp),
      ),
    );
  }

  void _openLogs(PanchayatModel liveGp) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ActivityLogScreen(panchayat: liveGp),
      ),
    );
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

        return PortalSidebarShell(
          title: liveGp.name,
          subtitle: 'Panchayat Pradhan • ${liveGp.code}',
          footerLine: '${widget.pradhanUser.userName} (প্রধান)',
          sidebarColor: pradhanAccent,
          accentColor: pradhanAccent,
          onRefresh: () => _loadOverview(liveGp.effectiveBatchId),
          onLogout: _logout,
          navItems: [
            PortalNavItem(
              icon: Icons.dashboard,
              label: 'Executive Overview',
              active: true,
              onTap: () {},
            ),
            PortalNavItem(
              icon: Icons.assignment_turned_in,
              label: 'GP Schemes Overview',
              onTap: () => _openSchemes(liveGp),
            ),
            PortalNavItem(
              icon: Icons.payments_outlined,
              label: 'Payment Monitoring',
              onTap: () => _openPayment(liveGp),
            ),
            PortalNavItem(
              icon: Icons.pending_actions_outlined,
              label: 'Muster Roll T+8',
              badge: 'New',
              onTap: () => _openMusterT8(liveGp),
            ),
            PortalNavItem(
              icon: Icons.fact_check_outlined,
              label: 'Job Card & e-KYC',
              onTap: () => _openStatus(liveGp),
            ),
            PortalNavItem(
              icon: Icons.history,
              label: 'Activity Audit Log',
              onTap: () => _openLogs(liveGp),
            ),
          ],
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Welcome Header
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      runSpacing: 10,
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'স্বাগতম, ${widget.pradhanUser.userName} (প্রধান)',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: pradhanAccent,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${liveGp.name} (${liveGp.code}) • Plan: ${liveGp.planType.toUpperCase()} • Valid till $expiryText (${liveGp.daysRemaining} days)',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.layers,
                                  size: 16, color: pradhanAccent),
                              const SizedBox(width: 6),
                              Text(
                                'Active Batch: ${liveGp.effectiveBatchName}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: pradhanAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // KPI Strip
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 700;
                        final kpis = [
                          PortalKpiCard(
                            title: 'Active Batch Demands',
                            value: _loading
                                ? '...'
                                : '${_counts?.batchSelectionsCount ?? 0}',
                            subtitle: liveGp.effectiveBatchName,
                            icon: Icons.work_history,
                            color: Colors.green.shade700,
                          ),
                          PortalKpiCard(
                            title: 'Pending Schemes (Q–AN)',
                            value: _loading
                                ? '...'
                                : '${_counts?.pendingSchemesCount ?? 0}',
                            subtitle: 'Office entry বাকি',
                            icon: Icons.pending_actions,
                            color: Colors.purple.shade700,
                          ),
                          PortalKpiCard(
                            title: 'Status Register Cards',
                            value: _loading
                                ? '...'
                                : '${_statusMeta?.totalRecords ?? _counts?.jobCardsCount ?? 0}',
                            subtitle: _statusMeta != null
                                ? '${_statusMeta!.totalHouseholds} টি পরিবার'
                                : 'Master Job Cards',
                            icon: Icons.badge,
                            color: const Color(0xFF0284C7),
                          ),
                          PortalKpiCard(
                            title: 'GP Team Members',
                            value: _loading
                                ? '...'
                                : '${_counts?.usersCount ?? 0}',
                            subtitle: 'Member / Supervisor / Staff',
                            icon: Icons.groups,
                            color: saffronPrimary,
                          ),
                        ];

                        if (isWide) {
                          return Row(
                            children: [
                              for (int i = 0; i < kpis.length; i++) ...[
                                Expanded(child: kpis[i]),
                                if (i < kpis.length - 1)
                                  const SizedBox(width: 12),
                              ],
                            ],
                          );
                        }
                        return Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: kpis[0]),
                                const SizedBox(width: 10),
                                Expanded(child: kpis[1]),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: kpis[2]),
                                const SizedBox(width: 10),
                                Expanded(child: kpis[3]),
                              ],
                            ),
                          ],
                        );
                      },
                    ),

                    if (_statusMeta != null &&
                        _statusMeta!.statusCounts.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'e-KYC ও Job Card স্ট্যাটাস সামারি',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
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
                    ],

                    const SizedBox(height: 20),
                    const Text(
                      'মনিটরিং ও রিপোর্ট (Pradhan Workspace)',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Box-Box Service Grid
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

                        return PortalCardGrid(
                          maxColumns: 2,
                          cards: [
                            PortalServiceCard(
                              icon: Icons.assignment_turned_in,
                              accentColor: Colors.green.shade700,
                              title: 'VB-G RAM-G Schemes Overview',
                              subtitle:
                                  'মোট Scheme: ${entries.length} টি • Completed: $doneCount • Pending Q–AN: $pendingCount (Excel/PDF ডাউনলোড)।',
                              onTap: () => _openSchemes(liveGp),
                            ),
                            PortalServiceCard(
                              icon: Icons.payments_outlined,
                              accentColor: const Color(0xFF0F766E),
                              title: 'VB-G RAM-G Payment Monitoring',
                              subtitle:
                                  'Wagelist, FTO, Sanction নম্বর তালিকা দেখুন এবং FTO Copy ও Excel ডাউনলোড করুন।',
                              onTap: () => _openPayment(liveGp),
                            ),
                            PortalServiceCard(
                              icon: Icons.pending_actions_outlined,
                              accentColor: Colors.red.shade700,
                              badge: 'New',
                              title: 'Muster Roll Pending (T+8)',
                              subtitle:
                                  'কোন কাজের কতটি Unskilled মাস্টার রোল T+8 পেরিয়ে কত দিন ধরে পেন্ডিং দেখুন ও Excel নামান।',
                              onTap: () => _openMusterT8(liveGp),
                            ),
                            PortalServiceCard(
                              icon: Icons.fact_check_outlined,
                              accentColor: const Color(0xFF0284C7),
                              title: 'Job Card & e-KYC Status Check',
                              subtitle:
                                  'গ্রাম/সংসদ, নাম বা Job Card নম্বর দিয়ে e-KYC, Deleted ও কাজের ইতিহাস দেখুন।',
                              onTap: () => _openStatus(liveGp),
                            ),
                            PortalServiceCard(
                              icon: Icons.history,
                              accentColor: Colors.brown,
                              title: 'GP Activity Audit Log',
                              subtitle:
                                  'কোন Member, Supervisor বা Staff কখন কী কাজ করলো সম্পূর্ণ লগ দেখুন।',
                              onTap: () => _openLogs(liveGp),
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 22),

                    // Active Batch Breakdown + Quick Exports
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        Text(
                          'Active Batch Work Demand (${_batchSelections.length})',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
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
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Text(
                          '"${liveGp.effectiveBatchName}" ব্যাচে এখনো কোনো Member বা Supervisor Work Demand জমা দেননি।',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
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
