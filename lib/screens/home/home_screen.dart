import 'package:flutter/material.dart';
import '../../core/widgets/legal_disclaimer_widget.dart';
import '../auth/login_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _openLogin(BuildContext context, {bool superAdmin = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LoginScreen(initialSuperAdminMode: superAdmin),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);
    const saffronDark = Color(0xFFBF360C);
    const greenAccent = Color(0xFF1B8A5A);

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.grey.shade300),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [saffronDark, saffronPrimary],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Expanded(
                                  child: Row(
                                    children: [
                                      Icon(Icons.account_balance,
                                          color: Colors.white, size: 34),
                                      SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'GramSeva',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 22,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Multi-Panchayat Digital Platform',
                                              style: TextStyle(
                                                color: Colors.white70,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: greenAccent,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Text(
                                    'Panchayat SaaS',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            const Text(
                              'Welcome to GramSeva',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Your Panchayat, Your Staff, One Digital Platform.',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 20),
                            Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _openLogin(context),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: 18, vertical: 16),
                                  child: Row(
                                    children: [
                                      Icon(Icons.login,
                                          color: saffronPrimary, size: 22),
                                      SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          'Panchayat Admin / Staff Login',
                                          style: TextStyle(
                                            color: saffronPrimary,
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      Icon(Icons.arrow_forward,
                                          color: saffronPrimary, size: 22),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Platform Services',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1F2937),
                              ),
                            ),
                            const SizedBox(height: 16),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final services = [
                                  const _PlatformServiceItem(
                                    icon: Icons.campaign_outlined,
                                    accentColor: Color(0xFF7C3AED),
                                    title: 'Public Information & Notice Board',
                                    subtitle:
                                        'গ্রাম পঞ্চায়েতের জরুরি বিজ্ঞপ্তি, সাধারণ তথ্য ও সরকারি ঘোষণা দেখুন।',
                                  ),
                                  const _PlatformServiceItem(
                                    icon: Icons.work_outline,
                                    accentColor: greenAccent,
                                    title: 'Apply for Work',
                                    subtitle:
                                        'Job Card নির্বাচন করে কাজের আবেদন ও Form 4A PDF তৈরি করুন।',
                                  ),
                                  const _PlatformServiceItem(
                                    icon: Icons.assignment_outlined,
                                    accentColor: saffronPrimary,
                                    title: 'Scheme Application',
                                    subtitle:
                                        'প্রকল্পের তথ্য এন্ট্রি, জিও-ট্যাগ ছবি আপলোড ও রিপোর্ট তৈরি করুন।',
                                  ),
                                  const _PlatformServiceItem(
                                    icon: Icons.fact_check_outlined,
                                    accentColor: Color(0xFF0284C7),
                                    title: 'Job Card Status Check',
                                    subtitle:
                                        'Gram Panchayat লগইন করে Job Card, e-KYC ও কাজের অবস্থা যাচাই করুন।',
                                  ),
                                  const _PlatformServiceItem(
                                    icon: Icons.payments_outlined,
                                    accentColor: Color(0xFF0F766E),
                                    title: 'Payment Monitoring System',
                                    subtitle:
                                        'Scheme, Wagelist, FTO অ্যামাউন্ট ম্যাচ/মিসম্যাচ যাচাই, FTO Copy ও Excel ডাউনলোড করুন।',
                                  ),
                                  const _PlatformServiceItem(
                                    icon: Icons.pending_actions_outlined,
                                    accentColor: Color(0xFFB91C1C),
                                    title: 'Muster Roll Monitoring System',
                                    subtitle:
                                        'Issued ও Filled রিপোর্ট ম্যাচ করে Pending E-MR ও T+8 অনুযায়ী Overdue দিন দেখুন।',
                                  ),
                                ];

                                if (constraints.maxWidth >= 600) {
                                  return Column(
                                    children: [
                                      for (var row = 0;
                                          row < services.length;
                                          row += 2) ...[
                                        if (row > 0) const SizedBox(height: 14),
                                        IntrinsicHeight(
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Expanded(
                                                child: _buildServiceCard(
                                                  context,
                                                  services[row],
                                                ),
                                              ),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                child: row + 1 < services.length
                                                    ? _buildServiceCard(
                                                        context,
                                                        services[row + 1],
                                                      )
                                                    : const SizedBox.shrink(),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  );
                                }

                                return Column(
                                  children: [
                                    for (var i = 0; i < services.length; i++) ...[
                                      if (i > 0) const SizedBox(height: 12),
                                      _buildServiceCard(context, services[i]),
                                    ],
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 22),
                            const LegalDisclaimerBanner(),
                            const SizedBox(height: 16),
                            Divider(color: Colors.grey.shade200, height: 1),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'GramSeva • Digital Panchayat Services',
                                        style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      RichText(
                                        text: TextSpan(
                                          style: TextStyle(
                                            color: Colors.grey.shade700,
                                            fontSize: 12.5,
                                          ),
                                          children: const [
                                            TextSpan(text: 'Powered by '),
                                            TextSpan(
                                              text: 'Sumit Karmakar',
                                              style: TextStyle(
                                                color: saffronDark,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () =>
                                      _openLogin(context, superAdmin: true),
                                  icon: const Icon(Icons.admin_panel_settings,
                                      size: 18),
                                  label: const Text('Super Admin'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildServiceCard(BuildContext context, _PlatformServiceItem item) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openLogin(context),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: item.accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(item.icon, color: item.accentColor, size: 24),
              ),
              const SizedBox(height: 12),
              Text(
                item.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF6B7280),
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlatformServiceItem {
  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;

  const _PlatformServiceItem({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
  });
}
