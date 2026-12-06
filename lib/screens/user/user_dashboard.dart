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
import 'user_scheme_screen.dart';

enum FilterMode { all, selected, pending }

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

  List<JobCardModel> _allCards = [];
  final Set<String> _selectedKeys = {};
  final Map<String, List<String>> _claimedByOthers = {};

  bool _loadingInitial = true;
  bool _submitting = false;
  bool _showJobCards = false;
  String _searchQuery = '';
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
        setState(() {
          _allCards = loadedCards;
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

  Widget _buildServiceCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    const saffronPrimary = Color(0xFFE65100);
    const saffronDark = Color(0xFFBF360C);
    const buttonDark = Color(0xFF9A2B06);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [saffronDark, saffronPrimary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.deepOrange.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 38),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 22),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                decoration: BoxDecoration(
                  color: buttonDark,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        'আবেদন করতে এগিয়ে যান / Proceed to Apply',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward, color: Colors.white, size: 18),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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

            if (!_showJobCards) {
              return Scaffold(
                backgroundColor: creamBg,
                appBar: AppBar(
                  backgroundColor: saffronPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  automaticallyImplyLeading: false,
                  title: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.volunteer_activism,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          livePanchayat.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.key),
                      tooltip: 'Change Password',
                      onPressed: _showChangePasswordDialog,
                    ),
                    IconButton(
                      icon: const Icon(Icons.logout),
                      tooltip: 'Logout',
                      onPressed: _logout,
                    ),
                  ],
                ),
                body: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 28),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 920),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.orange.shade100,
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                            color: Colors.orange.shade300),
                                      ),
                                      child: const Icon(
                                        Icons.agriculture,
                                        color: saffronDark,
                                        size: 36,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                            '${livePanchayat.name} (${livePanchayat.code}) • User ID: ${widget.currentUser.userId}',
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              color: Colors.grey.shade700,
                                            ),
                                          ),
                                          Text(
                                            'Active Batch: ${livePanchayat.effectiveBatchName}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: saffronDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 28),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final workCard = _buildServiceCard(
                                      icon: Icons.work_outline,
                                      title: 'Apply for Work under VB-G RAM-G',
                                      subtitle:
                                          'Batch: ${livePanchayat.effectiveBatchName}\nJob Card তালিকা দেখতে ও কাজের আবেদন করতে ক্লিক করুন',
                                      onTap: () =>
                                          setState(() => _showJobCards = true),
                                    );
                                    final schemeCard = _buildServiceCard(
                                      icon: Icons.note_add_outlined,
                                      title: 'Scheme Application',
                                      subtitle:
                                          'সরকারি প্রকল্পের আবেদন জমা দিতে ও স্ট্যাটাস দেখতে ক্লিক করুন',
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => UserSchemeScreen(
                                            currentUser: widget.currentUser,
                                            panchayat: livePanchayat,
                                          ),
                                        ),
                                      ),
                                    );

                                    if (constraints.maxWidth > 640) {
                                      return Row(
                                        children: [
                                          Expanded(child: workCard),
                                          const SizedBox(width: 20),
                                          Expanded(child: schemeCard),
                                        ],
                                      );
                                    }
                                    return Column(
                                      children: [
                                        workCard,
                                        const SizedBox(height: 16),
                                        schemeCard,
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
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 16),
                      color: saffronPrimary,
                      child: Text(
                        '${livePanchayat.name} • Powered by GramSeva',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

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
              final isSel =
                  _selectedKeys.contains(_uniqueKey(c.jobCardNumber, c.name));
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
                .where((c) =>
                    _selectedKeys.contains(_uniqueKey(c.jobCardNumber, c.name)))
                .toList();

            return Scaffold(
              appBar: AppBar(
                backgroundColor: saffronPrimary,
                foregroundColor: Colors.white,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: 'Back',
                  onPressed: () => setState(() => _showJobCards = false),
                ),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${livePanchayat.name} • ${livePanchayat.effectiveBatchName}',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${widget.currentUser.userName} (${widget.currentUser.userId})',
                      style: const TextStyle(fontSize: 12),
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
              body: Column(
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
                        hintText:
                            'Job Card Number, নাম বা Sansad খুঁজুন...',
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
                        initialValue: sansads.contains(_selectedSansad)
                            ? _selectedSansad
                            : 'All',
                        decoration: const InputDecoration(
                          labelText: 'Filter by Sansad / Booth',
                          border: OutlineInputBorder(),
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        items: sansads
                            .map((s) =>
                                DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedSansad = v);
                        },
                      ),
                    ),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text('সবগুলো ($totalCount)'),
                          selected: _filterMode == FilterMode.all,
                          onSelected: (_) =>
                              setState(() => _filterMode = FilterMode.all),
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
                              final keyStr =
                                  _uniqueKey(card.jobCardNumber, card.name);
                              final isSelected =
                                  _selectedKeys.contains(keyStr);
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
                                    bottom: BorderSide(
                                        color: Colors.grey.shade300),
                                  ),
                                ),
                                child: ListTile(
                                  onTap: () => _toggleItem(card),
                                  leading: Text('${index + 1}'),
                                  title: Text(
                                    card.jobCardNumber,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                          _submitting
                              ? 'SUBMITTING...'
                              : 'SUBMIT ($selectedCount)',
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
                                  await _firestoreService
                                      .saveAndSubmitUserSelections(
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
