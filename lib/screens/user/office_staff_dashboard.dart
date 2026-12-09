import 'package:flutter/material.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/widgets/portal_shell.dart';
import '../admin/admin_schemes_screen.dart';
import '../home/home_screen.dart';
import 'job_card_status_view.dart';
import 'muster_t8_tracker_screen.dart';
import 'payment_monitoring_screen.dart';
import 'user_dashboard.dart';

class OfficeStaffDashboard extends StatelessWidget {
  final UserModel staffUser;
  final PanchayatModel panchayat;

  const OfficeStaffDashboard({
    super.key,
    required this.staffUser,
    required this.panchayat,
  });

  Future<void> _logout(BuildContext context) async {
    await AuthService().logout();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  void _openSchemeEntry(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminSchemesScreen(
          panchayat: panchayat,
          adminUser: staffUser,
        ),
      ),
    );
  }

  void _openPaymentMonitoring(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentMonitoringScreen(
          panchayat: panchayat,
          currentUser: staffUser,
        ),
      ),
    );
  }

  void _openMusterT8(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MusterT8TrackerScreen(
          panchayat: panchayat,
          currentUser: staffUser,
        ),
      ),
    );
  }

  void _openWorkDemand(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserDashboard(
          currentUser: staffUser,
          panchayat: panchayat,
        ),
      ),
    );
  }

  void _openStatusCheck(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobCardStatusScreen(
          panchayat: panchayat,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);
    const saffronDark = Color(0xFFBF360C);
    const greenAccent = Color(0xFF1B8A5A);
    const tealAccent = Color(0xFF0F766E);
    const skyBlue = Color(0xFF0284C7);

    return PortalSidebarShell(
      title: panchayat.name,
      subtitle: 'Office Staff • ${panchayat.code}',
      footerLine: '${staffUser.userName} (${staffUser.userId})',
      sidebarColor: saffronDark,
      accentColor: saffronPrimary,
      onLogout: () => _logout(context),
      navItems: [
        PortalNavItem(
          icon: Icons.dashboard,
          label: 'Office Home',
          active: true,
          onTap: () {},
        ),
        PortalNavItem(
          icon: Icons.table_chart,
          label: 'Scheme Entry (Q–AN)',
          onTap: () => _openSchemeEntry(context),
        ),
        PortalNavItem(
          icon: Icons.payments_outlined,
          label: 'Payment Monitoring',
          onTap: () => _openPaymentMonitoring(context),
        ),
        PortalNavItem(
          icon: Icons.pending_actions_outlined,
          label: 'Muster Roll T+8',
          badge: 'New',
          onTap: () => _openMusterT8(context),
        ),
        PortalNavItem(
          icon: Icons.work_outline,
          label: 'Work Demand & Form 4A',
          onTap: () => _openWorkDemand(context),
        ),
        PortalNavItem(
          icon: Icons.fact_check_outlined,
          label: 'Job Card Status Check',
          onTap: () => _openStatusCheck(context),
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                          'স্বাগতম, ${staffUser.userName}',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF8D2300),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${panchayat.name} (${panchayat.code}) • Office Staff Portal',
                          style: TextStyle(
                            fontSize: 13.5,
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
                              size: 16, color: saffronDark),
                          const SizedBox(width: 6),
                          Text(
                            'Active Batch: ${panchayat.effectiveBatchName}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: saffronDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'অফিস স্টাফ সেবাসমূহ (Office Workspace)',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 12),
                PortalCardGrid(
                  maxColumns: 2,
                  cards: [
                    PortalServiceCard(
                      icon: Icons.table_chart,
                      accentColor: saffronPrimary,
                      title: 'Office Scheme Entry (Q–AN + 54-Col Excel)',
                      subtitle:
                          'ফিল্ড থেকে জমা দেওয়া Scheme-এ Q থেকে AN পূরণ করে পূর্ণাঙ্গ Excel (.xlsx) বা PDF ডাউনলোড করুন।',
                      onTap: () => _openSchemeEntry(context),
                    ),
                    PortalServiceCard(
                      icon: Icons.payments_outlined,
                      accentColor: tealAccent,
                      title: 'VB-G RAM-G Payment Monitoring System',
                      subtitle:
                          'Scheme Code, Wagelist, FTO, Date, Sanction No এন্ট্রি, FTO Copy আপলোড ও Excel ডাউনলোড করুন।',
                      onTap: () => _openPaymentMonitoring(context),
                    ),
                    PortalServiceCard(
                      icon: Icons.pending_actions_outlined,
                      accentColor: Colors.red.shade700,
                      badge: 'New',
                      title: 'Muster Roll Pending (T+8 Tracker)',
                      subtitle:
                          'সরকারি Issued ও Filled রিপোর্ট ম্যাচ করে Pending E-MR ও T+8 Overdue দিন বের করুন ও Excel ডাউনলোড করুন।',
                      onTap: () => _openMusterT8(context),
                    ),
                    PortalServiceCard(
                      icon: Icons.work_outline,
                      accentColor: greenAccent,
                      title: 'Work Demand & Form 4A',
                      subtitle:
                          'Job Card সিলেক্ট করে কাজের আবেদন Submit ও Form 4A PDF ডাউনলোড করুন।',
                      onTap: () => _openWorkDemand(context),
                    ),
                    PortalServiceCard(
                      icon: Icons.fact_check_outlined,
                      accentColor: skyBlue,
                      title: 'Job Card Status Check',
                      subtitle:
                          'নাম অথবা Job Card নম্বর দিয়ে e-KYC, ABPS, Deleted ও পূর্বের কাজের ইতিহাস দেখুন।',
                      onTap: () => _openStatusCheck(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
