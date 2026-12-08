import 'package:flutter/material.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../admin/admin_schemes_screen.dart';
import '../home/home_screen.dart';
import 'job_card_status_view.dart';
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

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(panchayat.name, style: const TextStyle(fontSize: 16)),
            Text(
              'Office Staff: ${staffUser.userName} (${staffUser.userId})',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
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
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'স্বাগতম, ${staffUser.userName}',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '${panchayat.name} (${panchayat.code}) • Office Staff Portal',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
                const SizedBox(height: 20),
                Card(
                  elevation: 3,
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: const CircleAvatar(
                      backgroundColor: saffronPrimary,
                      child: Icon(Icons.table_chart, color: Colors.white),
                    ),
                    title: const Text(
                      'Office Scheme Entry (Q–AN + 54-Col Excel)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'User-দের জমা দেওয়া Scheme-এ Q থেকে AN পূরণ করে পূর্ণাঙ্গ Excel (.xlsx) বা PDF ডাউনলোড করুন',
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AdminSchemesScreen(
                          panchayat: panchayat,
                          adminUser: staffUser,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  elevation: 3,
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF0F766E),
                      child: Icon(Icons.payments_outlined, color: Colors.white),
                    ),
                    title: const Text(
                      'VB-G RAM-G Payment Monitoring System',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'Scheme Code, Wagelist, FTO, Date, Sanction No এন্ট্রি, FTO Copy আপলোড ও Excel ডাউনলোড করুন',
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PaymentMonitoringScreen(
                          panchayat: panchayat,
                          currentUser: staffUser,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  elevation: 3,
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: CircleAvatar(
                      backgroundColor: Colors.green.shade700,
                      child: const Icon(Icons.work, color: Colors.white),
                    ),
                    title: const Text(
                      'Work Demand & Form 4A',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'Job Card সিলেক্ট করে Submit ও Form 4A PDF ডাউনলোড করুন',
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => UserDashboard(
                          currentUser: staffUser,
                          panchayat: panchayat,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  elevation: 3,
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF0284C7),
                      child: Icon(Icons.fact_check_outlined, color: Colors.white),
                    ),
                    title: const Text(
                      'Job Card Status Check',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'নাম অথবা Job Card নম্বর দিয়ে বর্তমান ব্যাচ ও পূর্বের কাজের ইতিহাস দেখুন',
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => JobCardStatusScreen(
                          panchayat: panchayat,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
