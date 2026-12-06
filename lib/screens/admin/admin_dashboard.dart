import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';
import '../auth/subscription_blocked_screen.dart';
import '../home/home_screen.dart';
import 'excel_upload_screen.dart';
import 'job_card_manage.dart';
import 'user_management.dart';

class AdminDashboard extends StatelessWidget {
  final UserModel adminUser;
  final PanchayatModel panchayat;

  const AdminDashboard({
    super.key,
    required this.adminUser,
    required this.panchayat,
  });

  @override
  Widget build(BuildContext context) {
    final firestoreService = FirestoreService();
    final excelService = ExcelService();
    const saffronPrimary = Color(0xFFE65100);

    return StreamBuilder<PanchayatModel?>(
      stream: firestoreService.watchPanchayat(panchayat.id),
      builder: (context, gpSnap) {
        final liveGp = gpSnap.data ?? panchayat;
        if (gpSnap.hasData &&
            (gpSnap.data == null || !gpSnap.data!.isSubscriptionValid)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => SubscriptionBlockedScreen(
                  user: adminUser,
                  panchayat: gpSnap.data,
                ),
              ),
            );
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
                const SizedBox(height: 14),
                Text(
                  'স্বাগতম, ${adminUser.userName}',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: firestoreService.watchJobCards(liveGp.id),
                        builder: (context, snap) {
                          final count =
                              snap.hasData ? snap.data!.docs.length : 0;
                          return _StatCard(
                            title: 'Total Job Cards',
                            value: '$count',
                            icon: Icons.credit_card,
                            color: Colors.blue.shade700,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: firestoreService.watchPanchayatUsers(liveGp.id),
                        builder: (context, snap) {
                          final count =
                              snap.hasData ? snap.data!.docs.length : 0;
                          return _StatCard(
                            title: 'Staff (${liveGp.maxUsers} Max)',
                            value: '$count',
                            icon: Icons.people,
                            color: Colors.orange.shade800,
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: firestoreService.watchAllSelections(liveGp.id),
                  builder: (context, snap) {
                    final count = snap.hasData ? snap.data!.docs.length : 0;
                    return _StatCard(
                      title: 'Total Selections (All Staff)',
                      value: '$count',
                      icon: Icons.check_circle,
                      color: Colors.green.shade700,
                    );
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.delete_forever),
                        label: const Text('DELETE MASTER DATA'),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text(
                                  'পুরনো Master Data ডিলিট করবেন?'),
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
                            await firestoreService.clearAllJobCards(liveGp.id);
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
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: saffronPrimary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.download),
                        label: const Text('EXPORT ALL EXCEL'),
                        onPressed: () async {
                          final selections = await firestoreService
                              .fetchAllPanchayatSelections(liveGp.id);
                          if (selections.isEmpty) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'এখনো কোনো Selection পাওয়া যায়নি।')),
                            );
                            return;
                          }
                          final res = await excelService.generateSelectedExcel(
                            filePrefix: '${liveGp.code}_ALL_SUBMITTED',
                            selections: selections,
                            panchayatName: liveGp.name,
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(res.isWebDownload
                                  ? '${selections.length} টি কার্ডের Excel ডাউনলোড হয়েছে!'
                                  : '${selections.length} টি কার্ড সেভ হয়েছে:\n${res.path}'),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const Text(
                  'Admin Controls',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _MenuTile(
                  title: 'Upload Master Excel (.xlsx)',
                  subtitle:
                      'Column A (Job Card) & Column B (Name) আপলোড করুন',
                  icon: Icons.upload_file,
                  color: saffronPrimary,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ExcelUploadScreen(panchayat: liveGp),
                    ),
                  ),
                ),
                _MenuTile(
                  title: 'User Management',
                  subtitle:
                      'নতুন Staff User তৈরি, Active/Deactive এবং Selection সংখ্যা দেখুন',
                  icon: Icons.manage_accounts,
                  color: Colors.indigo,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => UserManagementScreen(panchayat: liveGp),
                    ),
                  ),
                ),
                _MenuTile(
                  title: 'Job Card Management',
                  subtitle: 'একক Job Card যোগ, পরিবর্তন বা ডিলিট করুন',
                  icon: Icons.edit_document,
                  color: Colors.deepPurple,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => JobCardManageScreen(panchayat: liveGp),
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
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.15),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                  Text(value,
                      style: TextStyle(
                          fontSize: 22,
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
