import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/scheme_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';

class AdminSchemesScreen extends StatefulWidget {
  final PanchayatModel panchayat;
  final UserModel adminUser;

  const AdminSchemesScreen({
    super.key,
    required this.panchayat,
    required this.adminUser,
  });

  @override
  State<AdminSchemesScreen> createState() => _AdminSchemesScreenState();
}

class _AdminSchemesScreenState extends State<AdminSchemesScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();
  String _appStatusFilter = 'all';

  void _showCreateSchemeDialog() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('নতুন সরকারি প্রকল্প / Survey যোগ করুন'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Scheme Title (যেমন: Banglar Bari Survey)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'বিবরণ / নির্দেশিকা (Optional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('বাতিল'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (titleCtrl.text.trim().isEmpty) return;
                      setDialogState(() => saving = true);
                      try {
                        await _firestoreService.createScheme(
                          widget.panchayat.id,
                          titleCtrl.text,
                          descCtrl.text,
                          widget.adminUser,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    },
              child: const Text('তৈরি করুন'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Scheme Applications (${widget.panchayat.code})'),
          backgroundColor: saffronPrimary,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(icon: Icon(Icons.assignment), text: 'Applications'),
              Tab(icon: Icon(Icons.list_alt), text: 'Manage Schemes'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: saffronPrimary,
          foregroundColor: Colors.white,
          onPressed: _showCreateSchemeDialog,
          icon: const Icon(Icons.add),
          label: const Text('Add Scheme'),
        ),
        body: TabBarView(
          children: [
            _buildApplicationsTab(),
            _buildSchemesTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildApplicationsTab() {
    return StreamBuilder<List<SchemeApplicationModel>>(
      stream: _firestoreService.watchSchemeApplications(widget.panchayat.id),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Error: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allApps = snap.data!;
        final filtered = _appStatusFilter == 'all'
            ? allApps
            : allApps.where((a) => a.status == _appStatusFilter).toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      children: [
                        ChoiceChip(
                          label: Text('All (${allApps.length})'),
                          selected: _appStatusFilter == 'all',
                          onSelected: (_) =>
                              setState(() => _appStatusFilter = 'all'),
                        ),
                        ChoiceChip(
                          label: const Text('Pending'),
                          selected: _appStatusFilter == 'pending',
                          onSelected: (_) =>
                              setState(() => _appStatusFilter = 'pending'),
                        ),
                        ChoiceChip(
                          label: const Text('Approved'),
                          selected: _appStatusFilter == 'approved',
                          onSelected: (_) =>
                              setState(() => _appStatusFilter = 'approved'),
                        ),
                        ChoiceChip(
                          label: const Text('Rejected'),
                          selected: _appStatusFilter == 'rejected',
                          onSelected: (_) =>
                              setState(() => _appStatusFilter = 'rejected'),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.download, size: 18),
                    label: const Text('Excel'),
                    onPressed: filtered.isEmpty
                        ? null
                        : () async {
                            final res = await _excelService
                                .generateSchemeApplicationsExcel(
                              filePrefix: widget.panchayat.code,
                              applications: filtered,
                              panchayatName: widget.panchayat.name,
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(res.isWebDownload
                                    ? 'Excel ডাউনলোড হয়েছে: ${res.fileName}'
                                    : 'Excel সেভ হয়েছে: ${res.path}'),
                              ),
                            );
                          },
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text('কোনো Scheme Application পাওয়া যায়নি।'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 84),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final app = filtered[index];
                        final statusColor = app.status == 'approved'
                            ? Colors.green.shade700
                            : app.status == 'rejected'
                                ? Colors.red.shade700
                                : Colors.orange.shade800;

                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        app.applicantName,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    Chip(
                                      backgroundColor:
                                          statusColor.withValues(alpha: 0.15),
                                      label: Text(
                                        app.status.toUpperCase(),
                                        style: TextStyle(
                                          color: statusColor,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  'Scheme: ${app.schemeTitle}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                if (app.jobCardNumber.isNotEmpty)
                                  Text('Job Card: ${app.jobCardNumber}'),
                                if (app.phone.isNotEmpty ||
                                    app.sansad.isNotEmpty)
                                  Text(
                                    'Phone: ${app.phone.isEmpty ? "-" : app.phone} • Sansad: ${app.sansad.isEmpty ? "-" : app.sansad}',
                                  ),
                                if (app.remarks.isNotEmpty)
                                  Text('Remarks: ${app.remarks}'),
                                Text(
                                  'Submitted by: ${app.submittedByName} (${app.submittedByUserId})',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    if (app.status != 'rejected')
                                      TextButton(
                                        onPressed: () => _firestoreService
                                            .updateApplicationStatus(
                                          widget.panchayat.id,
                                          app.id,
                                          'rejected',
                                          widget.adminUser,
                                        ),
                                        child: const Text(
                                          'Reject',
                                          style: TextStyle(color: Colors.red),
                                        ),
                                      ),
                                    if (app.status != 'approved')
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              Colors.green.shade700,
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: () => _firestoreService
                                            .updateApplicationStatus(
                                          widget.panchayat.id,
                                          app.id,
                                          'approved',
                                          widget.adminUser,
                                        ),
                                        child: const Text('Approve'),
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
    );
  }

  Widget _buildSchemesTab() {
    return StreamBuilder<List<SchemeModel>>(
      stream: _firestoreService.watchSchemes(widget.panchayat.id),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Error: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final schemes = snap.data!;
        if (schemes.isEmpty) {
          return const Center(
            child: Text(
              'এখনো কোনো Scheme যোগ করা হয়নি।\nনিচের "+ Add Scheme" বাটনে ক্লিক করে প্রকল্প যোগ করুন।',
              textAlign: TextAlign.center,
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
          itemCount: schemes.length,
          itemBuilder: (context, index) {
            final scheme = schemes[index];
            final dateStr = scheme.createdAt != null
                ? DateFormat('dd MMM yyyy').format(scheme.createdAt!)
                : '';

            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.isActive
                      ? Colors.green.shade100
                      : Colors.grey.shade200,
                  child: Icon(
                    Icons.note_add,
                    color: scheme.isActive
                        ? Colors.green.shade800
                        : Colors.grey.shade600,
                  ),
                ),
                title: Text(scheme.title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${scheme.description.isEmpty ? "No description" : scheme.description}${dateStr.isEmpty ? "" : " • $dateStr"}',
                ),
                trailing: Switch(
                  value: scheme.isActive,
                  onChanged: (_) => _firestoreService.toggleSchemeStatus(
                    widget.panchayat.id,
                    scheme.id,
                    scheme.isActive,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
