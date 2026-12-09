import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/widgets/portal_shell.dart';
import '../auth/subscription_blocked_screen.dart';
import '../home/home_screen.dart';
import '../user/muster_t8_tracker_screen.dart';
import '../user/payment_monitoring_screen.dart';
import 'activity_log_screen.dart';
import 'admin_demand_screen.dart';
import 'admin_schemes_screen.dart';
import 'demand_batches_screen.dart';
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

  AdminSummaryCounts? _counts;
  bool _loadingCounts = true;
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

  Future<void> _logout() async {
    await AuthService().logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  Future<void> _openDemand(PanchayatModel liveGp) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminDemandScreen(
          panchayat: liveGp,
          adminUser: widget.adminUser,
        ),
      ),
    );
    _refreshCounts(liveGp.effectiveBatchId);
  }

  Future<void> _openSchemes(PanchayatModel liveGp) async {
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
  }

  Future<void> _openPayment(PanchayatModel liveGp) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentMonitoringScreen(
          panchayat: liveGp,
          currentUser: widget.adminUser,
        ),
      ),
    );
  }

  Future<void> _openMusterT8(PanchayatModel liveGp) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MusterT8TrackerScreen(
          panchayat: liveGp,
          currentUser: widget.adminUser,
        ),
      ),
    );
  }

  Future<void> _openStatusUpload(PanchayatModel liveGp) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobCardStatusUploadScreen(
          panchayat: liveGp,
          adminUser: widget.adminUser,
        ),
      ),
    );
  }

  Future<void> _openUsers(PanchayatModel liveGp) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserManagementScreen(
          panchayat: liveGp,
          adminUser: widget.adminUser,
        ),
      ),
    );
    _refreshCounts(liveGp.effectiveBatchId);
  }

  Future<void> _openLogs(PanchayatModel liveGp) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ActivityLogScreen(panchayat: liveGp),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);
    const saffronDark = Color(0xFFBF360C);
    const greenAccent = Color(0xFF1B8A5A);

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

        return PortalSidebarShell(
          title: liveGp.name,
          subtitle: 'GP Admin • Code: ${liveGp.code}',
          footerLine:
              '${widget.adminUser.userName} • ${liveGp.planType.toUpperCase()} ($daysLeft days) • v2.6',
          sidebarColor: saffronDark,
          accentColor: saffronPrimary,
          onRefresh: () => _refreshCounts(liveGp.effectiveBatchId),
          onLogout: _logout,
          navItems: [
            PortalNavItem(
              icon: Icons.dashboard,
              label: 'Admin Home',
              active: true,
              onTap: () {},
            ),
            PortalNavItem(
              icon: Icons.work_outline,
              label: 'VB-G RAM-G Demand',
              badge: 'All-in-1',
              onTap: () => _openDemand(liveGp),
            ),
            PortalNavItem(
              icon: Icons.assignment_outlined,
              label: '54-Col Scheme Portal',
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
              label: 'Status Excel Upload',
              onTap: () => _openStatusUpload(liveGp),
            ),
            PortalNavItem(
              icon: Icons.manage_accounts,
              label: 'GP Team & Roles',
              onTap: () => _openUsers(liveGp),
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
                constraints: const BoxConstraints(maxWidth: 1020),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Welcome Header + Active Batch Pill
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
                              'স্বাগতম, ${widget.adminUser.userName}',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF8D2300),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${liveGp.name} (${liveGp.code}) • Plan: ${liveGp.planType.toUpperCase()} • Valid till $expiryDateText ($daysLeft days left)',
                              style: TextStyle(
                                fontSize: 13,
                                color: isExpiringSoon
                                    ? Colors.orange.shade900
                                    : Colors.grey.shade700,
                                fontWeight: isExpiringSoon
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.layers,
                              size: 16, color: saffronDark),
                          backgroundColor: Colors.orange.shade50,
                          side: BorderSide(color: Colors.orange.shade200),
                          label: Text(
                            'Active Batch: ${liveGp.effectiveBatchName}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: saffronDark,
                            ),
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DemandBatchesScreen(
                                panchayat: liveGp,
                                adminUser: widget.adminUser,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_counts?.errorNote != null) ...[
                      Container(
                        width: double.infinity,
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

                    // Compact 4-up KPI Row
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 700;
                        final kpis = [
                          PortalKpiCard(
                            title: 'Master Job Cards',
                            value: _loadingCounts
                                ? '...'
                                : '${_counts?.jobCardsCount ?? 0}',
                            icon: Icons.credit_card,
                            color: Colors.blue.shade700,
                          ),
                          PortalKpiCard(
                            title: 'Batch Selections',
                            value: _loadingCounts
                                ? '...'
                                : '${_counts?.batchSelectionsCount ?? 0}',
                            icon: Icons.check_circle,
                            color: greenAccent,
                          ),
                          PortalKpiCard(
                            title: 'Pending Office Q–AN',
                            value: _loadingCounts
                                ? '...'
                                : '${_counts?.pendingSchemesCount ?? 0}',
                            icon: Icons.pending_actions,
                            color: Colors.purple.shade700,
                          ),
                          PortalKpiCard(
                            title: 'GP Team (${liveGp.effectiveMaxUsers} Max)',
                            value: _loadingCounts
                                ? '...'
                                : '${_counts?.usersCount ?? 0}',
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
                    const SizedBox(height: 22),

                    const Text(
                      'পঞ্চায়েত অ্যাডমিন সেবাসমূহ (Admin Workspace)',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Box-Box Grid Cards
                    PortalCardGrid(
                      maxColumns: 3,
                      cards: [
                        PortalServiceCard(
                          icon: Icons.work_outline,
                          accentColor: greenAccent,
                          badge: 'All-in-1',
                          title: 'VB-G RAM-G Demand',
                          subtitle:
                              'Master Excel আপলোড, Batch পরিবর্তন, Export Excel, Form 4A PDF, Job Card Manage ও Delete Master Data।',
                          onTap: () => _openDemand(liveGp),
                        ),
                        PortalServiceCard(
                          icon: Icons.note_add_outlined,
                          accentColor: saffronPrimary,
                          title: 'VB-G RAM-G Scheme Portal (54-Col)',
                          subtitle:
                              'ফিল্ড থেকে জমা দেওয়া Scheme-এ Q–AN পূরণ এবং পূর্ণাঙ্গ ৫৪-কলাম Excel/PDF ডাউনলোড করুন।',
                          onTap: () => _openSchemes(liveGp),
                        ),
                        PortalServiceCard(
                          icon: Icons.payments_outlined,
                          accentColor: const Color(0xFF0F766E),
                          title: 'Payment Monitoring System',
                          subtitle:
                              'Scheme Code, Wagelist, FTO, Date, Sanction No এন্ট্রি, FTO Copy আপলোড ও Excel ডাউনলোড।',
                          onTap: () => _openPayment(liveGp),
                        ),
                        PortalServiceCard(
                          icon: Icons.pending_actions_outlined,
                          accentColor: Colors.red.shade700,
                          badge: 'New',
                          title: 'Muster Roll Pending (T+8)',
                          subtitle:
                              'Issued vs Filled ম্যাচ করে পেন্ডিং Unskilled E-MR তালিকা ও T+8 অনুযায়ী Overdue দিন দেখুন।',
                          onTap: () => _openMusterT8(liveGp),
                        ),
                        PortalServiceCard(
                          icon: Icons.fact_check_outlined,
                          accentColor: const Color(0xFF0284C7),
                          title: 'Upload Job Card Status Excel',
                          subtitle:
                              '৯-কলাম সরকারি Status Register (e-KYC, Deleted, Caste, Household, ABPS) আপলোড ও রিপ্লেস করুন।',
                          onTap: () => _openStatusUpload(liveGp),
                        ),
                        PortalServiceCard(
                          icon: Icons.manage_accounts,
                          accentColor: Colors.indigo,
                          title: 'GP Team & Roles',
                          subtitle:
                              'Pradhan, Panchayat Member, Supervisor এবং Office Staff তৈরি ও পরিচালনা করুন।',
                          onTap: () => _openUsers(liveGp),
                        ),
                        PortalServiceCard(
                          icon: Icons.history,
                          accentColor: Colors.brown,
                          title: 'Activity Audit Log',
                          subtitle:
                              'কে কখন Excel Upload, Batch Submit, Scheme বা Payment এন্ট্রি করলো বিস্তারিত দেখুন।',
                          onTap: () => _openLogs(liveGp),
                        ),
                      ],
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
