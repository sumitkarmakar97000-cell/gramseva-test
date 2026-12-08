import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/services/pdf_service.dart';
import '../auth/subscription_blocked_screen.dart';
import '../home/home_screen.dart';
import '../user/payment_monitoring_screen.dart';
import 'activity_log_screen.dart';
import 'admin_schemes_screen.dart';
import 'demand_batches_screen.dart';
import 'excel_upload_screen.dart';
import 'job_card_manage.dart';
import 'job_card_status_upload_screen.dart';
import 'user_management.dart';

class AdminDashboard extends StatefulWidget {
  final UserModel adminUser;
  final PanchayatModel panchayat;

  const AdminDashboard({
    super.key,
    required this.adminUser,
    required this.panchayat,
  });

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();
  final PdfService _pdfService = PdfService();

  AdminSummaryCounts? _counts;
  bool _loadingCounts = true;
  bool _exporting = false;
  String? _lastLoadedBatchId;

  @override
  void initState() {
    super.initState();
    _refreshCounts(widget.panchayat.effectiveBatchId);
  }

  Future<void> _refreshCounts(String batchId) async {
    setState(() => _loadingCounts = true);
    try {
      final counts = await _firestoreService.fetchAdminSummaryCounts(
        gpId: widget.panchayat.id,
        activeBatchId: batchId,
      );
      if (mounted) {
        setState(() {
          _counts = counts;
          _lastLoadedBatchId = batchId;
          _loadingCounts = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingCounts = false);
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

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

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
                  user: widget.adminUser,
                  panchayat: gpSnap.data,
                ),
              ),
            );
          });
        }

        if (_lastLoadedBatchId != null &&
            _lastLoadedBatchId != liveGp.effectiveBatchId &&
            !_loadingCounts) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _refreshCounts(liveGp.effectiveBatchId);
          });
        }

        final daysLeft = liveGp.daysRemaining;
        final isExpiringSoon = daysLeft <= 30;
        final expiryDateText = liveGp.expiryDate != null
            ? DateFormat('dd MMM yyyy').format(liveGp.expiryDate!)
            : 'N/A';

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(liveGp.name, style: const TextStyle(fontSize: 16)),
                Text(
                  'GP Admin • Code: ${liveGp.code}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
            backgroundColor: saffronPrimary,
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh Counts',
                onPressed: () => _refreshCounts(liveGp.effectiveBatchId),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isExpiringSoon
                        ? Colors.orange.shade50
                        : Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isExpiringSoon
                          ? Colors.orange.shade400
                          : Colors.green.shade300,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isExpiringSoon
                            ? Icons.warning_amber_rounded
                            : Icons.verified,
                        color: isExpiringSoon
                            ? Colors.orange.shade800
                            : Colors.green.shade700,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Plan: ${liveGp.planType.toUpperCase()} • Valid till $expiryDateText ($daysLeft days left)',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: isExpiringSoon
                                ? Colors.orange.shade900
                                : Colors.green.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  color: Colors.orange.shade50,
                  child: ListTile(
                    leading: const Icon(Icons.layers, color: saffronPrimary),
                    title: Text(
                      'Active Batch: ${liveGp.effectiveBatchName}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                        'Master Cache Version: v${liveGp.masterVersion} • ট্যাপ করে Batch পরিবর্তন করুন'),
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
                Text(
                  'স্বাগতম, ${widget.adminUser.userName}',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        title: 'Master Job Cards',
                        value: _loadingCounts
                            ? '...'
                            : '${_counts?.jobCardsCount ?? 0}',
                        icon: Icons.credit_card,
                        color: Colors.blue.shade700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        title: 'Staff (${liveGp.effectiveMaxUsers} Max)',
                        value: _loadingCounts
                            ? '...'
                            : '${_counts?.usersCount ?? 0}',
                        icon: Icons.people,
                        color: Colors.orange.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        title: 'Batch Selections',
                        value: _loadingCounts
                            ? '...'
                            : '${_counts?.batchSelectionsCount ?? 0}',
                        icon: Icons.check_circle,
                        color: Colors.green.shade700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        title: 'Pending Office Q–AN',
                        value: _loadingCounts
                            ? '...'
                            : '${_counts?.pendingSchemesCount ?? 0}',
                        icon: Icons.pending_actions,
                        color: Colors.purple.shade700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: saffronPrimary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.table_view),
                        label: const Text('EXPORT EXCEL'),
                        onPressed: _exporting
                            ? null
                            : () => _exportActiveBatch(liveGp, asPdf: false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('FORM 4A PDF'),
                        onPressed: _exporting
                            ? null
                            : () => _exportActiveBatch(liveGp, asPdf: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade300),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.delete_forever),
                    label: const Text('DELETE OLD MASTER DATA'),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('পুরনো Master Data ডিলিট করবেন?'),
                          content: Text(
                              'শুধুমাত্র ${liveGp.name}-এর সব Master Job Card মুছে যাবে। এরপর নতুন Excel আপলোড করতে পারবেন।'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('বাতিল'),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('ডিলিট করুন'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await _firestoreService.clearAllJobCards(
                          liveGp.id,
                          actor: widget.adminUser,
                        );
                        await _refreshCounts(liveGp.effectiveBatchId);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'পুরনো সব Master Data ডিলিট হয়েছে! এখন নতুন Excel আপলোড করুন।'),
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Admin Controls',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _MenuTile(
                  title: 'Work Demand Batches & History',
                  subtitle:
                      'নতুন Batch তৈরি, Active Batch পরিবর্তন এবং পুরনো Batch-এর Excel/PDF দেখুন',
                  icon: Icons.layers,
                  color: saffronPrimary,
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
                _MenuTile(
                  title: 'Upload Master Excel (.xlsx)',
                  subtitle:
                      'Col A (Job Card), Col B (Name) & optional Col C (Sansad/Booth) আপলোড করুন',
                  icon: Icons.upload_file,
                  color: Colors.teal,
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
                _MenuTile(
                  title: 'Upload Job Card Status Excel (.xlsx)',
                  subtitle:
                      '৯-কলাম Status Register (e-KYC, Deleted, Caste, Household) আপলোড ও রিপ্লেস করুন',
                  icon: Icons.fact_check,
                  color: const Color(0xFF0284C7),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => JobCardStatusUploadScreen(
                        panchayat: liveGp,
                        adminUser: widget.adminUser,
                      ),
                    ),
                  ),
                ),
                _MenuTile(
                  title: 'VB-G RAM G Scheme Portal (54-Col)',
                  subtitle:
                      'User-দের জমা দেওয়া Scheme-এ Q–AN পূরণ ও পূর্ণাঙ্গ Excel/PDF ডাউনলোড করুন',
                  icon: Icons.note_add,
                  color: Colors.green.shade700,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AdminSchemesScreen(
                          panchayat: liveGp,
                          adminUser: widget.adminUser,
                        ),
                      ),
                    );
                    _refreshCounts(liveGp.effectiveBatchId);
                  },
                ),
                _MenuTile(
                  title: 'VB-G RAM-G Payment Monitoring System',
                  subtitle:
                      'Scheme Code, Wagelist, FTO, Sanction No এন্ট্রি, FTO Copy আপলোড ও Excel ডাউনলোড',
                  icon: Icons.payments_outlined,
                  color: const Color(0xFF0F766E),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PaymentMonitoringScreen(
                        panchayat: liveGp,
                        currentUser: widget.adminUser,
                      ),
                    ),
                  ),
                ),
                _MenuTile(
                  title: 'User Management',
                  subtitle:
                      'নতুন Staff User তৈরি, Active/Deactive এবং Selection সংখ্যা দেখুন',
                  icon: Icons.manage_accounts,
                  color: Colors.indigo,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => UserManagementScreen(panchayat: liveGp),
                      ),
                    );
                    _refreshCounts(liveGp.effectiveBatchId);
                  },
                ),
                _MenuTile(
                  title: 'Job Card Management',
                  subtitle:
                      'একক Job Card যোগ, Sansad পরিবর্তন বা ডিলিট করুন',
                  icon: Icons.edit_document,
                  color: Colors.deepPurple,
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
                _MenuTile(
                  title: 'Activity Audit Log',
                  subtitle: 'কে কখন Excel Upload, Delete বা Batch Submit করলো দেখুন',
                  icon: Icons.history,
                  color: Colors.brown,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ActivityLogScreen(panchayat: liveGp),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.15),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style:
                          TextStyle(fontSize: 11.5, color: Colors.grey.shade700)),
                  Text(value,
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: color)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _MenuTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color,
          child: Icon(icon, color: Colors.white),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: onTap,
      ),
    );
  }
}
