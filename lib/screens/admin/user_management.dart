import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/firestore_service.dart';

class UserManagementScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel? adminUser;

  const UserManagementScreen({
    super.key,
    required this.panchayat,
    this.adminUser,
  });

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();

  static const _roleOptions = [
    (
      value: 'supervisor',
      label: 'VB-G RAM-G Supervisor (Work + Scheme + Status)',
    ),
    (
      value: 'member',
      label: 'Panchayat Member (Sansad Work + Scheme + Status)',
    ),
    (
      value: 'pradhan',
      label: 'Panchayat Pradhan (Monitoring & Reports)',
    ),
    (
      value: 'office_staff',
      label: 'Office Staff (Q–AN Entry + 54-Col Excel)',
    ),
    (
      value: 'user',
      label: 'Field Staff (General)',
    ),
  ];

  Color _roleColor(String role) {
    switch (role) {
      case 'pradhan':
        return const Color(0xFF7C2D12);
      case 'office_staff':
        return Colors.indigo;
      case 'supervisor':
        return Colors.teal.shade700;
      case 'member':
        return const Color(0xFFE65100);
      default:
        return Colors.blueGrey;
    }
  }

  void _showCreateUserDialog() {
    final userIdCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final sansadCtrl = TextEditingController();
    String selectedRole = 'supervisor';
    bool isCreating = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('নতুন GP টিম মেম্বার তৈরি করুন'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'GP Code: ${widget.panchayat.code} (লগইনে এই GP Code লাগবে)',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Role / পদবী',
                    border: OutlineInputBorder(),
                  ),
                  items: _roleOptions
                      .map((r) => DropdownMenuItem(
                            value: r.value,
                            child: Text(r.label,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13)),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedRole = val);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: userIdCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Login ID (যেমন: SUP01 / MEM01 / PRADHAN)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'নাম (বাংলা বা ইংরেজি)',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (selectedRole == 'member' || selectedRole == 'supervisor') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: sansadCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Assigned Sansad / Village (Optional, যেমন: Kajigram-I)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Password (কমপক্ষে ৬ অক্ষর)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isCreating ? null : () => Navigator.pop(ctx),
              child: const Text('বাতিল'),
            ),
            ElevatedButton(
              onPressed: isCreating
                  ? null
                  : () async {
                      if (userIdCtrl.text.trim().isEmpty ||
                          nameCtrl.text.trim().isEmpty ||
                          passCtrl.text.trim().length < 6) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'সঠিক তথ্য দিন (পাসওয়ার্ড কমপক্ষে ৬ অক্ষর হতে হবে)'),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => isCreating = true);
                      try {
                        await _authService.createUserInPanchayat(
                          panchayat: widget.panchayat,
                          userId: userIdCtrl.text,
                          userName: nameCtrl.text,
                          password: passCtrl.text,
                          role: selectedRole,
                          assignedSansad: sansadCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('নতুন User সফলভাবে তৈরি হয়েছে!')),
                        );
                      } catch (e) {
                        setDialogState(() => isCreating = false);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                e.toString().replaceAll('Exception: ', '')),
                          ),
                        );
                      }
                    },
              child: isCreating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('তৈরি করুন'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditRoleDialog(UserModel user) {
    String selectedRole =
        UserModel.gpTeamRoles.contains(user.role) ? user.role : 'user';
    final sansadCtrl = TextEditingController(text: user.assignedSansad);
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${user.userName} (${user.userId})'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedRole,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Role / পদবী',
                  border: OutlineInputBorder(),
                ),
                items: _roleOptions
                    .map((r) => DropdownMenuItem(
                          value: r.value,
                          child: Text(r.label,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13)),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedRole = val);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: sansadCtrl,
                decoration: const InputDecoration(
                  labelText: 'Assigned Sansad / Village (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('বাতিল'),
            ),
            TextButton.icon(
              onPressed: saving
                  ? null
                  : () {
                      Navigator.pop(ctx);
                      _confirmDeleteUser(user);
                    },
              icon: Icon(Icons.delete_outline, color: Colors.red.shade700),
              label: Text(
                'ID ডিলিট',
                style: TextStyle(color: Colors.red.shade700),
              ),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      try {
                        await _firestoreService.updateUserRoleAndSansad(
                          uid: user.uid,
                          role: selectedRole,
                          assignedSansad: sansadCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Update error: $e')),
                        );
                      }
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteUser(UserModel user) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${user.userName} (${user.userId}) ডিলিট করবেন?'),
        content: const Text(
          'এই Login ID ও প্রোফাইল স্থায়ীভাবে ডিলিট হয়ে যাবে। এই ইউজার আর পোর্টালে লগইন করতে পারবে না এবং টিম কোটা খালি হয়ে যাবে।',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('না'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('হ্যাঁ, ID ডিলিট করুন'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await _firestoreService.deleteTeamUser(
        gpId: widget.panchayat.id,
        targetUser: user,
        actor: widget.adminUser,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text('${user.userName} (${user.userId}) ডিলিট হয়েছে!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Delete Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return Scaffold(
      appBar: AppBar(
        title: Text('GP Team & Roles (${widget.panchayat.code})'),
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateUserDialog,
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add),
        label: const Text('New User'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _firestoreService.watchPanchayatUsers(widget.panchayat.id),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final users = snapshot.data!.docs
              .map((doc) => UserModel.fromMap(doc.data(), doc.id))
              .where((u) => UserModel.gpTeamRoles.contains(u.role))
              .toList();

          return Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: Colors.orange.shade50,
                child: Text(
                  'Team Quota: ${users.length} / ${widget.panchayat.effectiveMaxUsers} জন ব্যবহৃত (${widget.panchayat.planType.toUpperCase()} Plan) • ট্যাপ করে Role/Sansad পরিবর্তন করুন',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Expanded(
                child: users.isEmpty
                    ? const Center(
                        child: Text(
                            'এখনো কোনো Pradhan, Member, Supervisor বা Office Staff তৈরি করা হয়নি।'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(
                            bottom: 80, top: 8, left: 12, right: 12),
                        itemCount: users.length,
                        itemBuilder: (context, index) {
                          final user = users[index];
                          final rColor = _roleColor(user.role);
                          return Card(
                            child: ListTile(
                              onTap: () => _showEditRoleDialog(user),
                              leading: CircleAvatar(
                                backgroundColor: user.isActive
                                    ? rColor.withValues(alpha: 0.14)
                                    : Colors.red.shade100,
                                child: Icon(
                                  user.isActive
                                      ? Icons.person
                                      : Icons.block,
                                  color: user.isActive ? rColor : Colors.red,
                                ),
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${user.userName} (${user.userId})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: rColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      user.roleDisplayLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: rColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                '${user.assignedSansad.isNotEmpty ? 'Sansad: ${user.assignedSansad} • ' : ''}Job Cards: ${user.selectedCount} টি',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Switch(
                                    value: user.isActive,
                                    activeThumbColor: Colors.green,
                                    onChanged: (_) => _firestoreService
                                        .toggleUserStatus(
                                            user.uid, user.isActive),
                                  ),
                                  IconButton(
                                    tooltip: 'ID ডিলিট করুন',
                                    icon: Icon(
                                      Icons.delete_outline,
                                      color: Colors.red.shade700,
                                    ),
                                    onPressed: () => _confirmDeleteUser(user),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
