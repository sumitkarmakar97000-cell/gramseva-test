import 'package:flutter/material.dart';
import '../../core/services/auth_service.dart';
import '../../core/widgets/legal_disclaimer_widget.dart';
import 'role_router.dart';

class LoginScreen extends StatefulWidget {
  final bool initialSuperAdminMode;
  const LoginScreen({super.key, this.initialSuperAdminMode = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _gpCodeController = TextEditingController();
  final _userIdController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();

  bool _isLoading = false;
  bool _obscurePassword = true;
  late bool _isSuperAdminMode;

  @override
  void initState() {
    super.initState();
    _isSuperAdminMode = widget.initialSuperAdminMode;
  }

  @override
  void dispose() {
    _gpCodeController.dispose();
    _userIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final gpCode = _gpCodeController.text.trim();
    final userId = _userIdController.text.trim();
    final password = _passwordController.text.trim();

    if (!_isSuperAdminMode && gpCode.isEmpty && !userId.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('দয়া করে Gram Panchayat Code দিন (যেমন: KAZIGRAM)'),
        ),
      );
      return;
    }

    if (userId.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('দয়া করে Login ID এবং Password দিন')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final session = await _authService.login(
        gpCode: _isSuperAdminMode ? null : gpCode,
        userId: userId,
        password: password,
      );

      if (!mounted) return;
      navigateToRoleDashboard(
        context,
        user: session.user,
        panchayat: session.panchayat,
        clearStack: true,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
        title: Text(
          _isSuperAdminMode ? 'Super Admin Login' : 'GramSeva Portal Login',
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    Icon(
                      _isSuperAdminMode
                          ? Icons.admin_panel_settings
                          : Icons.verified_user,
                      size: 60,
                      color: saffronPrimary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _isSuperAdminMode
                          ? 'Platform Owner Login'
                          : 'Panchayat Login',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isSuperAdminMode
                          ? 'Super Admin Email ও Password দিয়ে লগইন করুন'
                          : 'GP Code, User ID এবং Password দিয়ে লগইন করুন',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Panchayat'),
                          icon: Icon(Icons.account_balance),
                        ),
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Super Admin'),
                          icon: Icon(Icons.shield),
                        ),
                      ],
                      selected: {_isSuperAdminMode},
                      onSelectionChanged: (val) {
                        setState(() => _isSuperAdminMode = val.first);
                      },
                    ),
                    const SizedBox(height: 20),
                    if (!_isSuperAdminMode) ...[
                      TextField(
                        controller: _gpCodeController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Gram Panchayat Code (যেমন: KAZIGRAM)',
                          prefixIcon: Icon(Icons.location_city),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: _userIdController,
                      keyboardType: _isSuperAdminMode
                          ? TextInputType.emailAddress
                          : TextInputType.text,
                      decoration: InputDecoration(
                        labelText: _isSuperAdminMode
                            ? 'Super Admin Email'
                            : 'User ID / Admin ID',
                        prefixIcon: const Icon(Icons.person),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      onSubmitted: (_) => _isLoading ? null : _handleLogin(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: saffronPrimary,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _isLoading ? null : _handleLogin,
                        child: _isLoading
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : const Text(
                                'LOGIN',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const LegalDisclaimerBanner(compact: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
