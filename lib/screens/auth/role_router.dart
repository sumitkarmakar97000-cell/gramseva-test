import 'package:flutter/material.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../admin/admin_dashboard.dart';
import '../super_admin/super_admin_dashboard.dart';
import '../user/office_staff_dashboard.dart';
import '../user/pradhan_dashboard.dart';
import '../user/user_dashboard.dart';
import 'subscription_blocked_screen.dart';

void navigateToRoleDashboard(
  BuildContext context, {
  required UserModel user,
  PanchayatModel? panchayat,
  bool clearStack = false,
}) {
  Widget target;
  if (user.isSuperAdmin) {
    target = SuperAdminDashboard(superAdmin: user);
  } else if (panchayat == null || !panchayat.isSubscriptionValid) {
    target = SubscriptionBlockedScreen(user: user, panchayat: panchayat);
  } else if (user.isGpAdmin) {
    target = AdminDashboard(adminUser: user, panchayat: panchayat);
  } else if (user.isPradhan) {
    target = PradhanDashboard(pradhanUser: user, panchayat: panchayat);
  } else if (user.isOfficeStaff) {
    target = OfficeStaffDashboard(staffUser: user, panchayat: panchayat);
  } else {
    target = UserDashboard(currentUser: user, panchayat: panchayat);
  }

  final route = MaterialPageRoute(builder: (_) => target);
  if (clearStack) {
    Navigator.pushAndRemoveUntil(context, route, (_) => false);
  } else {
    Navigator.pushReplacement(context, route);
  }
}
