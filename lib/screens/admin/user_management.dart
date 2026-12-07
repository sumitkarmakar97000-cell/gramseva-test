import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/firestore_service.dart';

class UserManagementScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  const UserManagementScreen({super.key, required this.panchayat});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();

  void _showCreateUserDialog() {
    final userIdCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String selectedRole = 'user';
    bool isCreating = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('নতুন User / Office Staff তৈরি করুন'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'GP Code: ${widget.panchayat.code} (লগইনে এই GP Code লাগবে)',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: selectedRole,
                decoration: const InputDecoration(labelText: 'User Role'),
                items: const [
                  DropdownMenuItem(
                    value: 'user',
                    child: Text('Field User (Work + Scheme PDF)'),
                  ),
                  DropdownMenuItem(
                    value: 'office_staff',
                    child: Text('Office Staff (Q–AN Entry + Excel)'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedRole = val);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: userIdCtrl,
                decoration:
                    const InputDecoration(labelText: 'User ID (যেমন: USER01)'),
              ),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'User Name (বাংলা বা ইংরেজি)'),
              ),
              TextField(
                controller: passCtrl,
                decoration: const InputDecoration(
                    labelText: 'Password (কমপক্ষে ৬ অক্ষর)'),
              ),
            ],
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

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return Scaffold(
      appBar: AppBar(
        title: Text('Users (${widget.panchayat.code})'),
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
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final users = snapshot.data!.docs
              .map((doc) => UserModel.fromMap(doc.data(), doc.id))
              .toList();

          return Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: Colors.orange.shade50,
                child: Text(
                  'Staff Quota: ${users.length} / ${widget.panchayat.effectiveMaxUsers} জন ব্যবহৃত (${widget.panchayat.planType.toUpperCase()} Plan)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Expanded(
                child: users.isEmpty
                    ? const Center(
                        child: Text('এখনো কোনো Staff User তৈরি করা হয়নি।'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(
                            bottom: 80, top: 8, left: 12, right: 12),
                        itemCount: users.length,
                        itemBuilder: (context, index) {
                          final user = users[index];
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: user.isActive
                                    ? Colors.green.shade100
                                    : Colors.red.shade100,
                                child: Icon(
                                  user.isActive
                                      ? Icons.check_circle
                                      : Icons.block,
                                  color:
                                      user.isActive ? Colors.green : Colors.red,
                                ),
                              ),
                              title: Text(
                                '${user.userName} (${user.userId})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                '${user.isOfficeStaff ? "Office Staff (Q–AN + Excel)" : "Field User"} • Job Cards: ${user.selectedCount} টি',
                              ),
                              trailing: Switch(
                                value: user.isActive,
                                activeThumbColor: Colors.green,
                                onChanged: (_) => _firestoreService
                                    .toggleUserStatus(user.uid, user.isActive),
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
