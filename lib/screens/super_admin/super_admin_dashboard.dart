import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/firestore_service.dart';
import '../home/home_screen.dart';

class SuperAdminDashboard extends StatefulWidget {
  final UserModel superAdmin;
  const SuperAdminDashboard({super.key, required this.superAdmin});

  @override
  State<SuperAdminDashboard> createState() => _SuperAdminDashboardState();
}

class _SuperAdminDashboardState extends State<SuperAdminDashboard> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  String _searchQuery = '';
  String _statusFilter = 'all';

  void _showCreatePanchayatDialog() {
    final gpCodeCtrl = TextEditingController();
    final gpNameCtrl = TextEditingController();
    final blockCtrl = TextEditingController();
    final districtCtrl = TextEditingController();
    final maxUsersCtrl = TextEditingController(text: '30');
    final validityCtrl = TextEditingController(text: '365');
    final adminIdCtrl = TextEditingController(text: 'ADMIN01');
    final adminNameCtrl = TextEditingController();
    final adminPassCtrl = TextEditingController();

    String selectedPlan = 'standard';
    bool isCreating = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('নতুন Gram Panchayat যোগ করুন'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: gpCodeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'GP Code (যেমন: KAZIGRAM)',
                    ),
                  ),
                  TextField(
                    controller: gpNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Gram Panchayat Name',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: blockCtrl,
                          decoration: const InputDecoration(labelText: 'Block'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: districtCtrl,
                          decoration:
                              const InputDecoration(labelText: 'District'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: selectedPlan,
                    decoration:
                        const InputDecoration(labelText: 'Membership Plan'),
                    items: const [
                      DropdownMenuItem(
                          value: 'trial', child: Text('Trial (Free Demo)')),
                      DropdownMenuItem(
                          value: 'basic', child: Text('Basic (Yearly)')),
                      DropdownMenuItem(
                          value: 'standard', child: Text('Standard (Yearly)')),
                      DropdownMenuItem(
                          value: 'pro', child: Text('Pro (Yearly)')),
                    ],
                    onChanged: (val) {
                      if (val == null) return;
                      setDialogState(() {
                        selectedPlan = val;
                        if (val == 'trial') {
                          validityCtrl.text = '14';
                          maxUsersCtrl.text = '5';
                        } else if (val == 'basic') {
                          validityCtrl.text = '365';
                          maxUsersCtrl.text = '15';
                        } else if (val == 'standard') {
                          validityCtrl.text = '365';
                          maxUsersCtrl.text = '30';
                        } else {
                          validityCtrl.text = '365';
                          maxUsersCtrl.text = '30';
                        }
                      });
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: validityCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Validity (Days)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: maxUsersCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Max Staff ID'),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'GP Admin Login Details',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  TextField(
                    controller: adminIdCtrl,
                    decoration: const InputDecoration(
                      labelText: 'GP Admin ID (যেমন: ADMIN01)',
                    ),
                  ),
                  TextField(
                    controller: adminNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'GP Admin Name',
                    ),
                  ),
                  TextField(
                    controller: adminPassCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Admin Password (কমপক্ষে ৬ অক্ষর)',
                    ),
                  ),
                ],
              ),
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
                      if (gpCodeCtrl.text.trim().isEmpty ||
                          gpNameCtrl.text.trim().isEmpty ||
                          adminIdCtrl.text.trim().isEmpty ||
                          adminNameCtrl.text.trim().isEmpty ||
                          adminPassCtrl.text.trim().length < 6) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'সকল তথ্য সঠিকভাবে দিন (Password কমপক্ষে ৬ অক্ষর)'),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => isCreating = true);
                      try {
                        await _authService.createPanchayatWithAdmin(
                          gpCode: gpCodeCtrl.text,
                          gpName: gpNameCtrl.text,
                          block: blockCtrl.text,
                          district: districtCtrl.text,
                          state: 'West Bengal',
                          planType: selectedPlan,
                          validityDays:
                              int.tryParse(validityCtrl.text.trim()) ?? 365,
                          maxUsers:
                              int.tryParse(maxUsersCtrl.text.trim()) ?? 10,
                          adminUserId: adminIdCtrl.text,
                          adminName: adminNameCtrl.text,
                          adminPassword: adminPassCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            backgroundColor: Colors.green,
                            content: Text(
                                'নতুন Panchayat এবং GP Admin সফলভাবে তৈরি হয়েছে!'),
                          ),
                        );
                      } catch (e) {
                        setDialogState(() => isCreating = false);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.red,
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

  void _showManagePlanDialog(PanchayatModel gp) {
    String selectedPlan = gp.planType;
    final maxUsersCtrl = TextEditingController(text: '${gp.maxUsers}');
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${gp.name} (${gp.code})'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: ['trial', 'basic', 'standard', 'pro']
                        .contains(selectedPlan)
                    ? selectedPlan
                    : 'standard',
                decoration: const InputDecoration(labelText: 'Plan Type'),
                items: const [
                  DropdownMenuItem(value: 'trial', child: Text('Trial')),
                  DropdownMenuItem(value: 'basic', child: Text('Basic')),
                  DropdownMenuItem(value: 'standard', child: Text('Standard')),
                  DropdownMenuItem(value: 'pro', child: Text('Pro')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedPlan = v);
                },
              ),
              TextField(
                controller: maxUsersCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Max Staff Users'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              setDialogState(() => isSaving = true);
                              await _firestoreService.renewPanchayatByDays(
                                panchayat: gp,
                                addDays: 30,
                                planType: selectedPlan,
                                maxUsers: int.tryParse(maxUsersCtrl.text) ??
                                    gp.maxUsers,
                              );
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                            },
                      child: const Text('+30 Days'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: isSaving
                          ? null
                          : () async {
                              setDialogState(() => isSaving = true);
                              await _firestoreService.renewPanchayatByDays(
                                panchayat: gp,
                                addDays: 365,
                                planType: selectedPlan,
                                maxUsers: int.tryParse(maxUsersCtrl.text) ??
                                    gp.maxUsers,
                              );
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                            },
                      child: const Text('+1 Year (365d)'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('বন্ধ করুন'),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      setDialogState(() => isSaving = true);
                      await _firestoreService.updatePanchayatSubscription(
                        panchayatId: gp.id,
                        planType: selectedPlan,
                        subscriptionStatus: gp.subscriptionStatus,
                        isActive: gp.isActive,
                        maxUsers:
                            int.tryParse(maxUsersCtrl.text) ?? gp.maxUsers,
                        expiryDate: gp.expiryDate,
                      );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                    },
              child: const Text('সেভ করুন'),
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
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('GramSeva Super Admin',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text(widget.superAdmin.userName,
                style: const TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () async {
              await _authService.logout();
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
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        onPressed: _showCreatePanchayatDialog,
        icon: const Icon(Icons.add_business),
        label: const Text('Add Panchayat'),
      ),
      body: StreamBuilder<List<PanchayatModel>>(
        stream: _firestoreService.watchAllPanchayats(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Error loading Panchayats: ${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allGps = snapshot.data!;
          final activeCount =
              allGps.where((gp) => gp.isSubscriptionValid).length;
          final expiringSoonCount = allGps
              .where((gp) => gp.isSubscriptionValid && gp.daysRemaining <= 30)
              .length;
          final expiredCount = allGps.length - activeCount;

          final filtered = allGps.where((gp) {
            if (_statusFilter == 'active' && !gp.isSubscriptionValid) {
              return false;
            }
            if (_statusFilter == 'expiring' &&
                (!gp.isSubscriptionValid || gp.daysRemaining > 30)) {
              return false;
            }
            if (_statusFilter == 'expired' && gp.isSubscriptionValid) {
              return false;
            }
            if (_searchQuery.isNotEmpty) {
              return gp.name.toLowerCase().contains(_searchQuery) ||
                  gp.code.toLowerCase().contains(_searchQuery) ||
                  gp.district.toLowerCase().contains(_searchQuery);
            }
            return true;
          }).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    _SummaryBox(
                        label: 'Total GP',
                        value: '${allGps.length}',
                        color: Colors.blue.shade800),
                    const SizedBox(width: 8),
                    _SummaryBox(
                        label: 'Active',
                        value: '$activeCount',
                        color: Colors.green.shade700),
                    const SizedBox(width: 8),
                    _SummaryBox(
                        label: 'Expiring <=30d',
                        value: '$expiringSoonCount',
                        color: Colors.orange.shade800),
                    const SizedBox(width: 8),
                    _SummaryBox(
                        label: 'Expired/Off',
                        value: '$expiredCount',
                        color: Colors.red.shade700),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'GP Name, GP Code বা District খুঁজুন...',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) =>
                      setState(() => _searchQuery = v.trim().toLowerCase()),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _statusFilter == 'all',
                      onSelected: (_) => setState(() => _statusFilter = 'all'),
                    ),
                    ChoiceChip(
                      label: const Text('Active'),
                      selected: _statusFilter == 'active',
                      onSelected: (_) =>
                          setState(() => _statusFilter = 'active'),
                    ),
                    ChoiceChip(
                      label: const Text('Expiring Soon'),
                      selected: _statusFilter == 'expiring',
                      onSelected: (_) =>
                          setState(() => _statusFilter = 'expiring'),
                    ),
                    ChoiceChip(
                      label: const Text('Expired / Off'),
                      selected: _statusFilter == 'expired',
                      onSelected: (_) =>
                          setState(() => _statusFilter = 'expired'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'কোনো Gram Panchayat পাওয়া যায়নি।\nনিচের "Add Panchayat" বাটনে ক্লিক করে প্রথম Panchayat যোগ করুন।',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 84),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final gp = filtered[index];
                          final valid = gp.isSubscriptionValid;
                          final expStr = gp.expiryDate != null
                              ? DateFormat('dd MMM yyyy').format(gp.expiryDate!)
                              : 'Unlimited';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        backgroundColor: valid
                                            ? Colors.green.shade100
                                            : Colors.red.shade100,
                                        child: Icon(
                                          valid
                                              ? Icons.verified
                                              : Icons.lock_outline,
                                          color: valid
                                              ? Colors.green.shade800
                                              : Colors.red.shade800,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${gp.name} (${gp.code})',
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            Text(
                                              '${gp.block.isEmpty ? '-' : gp.block}, ${gp.district.isEmpty ? '-' : gp.district} • Plan: ${gp.planType.toUpperCase()}',
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: Colors.grey.shade700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Switch(
                                        value: gp.isActive,
                                        onChanged: (val) {
                                          _firestoreService
                                              .updatePanchayatSubscription(
                                            panchayatId: gp.id,
                                            planType: gp.planType,
                                            subscriptionStatus:
                                                val ? 'active' : 'suspended',
                                            isActive: val,
                                            maxUsers: gp.maxUsers,
                                            expiryDate: gp.expiryDate,
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 6,
                                    children: [
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text('Expiry: $expStr'),
                                      ),
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(
                                            '${gp.daysRemaining} days left'),
                                      ),
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text('Max Staff: ${gp.maxUsers}'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      TextButton.icon(
                                        icon: const Icon(Icons.edit, size: 18),
                                        label: const Text('Manage Plan'),
                                        onPressed: () =>
                                            _showManagePlanDialog(gp),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              Colors.green.shade700,
                                          foregroundColor: Colors.white,
                                        ),
                                        icon: const Icon(Icons.autorenew,
                                            size: 18),
                                        label: const Text('+1 Year'),
                                        onPressed: () async {
                                          await _firestoreService
                                              .renewPanchayatByDays(
                                            panchayat: gp,
                                            addDays: 365,
                                          );
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                  '${gp.name} ১ বছরের জন্য Renew হয়েছে!'),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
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

class _SummaryBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryBox({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
