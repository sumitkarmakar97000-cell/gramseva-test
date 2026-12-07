import 'package:flutter/material.dart';
import '../../core/services/auth_service.dart';
import '../admin/admin_dashboard.dart';
import '../home/home_screen.dart';
import '../super_admin/super_admin_dashboard.dart';
import '../user/office_staff_dashboard.dart';
import '../user/user_dashboard.dart';
import 'subscription_blocked_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final AuthService _authService = AuthService();

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    await Future.delayed(const Duration(milliseconds: 800));
    try {
      final session = await _authService.getCurrentSession();
      if (!mounted) return;

      if (session == null || !session.user.isActive) {
        await _authService.logout();
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
        return;
      }

      final user = session.user;
      if (user.isSuperAdmin) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => SuperAdminDashboard(superAdmin: user),
          ),
        );
        return;
      }

      final panchayat = session.panchayat;
      if (panchayat == null || !panchayat.isSubscriptionValid) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => SubscriptionBlockedScreen(
              user: user,
              panchayat: panchayat,
            ),
          ),
        );
        return;
      }

      if (user.isGpAdmin) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => AdminDashboard(
              adminUser: user,
              panchayat: panchayat,
            ),
          ),
        );
      } else if (user.isOfficeStaff) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => OfficeStaffDashboard(
              staffUser: user,
              panchayat: panchayat,
            ),
          ),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => UserDashboard(
              currentUser: user,
              panchayat: panchayat,
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFE65100),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.account_balance, size: 80, color: Colors.white),
            SizedBox(height: 16),
            Text(
              'GramSeva',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Digital Panchayat Services',
              style: TextStyle(fontSize: 14, color: Colors.white70),
            ),
            SizedBox(height: 24),
            CircularProgressIndicator(color: Colors.white),
          ],
        ),
      ),
    );
  }
}
