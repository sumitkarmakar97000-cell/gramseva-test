import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../firebase_options.dart';
import '../models/panchayat_model.dart';
import '../models/user_model.dart';

class SessionData {
  final UserModel user;
  final PanchayatModel? panchayat;

  const SessionData({
    required this.user,
    this.panchayat,
  });
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static String normalizeGpCode(String gpCode) {
    return gpCode.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '');
  }

  String _formatEmail(String userId, {String? gpCode}) {
    final cleanId = userId.trim().toLowerCase().replaceAll(' ', '');
    if (cleanId.contains('@')) return cleanId;
    final cleanGp = gpCode != null ? normalizeGpCode(gpCode) : '';
    if (cleanGp.isNotEmpty) {
      return '${cleanGp}__$cleanId@gramseva.app';
    }
    return '$cleanId@jobcard.local';
  }

  Future<SessionData?> getCurrentSession() async {
    final firebaseUser = _auth.currentUser;
    if (firebaseUser == null) return null;

    final userDoc = await _db.collection('users').doc(firebaseUser.uid).get();
    if (!userDoc.exists || userDoc.data() == null) return null;

    final userModel = UserModel.fromMap(userDoc.data()!, userDoc.id);
    if (userModel.isSuperAdmin) {
      return SessionData(user: userModel);
    }

    if (userModel.panchayatId.isEmpty) {
      return SessionData(user: userModel);
    }

    final gpDoc = await _db
        .collection('panchayats')
        .doc(userModel.panchayatId)
        .get();
    final panchayat = gpDoc.exists && gpDoc.data() != null
        ? PanchayatModel.fromMap(gpDoc.data()!, gpDoc.id)
        : null;

    return SessionData(user: userModel, panchayat: panchayat);
  }

  Future<SessionData> login({
    required String userId,
    required String password,
    String? gpCode,
  }) async {
    final email = _formatEmail(userId, gpCode: gpCode);
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password.trim(),
    );

    final uid = credential.user!.uid;
    final doc = await _db.collection('users').doc(uid).get();

    if (!doc.exists || doc.data() == null) {
      await _auth.signOut();
      throw Exception(
          'ইউজার প্রোফাইল পাওয়া যায়নি। Admin-এর সাথে যোগাযোগ করুন।');
    }

    final userModel = UserModel.fromMap(doc.data()!, doc.id);

    if (!userModel.isActive) {
      await _auth.signOut();
      throw Exception(
          'আপনার অ্যাকাউন্টটি Deactive করা হয়েছে। Admin-এর সাথে যোগাযোগ করুন।');
    }

    if (userModel.isSuperAdmin) {
      return SessionData(user: userModel);
    }

    if (userModel.panchayatId.isEmpty) {
      await _auth.signOut();
      throw Exception('এই অ্যাকাউন্টের সাথে কোনো Panchayat যুক্ত নেই।');
    }

    final gpDoc = await _db
        .collection('panchayats')
        .doc(userModel.panchayatId)
        .get();
    final panchayat = gpDoc.exists && gpDoc.data() != null
        ? PanchayatModel.fromMap(gpDoc.data()!, gpDoc.id)
        : null;

    return SessionData(user: userModel, panchayat: panchayat);
  }

  Future<void> createUserInPanchayat({
    required PanchayatModel panchayat,
    required String userId,
    required String userName,
    required String password,
    String role = 'supervisor',
    String assignedSansad = '',
  }) async {
    final cleanUserId = userId.trim();
    if (cleanUserId.isEmpty) {
      throw Exception('User ID খালি রাখা যাবে না।');
    }

    if (UserModel.gpTeamRoles.contains(role)) {
      final existingUsersSnap = await _db
          .collection('users')
          .where('panchayatId', isEqualTo: panchayat.id)
          .get();
      final currentCount = existingUsersSnap.docs.where((d) {
        final r = (d.data()['role'] ?? '').toString().trim().toLowerCase();
        return UserModel.gpTeamRoles.contains(r);
      }).length;
      final limit = panchayat.effectiveMaxUsers;
      if (currentCount >= limit) {
        throw Exception(
            'এই Panchayat-এর সর্বোচ্চ User সীমা ($limit) পূর্ণ হয়েছে। Plan আপগ্রেড করুন।');
      }
    }

    FirebaseApp? tempApp;
    try {
      final email = _formatEmail(cleanUserId, gpCode: panchayat.code);
      tempApp = await Firebase.initializeApp(
        name: 'UserCreationApp_${DateTime.now().millisecondsSinceEpoch}',
        options: DefaultFirebaseOptions.currentPlatform,
      );

      final tempAuth = FirebaseAuth.instanceFor(app: tempApp);
      final userCred = await tempAuth.createUserWithEmailAndPassword(
        email: email,
        password: password.trim(),
      );

      final newUid = userCred.user!.uid;
      final newUser = UserModel(
        uid: newUid,
        userId: cleanUserId.toUpperCase(),
        userName: userName.trim(),
        role: role,
        panchayatId: panchayat.id,
        panchayatCode: panchayat.code,
        panchayatName: panchayat.name,
        assignedSansad: assignedSansad.trim(),
        isActive: true,
        selectedCount: 0,
        isSubmitted: false,
      );

      await _db.collection('users').doc(newUid).set(newUser.toMap());
      await tempAuth.signOut();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw Exception(
          'এই Login ID আগে ব্যবহার করা হয়েছিল। ডিলিট করার পর একই ID আবার বানাতে চাইলে নতুন আরেকটি ID দিন (যেমন ${cleanUserId.toUpperCase()}2) অথবা Firebase Auth থেকে পুরনো ইউজার সরান।',
        );
      }
      rethrow;
    } finally {
      if (tempApp != null) {
        await tempApp.delete();
      }
    }
  }

  Future<PanchayatModel> createPanchayatWithAdmin({
    required String gpCode,
    required String gpName,
    required String block,
    required String district,
    required String state,
    required String planType,
    required int validityDays,
    required int maxUsers,
    required String adminUserId,
    required String adminName,
    required String adminPassword,
  }) async {
    final normalizedId = normalizeGpCode(gpCode);
    if (normalizedId.isEmpty) {
      throw Exception('বৈধ GP Code দিন (যেমন: KAZIGRAM)।');
    }

    final gpRef = _db.collection('panchayats').doc(normalizedId);
    final existing = await gpRef.get();
    if (existing.exists) {
      throw Exception('এই GP Code ($normalizedId) ইতিমধ্যে তৈরি করা আছে!');
    }

    final now = DateTime.now();
    final panchayat = PanchayatModel(
      id: normalizedId,
      code: normalizedId.toUpperCase(),
      name: gpName.trim(),
      block: block.trim(),
      district: district.trim(),
      state: state.trim().isEmpty ? 'West Bengal' : state.trim(),
      planType: planType,
      subscriptionStatus: 'active',
      isActive: true,
      maxUsers: maxUsers,
      startDate: now,
      expiryDate: now.add(Duration(days: validityDays)),
    );

    await gpRef.set(panchayat.toMap());

    try {
      await createUserInPanchayat(
        panchayat: panchayat,
        userId: adminUserId,
        userName: adminName,
        password: adminPassword,
        role: 'admin',
      );
    } catch (e) {
      await gpRef.delete();
      rethrow;
    }

    return panchayat;
  }

  Future<void> changePassword(
      String currentPassword, String newPassword) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('লগইন সেশন পাওয়া যায়নি।');
    }

    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword.trim(),
    );

    await user.reauthenticateWithCredential(cred);
    await user.updatePassword(newPassword.trim());
  }

  Future<void> logout() async {
    await _auth.signOut();
  }
}
