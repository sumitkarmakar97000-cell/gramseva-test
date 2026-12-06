import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../home/home_screen.dart';

class SubscriptionBlockedScreen extends StatelessWidget {
  final UserModel user;
  final PanchayatModel? panchayat;

  const SubscriptionBlockedScreen({
    super.key,
    required this.user,
    this.panchayat,
  });

  @override
  Widget build(BuildContext context) {
    final expiryText = panchayat?.expiryDate != null
        ? DateFormat('dd MMM yyyy').format(panchayat!.expiryDate!)
        : 'N/A';
    final isSuspended = panchayat != null &&
        (!panchayat!.isActive || panchayat!.subscriptionStatus == 'suspended');

    return Scaffold(
      backgroundColor: Colors.red.shade50,
      appBar: AppBar(
        backgroundColor: Colors.red.shade700,
        foregroundColor: Colors.white,
        title: const Text('Subscription Status'),
        automaticallyImplyLeading: false,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isSuspended ? Icons.block : Icons.lock_clock,
                      size: 72,
                      color: Colors.red.shade700,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      panchayat == null
                          ? 'Panchayat Account পাওয়া যায়নি'
                          : isSuspended
                              ? 'Panchayat Account সাময়িকভাবে বন্ধ আছে'
                              : 'Yearly Membership মেয়াদ শেষ হয়েছে',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (panchayat != null) ...[
                      Text(
                        '${panchayat!.name} (${panchayat!.code})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Plan: ${panchayat!.planType.toUpperCase()} • Expiry: $expiryText',
                        style: TextStyle(color: Colors.grey.shade700),
                      ),
                      const SizedBox(height: 14),
                    ],
                    const Text(
                      'আপনার সমস্ত ডাটা সম্পূর্ণ নিরাপদ আছে। পরিষেবা পুনরায় চালু করতে GramSeva Support / Super Admin-এর সাথে যোগাযোগ করে প্ল্যান রিনিউ করুন।',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.logout),
                        label: const Text('LOGOUT'),
                        onPressed: () async {
                          await AuthService().logout();
                          if (!context.mounted) return;
                          Navigator.pushAndRemoveUntil(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const HomeScreen(),
                            ),
                            (_) => false,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
