import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/models/job_card_model.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/selection_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/excel_service.dart' show openSavedFile;
import '../../core/services/firestore_service.dart';
import '../../core/services/pdf_service.dart';
import '../auth/subscription_blocked_screen.dart';
import '../home/home_screen.dart';
import 'job_card_status_view.dart';
import 'user_scheme_screen.dart';

enum FilterMode { all, selected, pending }

enum _UserDashboardSection { home, applyWork, statusCheck }

class UserDashboard extends StatefulWidget {
  final UserModel currentUser;
  final PanchayatModel panchayat;

  const UserDashboard({
    super.key,
    required this.currentUser,
    required this.panchayat,
  });

  @override
  State<UserDashboard> createState() => _UserDashboardState();
}

class _UserDashboardState extends State<UserDashboard> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final PdfService _pdfService = PdfService();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _quickLookupController = TextEditingController();

  List<JobCardModel> _allCards = [];
  final Set<String> _selectedKeys = {};
  final Map<String, List<String>> _claimedByOthers = {};

  bool _loadingInitial = true;
  bool _submitting = false;
  _UserDashboardSection _section = _UserDashboardSection.home;
  String _searchQuery = '';
  String _quickLookupQuery = '';
  String _statusInitialQuery = '';
  String _selectedSansad = 'All';
  FilterMode _filterMode = FilterMode.all;
  String? _loadedBatchId;
  int? _loadedMasterVersion;

  String _uniqueKey(String cardNo, String name) =>
      '${cardNo.trim()}||${name.trim()}';

  @override
  void initState() {
    super.initState();
    _loadInitialData(widget.panchayat);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _quickLookupController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData(PanchayatModel gp,
      {bool forceRefresh = false}) async {
    try {
      final batchId = gp.effectiveBatchId;
      final loadedCards = await _firestoreService.fetchJobCardsCached(
        gp,
        forceRefresh: forceRefresh,
      );
      loadedCards.sort((a, b) {
        final c = a.jobCardNumber.compareTo(b.jobCardNumber);
        return c != 0 ? c : a.name.compareTo(b.name);
      });

      final batchSelections = await _firestoreService.fetchBatchSelections(
        gp.id,
        batchId,
      );

      final loadedKeys = <String>{};
      final othersMap = <String, Set<String>>{};

      for (final sel in batchSelections) {
        final k = _uniqueKey(sel.jobCardNumber, sel.name);
        if (sel.uid == widget.currentUser.uid) {
          loadedKeys.add(k);
        } else {
          othersMap.putIfAbsent(k, () => <String>{}).add(sel.userId);
        }
      }

      if (mounted) {
        var initialSansad = _selectedSansad;
        final assigned = widget.currentUser.assignedSansad.trim().toLowerCase();
        if (initialSansad == 'All' && assigned.isNotEmpty) {
          final match = loadedCards.where(
            (c) => c.sansad.trim().toLowerCase() == assigned,
          );
          if (match.isNotEmpty) {
            initialSansad = match.first.sansad;
          }
        }

        setState(() {
          _allCards = loadedCards;
          _selectedSansad = initialSansad;
          _selectedKeys
            ..clear()
            ..addAll(loadedKeys);
          _claimedByOthers
            ..clear()
            ..addEntries(
              othersMap.entries.map((e) => MapEntry(e.key, e.value.toList())),
            );
          _loadedBatchId = batchId;
          _loadedMasterVersion = gp.masterVersion;
          _loadingInitial = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingInitial = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red,
            content: Text('Data load error: $e'),
          ),
        );
      }
    }
  }

  Future<void> _toggleItem(JobCardModel card) async {
    final key = _uniqueKey(card.jobCardNumber, card.name);
    final isCurrentlySelected = _selectedKeys.contains(key);

    if (!isCurrentlySelected && _claimedByOthers.containsKey(key)) {
      final otherUsers = _claimedByOthers[key]!.join(', ');
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Duplicate Selection সতর্কতা'),
          content: Text(
            '${card.jobCardNumber} (${card.name}) ইতিমধ্যে এই Batch-এ ($otherUsers) দ্বারা নির্বাচিত হয়েছে।\n\nতবুও কি আপনি সিলেক্ট করতে চান?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('না, বাতিল করুন'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('হ্যাঁ, সিলেক্ট করুন'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    setState(() {
      if (isCurrentlySelected) {
        _selectedKeys.remove(key);
      } else {
        _selectedKeys.add(key);
      }
    });
  }

  void _showChangePasswordDialog() {
    final oldPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    bool isUpdating = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Password পরিবর্তন করুন'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: oldPassCtrl,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'বর্তমান Password'),
              ),
              TextField(
                controller: newPassCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'নতুন Password (কমপক্ষে ৬ অক্ষর)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('বাতিল'),
            ),
            ElevatedButton(
              onPressed: isUpdating
                  ? null
                  : () async {
                      if (newPassCtrl.text.trim().length < 6) return;
                      setDialogState(() => isUpdating = true);
                      try {
                        await _authService.changePassword(
                          oldPassCtrl.text,
                          newPassCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Password সফলভাবে পরিবর্তন হয়েছে!')),
                        );
                      } catch (e) {
                        setDialogState(() => isUpdating = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    },
              child: const Text('আপডেট'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showForm4APrompt(
    PanchayatModel gp,
    List<JobCardModel> selectedCardsList,
  ) async {
    final workNameCtrl = TextEditingController(text: gp.effectiveBatchName);
    final locationCtrl = TextEditingController();
    final startDateCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    bool generating = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Form 4A জেনারেট করবেন?'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'আপনি কি নির্বাচিত ${selectedCardsList.length} জন শ্রমিকের Form 4A (PDF) ডাউনলোড করতে চান?',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'GP: ${gp.name} | Block: ${gp.block.isEmpty ? "-" : gp.block} | District: ${gp.district.isEmpty ? "-" : gp.district}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: workNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'কাজের বিবরণ/প্রস্তাবিত কাজের নাম (Optional)',
                      isDense: true,
                    ),
                  ),
                  TextField(
                    controller: locationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'কাজের স্থান/গ্রাম (Optional)',
                      isDense: true,
                    ),
                  ),
                  TextField(
                    controller: startDateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'কাজ শুরুর সম্ভাব্য তারিখ (Optional)',
                      isDense: true,
                    ),
                  ),
                  TextField(
                    controller: mobileCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'সুপারভাইজারের মোবাইল নম্বর (Optional)',
                      isDense: true,
                    ),
                  ),
                  TextField(
                    controller: addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'সুপারভাইজারের ঠিকানা (Optional)',
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: generating ? null : () => Navigator.pop(ctx),
              child: const Text('No / না'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE65100),
                foregroundColor: Colors.white,
              ),
              icon: generating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf),
              label: Text(generating ? 'Generating...' : 'Yes / হ্যাঁ, Form 4A'),
              onPressed: generating
                  ? null
                  : () async {
                      setDialogState(() => generating = true);
                      try {
                        final res = await _pdfService.generateWorkDemandPdf(
                          panchayat: gp,
                          batchName: gp.effectiveBatchName,
                          generatedBy: widget.currentUser.userName,
                          selections:
                              _buildCurrentSelections(selectedCardsList, gp),
                          filePrefix:
                              '${gp.code}_${widget.currentUser.userId}',
                          workName: workNameCtrl.text,
                          workLocation: locationCtrl.text,
                          expectedStartDate: startDateCtrl.text,
                          supervisorName: widget.currentUser.userName,
                          supervisorMobile: mobileCtrl.text,
                          supervisorAddress: addressCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.green.shade800,
                            content: Text(res.isWebDownload
                                ? 'Form 4A PDF ডাউনলোড হয়েছে: ${res.fileName}'
                                : 'Form 4A PDF সেভ হয়েছে: ${res.path}'),
                            action: (!res.isWebDownload && res.path != null)
                                ? SnackBarAction(
                                    label: 'OPEN',
                                    textColor: Colors.white,
                                    onPressed: () => openSavedFile(res.path!),
                                  )
                                : null,
                          ),
                        );
                      } catch (e) {
                        setDialogState(() => generating = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.red,
                            content: Text('PDF তৈরি ব্যর্থ: $e'),
                          ),
                        );
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await _authService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  List<SelectionModel> _buildCurrentSelections(
    List<JobCardModel> cards,
    PanchayatModel gp,
  ) {
    return cards
        .map((c) => SelectionModel(
              id: '${gp.effectiveBatchId}_${widget.currentUser.uid}_${_firestoreService.normalizeDocId(c.jobCardNumber, c.name)}',
              uid: widget.currentUser.uid,
              userId: widget.currentUser.userId,
              userName: widget.currentUser.userName,
              panchayatId: gp.id,
              batchId: gp.effectiveBatchId,
              batchName: gp.effectiveBatchName,
              jobCardNumber: c.jobCardNumber,
              name: c.name,
              sansad: c.sansad,
              isSubmitted: true,
            ))
        .toList();
  }

  void _openSchemeScreen(PanchayatModel livePanchayat) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserSchemeScreen(
          currentUser: widget.currentUser,
          panchayat: livePanchayat,
        ),
      ),
    );
  }

  void _openStatusCheck([String query = '']) {
    setState(() {
      _statusInitialQuery = query.trim();
      _section = _UserDashboardSection.statusCheck;
    });
  }

  Widget _buildSidebarContent(
    PanchayatModel livePanchayat, {
    bool closeDrawerOnTap = false,
  }) {
    const sidebarBg = Color(0xFF9A2E00);

    Widget navItem({
      required IconData icon,
      required String label,
      required bool active,
      required VoidCallback onTap,
      String? badgeText,
    }) {
      return Material(
        color: active ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (closeDrawerOnTap) Navigator.pop(context);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: active ? sidebarBg : Colors.white,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                      color: active ? sidebarBg : Colors.white,
                    ),
                  ),
                ),
                if (badgeText != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B8A5A),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badgeText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: sidebarBg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.account_balance,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'GramSeva',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    livePanchayat.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Code: ${livePanchayat.code} • ${widget.currentUser.userId}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  navItem(
                    icon: Icons.dashboard_outlined,
                    label: 'Dashboard Home',
                    active: _section == _UserDashboardSection.home,
                    onTap: () =>
                        setState(() => _section = _UserDashboardSection.home),
                  ),
                  const SizedBox(height: 6),
                  navItem(
                    icon: Icons.work_outline,
                    label: 'Apply for Work',
                    active: _section == _UserDashboardSection.applyWork,
                    onTap: () => setState(
                        () => _section = _UserDashboardSection.applyWork),
                  ),
                  const SizedBox(height: 6),
                  navItem(
                    icon: Icons.assignment_outlined,
                    label: 'Scheme Application',
                    active: false,
                    onTap: () => _openSchemeScreen(livePanchayat),
                  ),
                  const SizedBox(height: 6),
                  navItem(
                    icon: Icons.fact_check_outlined,
                    label: 'Job Card Status Check',
                    badgeText: 'New',
                    active: _section == _UserDashboardSection.statusCheck,
                    onTap: () => _openStatusCheck(_quickLookupController.text),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${widget.currentUser.roleDisplayLabel}: ${widget.currentUser.userName}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (widget.currentUser.assignedSansad.isNotEmpty)
                    Text(
                      'Sansad: ${widget.currentUser.assignedSansad}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 11.5,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.35)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          onPressed: () {
                            if (closeDrawerOnTap) Navigator.pop(context);
                            _loadInitialData(livePanchayat, forceRefresh: true);
                          },
                          icon: const Icon(Icons.sync, size: 16),
                          label: const Text('Sync',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.35)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          onPressed: () {
                            if (closeDrawerOnTap) Navigator.pop(context);
                            _showChangePasswordDialog();
                          },
                          icon: const Icon(Icons.key, size: 16),
                          label: const Text('Pass',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      foregroundColor: Colors.white,
                      elevation: 0,
                    ),
                    onPressed: _logout,
                    icon: const Icon(Icons.logout, size: 18),
                    label: const Text('Logout'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Powered by Sumit Karmakar',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOption2ServiceTile({
    required IconData icon,
    required Color accentColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badge,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade300),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accentColor, size: 26),
                  ),
                  if (badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        badge,
                        style: const TextStyle(
                          color: Color(0xFF0284C7),
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Open',
                    style: TextStyle(
                      color: accentColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_forward, size: 16, color: accentColor),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOption2HomeBody(PanchayatModel livePanchayat) {
    const saffronPrimary = Color(0xFFE65100);
    const saffronDark = Color(0xFFBF360C);
    const skyBlue = Color(0xFF0284C7);
    const greenAccent = Color(0xFF1B8A5A);

    final quickMatches = _quickLookupQuery.isEmpty
        ? const <JobCardModel>[]
        : _allCards.where((c) {
            final q = _quickLookupQuery.toLowerCase();
            return c.name.toLowerCase().contains(q) ||
                c.jobCardNumber.toLowerCase().contains(q) ||
                c.sansad.toLowerCase().contains(q);
          }).toList();

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Welcome Header + Active Batch Pill
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      runSpacing: 10,
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'স্বাগতম, ${widget.currentUser.userName}',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF8D2300),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${livePanchayat.name} (${livePanchayat.code}) • ${widget.currentUser.roleDisplayLabel}'
                              '${widget.currentUser.assignedSansad.isNotEmpty ? ' • ${widget.currentUser.assignedSansad}' : ''}',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.orange.shade200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.layers,
                                  size: 16, color: saffronDark),
                              const SizedBox(width: 6),
                              Text(
                                'Active Batch: ${livePanchayat.effectiveBatchName}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: saffronDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Option 2 Signature: Quick Job Card Status Search Bar
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade300),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.fact_check_outlined,
                                  color: skyBlue, size: 20),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'দ্রুত Job Card স্ট্যাটাস চেক (নাম বা Job Card নম্বর দিয়ে খুঁজুন)',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: skyBlue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final searchField = TextField(
                                controller: _quickLookupController,
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.search),
                                  hintText:
                                      'শ্রমিকের নাম অথবা Job Card নম্বর লিখুন...',
                                  filled: true,
                                  fillColor: const Color(0xFFF9FAFB),
                                  isDense: true,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  suffixIcon: _quickLookupQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear),
                                          onPressed: () {
                                            _quickLookupController.clear();
                                            setState(
                                                () => _quickLookupQuery = '');
                                          },
                                        )
                                      : null,
                                ),
                                onChanged: (v) => setState(
                                    () => _quickLookupQuery = v.trim()),
                                onSubmitted: (v) => _openStatusCheck(v),
                              );

                              final checkBtn = SizedBox(
                                height: 46,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: skyBlue,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(Icons.search, size: 18),
                                  label: const Text(
                                    'Check Status',
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  onPressed: () => _openStatusCheck(
                                      _quickLookupController.text),
                                ),
                              );

                              if (constraints.maxWidth >= 520) {
                                return Row(
                                  children: [
                                    Expanded(child: searchField),
                                    const SizedBox(width: 10),
                                    checkBtn,
                                  ],
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  searchField,
                                  const SizedBox(height: 10),
                                  checkBtn,
                                ],
                              );
                            },
                          ),
                          if (_quickLookupQuery.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            if (quickMatches.isEmpty)
                              Text(
                                '"$_quickLookupQuery"-এর সাথে কোনো কার্ড মেলেনি।',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 12.5,
                                ),
                              )
                            else
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${quickMatches.length} টি মিল পাওয়া গেছে (বিস্তারিত স্ট্যাটাস দেখতে ক্লিক করুন):',
                                    style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  ...quickMatches.take(4).map(
                                        (card) => ListTile(
                                          dense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                  horizontal: 8),
                                          leading: const Icon(
                                            Icons.person_search,
                                            color: skyBlue,
                                            size: 20,
                                          ),
                                          title: Text(
                                            card.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold),
                                          ),
                                          subtitle: Text(
                                            '${card.jobCardNumber}${card.sansad.isNotEmpty ? ' • ${card.sansad}' : ''}',
                                          ),
                                          trailing: const Icon(
                                              Icons.arrow_forward_ios,
                                              size: 14),
                                          onTap: () => _openStatusCheck(
                                              card.jobCardNumber),
                                        ),
                                      ),
                                ],
                              ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Summary Counts Strip
                    Row(
                      children: [
                        _MiniStatBox(
                          label: 'Total Job Cards',
                          count: _allCards.length,
                          color: Colors.blue.shade800,
                        ),
                        const SizedBox(width: 10),
                        _MiniStatBox(
                          label: 'My Selected',
                          count: _selectedKeys.length,
                          color: Colors.green.shade700,
                        ),
                        const SizedBox(width: 10),
                        _MiniStatBox(
                          label: 'Others in Batch',
                          count: _claimedByOthers.length,
                          color: saffronPrimary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    const Text(
                      'পঞ্চায়েত সেবাসমূহ (Services)',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 12),

                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cards = [
                          _buildOption2ServiceTile(
                            icon: Icons.work_outline,
                            accentColor: greenAccent,
                            title: 'Apply for Work under VB-G RAM-G',
                            subtitle:
                                'Batch: ${livePanchayat.effectiveBatchName}\nJob Card তালিকা থেকে শ্রমিক নির্বাচন ও Form 4A PDF তৈরি করুন।',
                            onTap: () => setState(
                                () => _section = _UserDashboardSection.applyWork),
                          ),
                          _buildOption2ServiceTile(
                            icon: Icons.assignment_outlined,
                            accentColor: saffronPrimary,
                            title: 'Scheme Application',
                            subtitle:
                                'প্রকল্পের আবেদন এন্ট্রি, জিও-ট্যাগ ছবি আপলোড ও সম্মিলিত PDF ডাউনলোড করুন।',
                            onTap: () => _openSchemeScreen(livePanchayat),
                          ),
                          _buildOption2ServiceTile(
                            icon: Icons.fact_check_outlined,
                            accentColor: skyBlue,
                            badge: 'New',
                            title: 'Job Card Status Check',
                            subtitle:
                                'নাম অথবা Job Card নম্বর দিয়ে শ্রমিকের বর্তমান ব্যাচ স্ট্যাটাস ও পূর্বের কাজের ইতিহাস দেখুন।',
                            onTap: () =>
                                _openStatusCheck(_quickLookupController.text),
                          ),
                        ];

                        if (constraints.maxWidth >= 680) {
                          return Column(
                            children: [
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(child: cards[0]),
                                    const SizedBox(width: 14),
                                    Expanded(child: cards[1]),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              cards[2],
                            ],
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            cards[0],
                            const SizedBox(height: 12),
                            cards[1],
                            const SizedBox(height: 12),
                            cards[2],
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
          color: saffronPrimary,
          child: Text(
            '${livePanchayat.name} • Powered by Sumit Karmakar',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildApplyWorkBody(PanchayatModel livePanchayat) {
    const saffronPrimary = Color(0xFFE65100);

    final sansads = <String>{
      'All',
      for (final c in _allCards)
        if (c.sansad.isNotEmpty) c.sansad,
    }.toList()
      ..sort();

    final filtered = _allCards.where((c) {
      if (_selectedSansad != 'All' && c.sansad != _selectedSansad) {
        return false;
      }
      final isSel = _selectedKeys.contains(_uniqueKey(c.jobCardNumber, c.name));
      if (_filterMode == FilterMode.selected && !isSel) return false;
      if (_filterMode == FilterMode.pending && isSel) return false;
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return c.jobCardNumber.toLowerCase().contains(q) ||
            c.name.toLowerCase().contains(q) ||
            c.sansad.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    final totalCount = _allCards.length;
    final selectedCount = _selectedKeys.length;
    final pendingCount = totalCount - selectedCount;

    final selectedCardsList = _allCards
        .where((c) => _selectedKeys.contains(_uniqueKey(c.jobCardNumber, c.name)))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _MiniStatBox(
                label: 'Total Cards',
                count: totalCount,
                color: Colors.blue.shade800,
              ),
              const SizedBox(width: 8),
              _MiniStatBox(
                label: 'My Selected',
                count: selectedCount,
                color: Colors.green.shade700,
              ),
              const SizedBox(width: 8),
              _MiniStatBox(
                label: 'My Pending',
                count: pendingCount,
                color: Colors.orange.shade800,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Job Card Number, নাম বা Sansad খুঁজুন...',
              border: const OutlineInputBorder(),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
            ),
            onChanged: (v) =>
                setState(() => _searchQuery = v.trim().toLowerCase()),
          ),
        ),
        if (sansads.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: DropdownButtonFormField<String>(
              initialValue:
                  sansads.contains(_selectedSansad) ? _selectedSansad : 'All',
              decoration: const InputDecoration(
                labelText: 'Filter by Sansad / Booth',
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              items: sansads
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedSansad = v);
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text('সবগুলো ($totalCount)'),
                selected: _filterMode == FilterMode.all,
                onSelected: (_) => setState(() => _filterMode = FilterMode.all),
              ),
              ChoiceChip(
                label: Text('Selected ($selectedCount)'),
                selected: _filterMode == FilterMode.selected,
                selectedColor: Colors.green.shade200,
                onSelected: (_) =>
                    setState(() => _filterMode = FilterMode.selected),
              ),
              ChoiceChip(
                label: Text('Pending ($pendingCount)'),
                selected: _filterMode == FilterMode.pending,
                selectedColor: Colors.orange.shade200,
                onSelected: (_) =>
                    setState(() => _filterMode = FilterMode.pending),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text('কোনো জব কার্ড পাওয়া যায়নি।'),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final card = filtered[index];
                    final keyStr = _uniqueKey(card.jobCardNumber, card.name);
                    final isSelected = _selectedKeys.contains(keyStr);
                    final claimedBy = _claimedByOthers[keyStr];

                    return Container(
                      key: ValueKey(keyStr),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.green.shade50
                            : claimedBy != null
                                ? Colors.amber.shade50
                                : Colors.white,
                        border: Border(
                          bottom: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                      child: ListTile(
                        onTap: () => _toggleItem(card),
                        leading: Text('${index + 1}'),
                        title: Text(
                          card.jobCardNumber,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(card.sansad.isEmpty
                                ? card.name
                                : '${card.name} • ${card.sansad}'),
                            if (claimedBy != null)
                              Text(
                                'Already selected by: ${claimedBy.join(", ")}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                          ],
                        ),
                        trailing: IgnorePointer(
                          child: Checkbox(
                            value: isSelected,
                            activeColor: Colors.green.shade700,
                            onChanged: (_) {},
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 4,
                offset: Offset(0, -2),
              ),
            ],
          ),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: saffronPrimary,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.check_circle),
              label: Text(
                _submitting ? 'SUBMITTING...' : 'SUBMIT ($selectedCount)',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: (selectedCount == 0 || _submitting)
                  ? null
                  : () async {
                      setState(() => _submitting = true);
                      try {
                        await _firestoreService.saveAndSubmitUserSelections(
                          user: widget.currentUser,
                          batchId: livePanchayat.effectiveBatchId,
                          batchName: livePanchayat.effectiveBatchName,
                          selectedCards: selectedCardsList,
                        );
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.green.shade800,
                            content: Text(
                                '$selectedCount টি Job Card "${livePanchayat.effectiveBatchName}"-এ Submit হয়েছে!'),
                          ),
                        );
                        await _showForm4APrompt(
                          livePanchayat,
                          selectedCardsList,
                        );
                      } catch (e) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.red,
                            content: Text('Submit ব্যর্থ: $e'),
                          ),
                        );
                      } finally {
                        if (mounted) {
                          setState(() => _submitting = false);
                        }
                      }
                    },
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);
    const saffronDark = Color(0xFFBF360C);
    const creamBg = Color(0xFFFDF6F0);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(widget.currentUser.uid)
          .snapshots(),
      builder: (context, userSnap) {
        if (userSnap.hasData &&
            userSnap.data!.exists &&
            userSnap.data!.data() != null) {
          final liveUser =
              UserModel.fromMap(userSnap.data!.data()!, userSnap.data!.id);
          if (!liveUser.isActive) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _logout());
          }
        }

        return StreamBuilder<PanchayatModel?>(
          stream: _firestoreService.watchPanchayat(widget.panchayat.id),
          builder: (context, gpSnap) {
            final livePanchayat = gpSnap.data ?? widget.panchayat;
            if (gpSnap.hasData &&
                (gpSnap.data == null || !gpSnap.data!.isSubscriptionValid)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!context.mounted) return;
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SubscriptionBlockedScreen(
                      user: widget.currentUser,
                      panchayat: gpSnap.data,
                    ),
                  ),
                );
              });
            }

            if ((_loadedBatchId != null &&
                    _loadedBatchId != livePanchayat.effectiveBatchId) ||
                (_loadedMasterVersion != null &&
                    _loadedMasterVersion != livePanchayat.masterVersion)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _loadInitialData(livePanchayat);
              });
            }

            if (_loadingInitial) {
              return Scaffold(
                backgroundColor: creamBg,
                appBar: AppBar(
                  backgroundColor: saffronPrimary,
                  foregroundColor: Colors.white,
                  title: Text(livePanchayat.name),
                ),
                body: const Center(child: CircularProgressIndicator()),
              );
            }

            Widget workspaceBody;
            switch (_section) {
              case _UserDashboardSection.home:
                workspaceBody = _buildOption2HomeBody(livePanchayat);
              case _UserDashboardSection.applyWork:
                workspaceBody = _buildApplyWorkBody(livePanchayat);
              case _UserDashboardSection.statusCheck:
                workspaceBody = JobCardStatusView(
                  panchayat: livePanchayat,
                  initialCards: _allCards,
                  initialQuery: _statusInitialQuery,
                  initialVillage: widget.currentUser.assignedSansad,
                  onApplyForWorkTap: () => setState(
                      () => _section = _UserDashboardSection.applyWork),
                );
            }

            final isWide = MediaQuery.sizeOf(context).width >= 840;
            if (isWide) {
              return Scaffold(
                backgroundColor: creamBg,
                body: Row(
                  children: [
                    SizedBox(
                      width: 256,
                      child: _buildSidebarContent(livePanchayat),
                    ),
                    Expanded(child: workspaceBody),
                  ],
                ),
              );
            }

            final mobileTitle = switch (_section) {
              _UserDashboardSection.home => livePanchayat.name,
              _UserDashboardSection.applyWork => 'Apply for Work',
              _UserDashboardSection.statusCheck => 'Job Card Status Check',
            };

            final navIndex = switch (_section) {
              _UserDashboardSection.home => 0,
              _UserDashboardSection.applyWork => 1,
              _UserDashboardSection.statusCheck => 3,
            };

            return Scaffold(
              backgroundColor: creamBg,
              appBar: AppBar(
                backgroundColor: saffronPrimary,
                foregroundColor: Colors.white,
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mobileTitle,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${widget.currentUser.userName} • ${livePanchayat.effectiveBatchName}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Sync Fresh Data',
                    onPressed: () =>
                        _loadInitialData(livePanchayat, forceRefresh: true),
                  ),
                  IconButton(
                    icon: const Icon(Icons.logout),
                    tooltip: 'Logout',
                    onPressed: _logout,
                  ),
                ],
              ),
              drawer: Drawer(
                child: _buildSidebarContent(
                  livePanchayat,
                  closeDrawerOnTap: true,
                ),
              ),
              body: workspaceBody,
              bottomNavigationBar: NavigationBar(
                selectedIndex: navIndex,
                onDestinationSelected: (idx) {
                  if (idx == 0) {
                    setState(() => _section = _UserDashboardSection.home);
                  } else if (idx == 1) {
                    setState(() => _section = _UserDashboardSection.applyWork);
                  } else if (idx == 2) {
                    _openSchemeScreen(livePanchayat);
                  } else if (idx == 3) {
                    _openStatusCheck(_quickLookupController.text);
                  }
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon: Icon(Icons.dashboard),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.work_outline),
                    selectedIcon: Icon(Icons.work),
                    label: 'Work',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.assignment_outlined),
                    selectedIcon: Icon(Icons.assignment),
                    label: 'Schemes',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.fact_check_outlined),
                    selectedIcon: Icon(Icons.fact_check),
                    label: 'Status',
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _MiniStatBox extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _MiniStatBox({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}
