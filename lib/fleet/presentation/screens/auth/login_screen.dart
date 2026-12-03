import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/fleet_theme.dart';
import '../../../core/storage/session_preferences.dart';
import '../../providers/fleet_providers.dart';
import '../../widgets/login_details_panel.dart';
import 'driver_otp_screen.dart';

class FleetLoginScreen extends ConsumerStatefulWidget {
  const FleetLoginScreen({super.key});

  @override
  ConsumerState<FleetLoginScreen> createState() => _FleetLoginScreenState();
}

class _FleetLoginScreenState extends ConsumerState<FleetLoginScreen> {
  bool _isOwnerMode = true;
  bool _useDriverOtp = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _showLoginDetails = true; // Expanded by default so Machan sees all login details immediately

  final _ownerEmailCtrl = TextEditingController();
  final _ownerPassCtrl = TextEditingController();
  final _driverMobileCtrl = TextEditingController();
  final _driverPinCtrl = TextEditingController();

  Map<String, String>? _lastSession;

  @override
  void initState() {
    super.initState();
    _loadLastSession();
  }

  Future<void> _loadLastSession() async {
    final summary = await SessionPreferences.getLastLoginSummary();
    if (mounted) {
      setState(() => _lastSession = summary);
    }
  }

  @override
  void dispose() {
    _ownerEmailCtrl.dispose();
    _ownerPassCtrl.dispose();
    _driverMobileCtrl.dispose();
    _driverPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleOwnerLogin() async {
    if (_ownerEmailCtrl.text.trim().isEmpty || _ownerPassCtrl.text.isEmpty) {
      _showMsg('Please enter Owner email and password.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await ref.read(authRepositoryProvider).signInOwner(
            email: _ownerEmailCtrl.text,
            password: _ownerPassCtrl.text,
          );
      ref.invalidate(currentFleetUserProvider);
    } catch (e) {
      _showMsg('Owner login failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleDriverPinLogin() async {
    if (_driverMobileCtrl.text.trim().isEmpty || _driverPinCtrl.text.trim().isEmpty) {
      _showMsg('Please enter driver mobile number and PIN.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await ref.read(authRepositoryProvider).signInDriverWithPin(
            mobileNumber: _driverMobileCtrl.text,
            pin: _driverPinCtrl.text,
          );
      ref.invalidate(currentFleetUserProvider);
    } catch (e) {
      _showMsg('Driver login failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleDriverOtpLogin() async {
    final mobile = _driverMobileCtrl.text.trim();
    if (mobile.isEmpty) {
      _showMsg('Enter registered driver mobile number.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await ref.read(authRepositoryProvider).verifyDriverPhoneNumber(
        mobileNumber: mobile,
        verificationCompleted: (PhoneAuthCredential cred) async {
          await ref.read(authRepositoryProvider).signInDriverWithPhoneCredential(
                credential: cred,
                mobileNumber: mobile,
              );
          ref.invalidate(currentFleetUserProvider);
        },
        verificationFailed: (FirebaseAuthException e) {
          if (mounted) {
            setState(() => _isLoading = false);
            _showMsg('OTP verification failed: ${e.message}');
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          if (!mounted) return;
          setState(() => _isLoading = false);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DriverOtpScreen(
                verificationId: verificationId,
                mobileNumber: mobile,
              ),
            ),
          );
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      _showMsg('Failed to send OTP: $e');
    }
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: FleetTheme.redOffline),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FleetTheme.navyDark,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: FleetTheme.greenMoving.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.local_shipping_rounded,
                      color: FleetTheme.greenMoving,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MACHAN FLEET',
                          style: TextStyle(
                            color: FleetTheme.pureWhite,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                        Text(
                          '3-Lorry Tracking, Maintenance & Expenses',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),

              // Role Selector Card
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: FleetTheme.navyMid,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    _roleTab(
                      title: 'Owner / Admin',
                      icon: Icons.admin_panel_settings_rounded,
                      selected: _isOwnerMode,
                      onTap: () => setState(() => _isOwnerMode = true),
                    ),
                    _roleTab(
                      title: 'Driver Login',
                      icon: Icons.badge_rounded,
                      selected: !_isOwnerMode,
                      onTap: () => setState(() => _isOwnerMode = false),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Login Form Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: FleetTheme.pureWhite,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: _isOwnerMode ? _buildOwnerForm() : _buildDriverForm(),
              ),
              const SizedBox(height: 16),

              // Toggle Header for All Login Details
              TextButton.icon(
                onPressed: () =>
                    setState(() => _showLoginDetails = !_showLoginDetails),
                icon: Icon(
                  _showLoginDetails
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: FleetTheme.greenMoving,
                ),
                label: Text(
                  _showLoginDetails
                      ? 'Hide All Login Details'
                      : 'Show All Login Details (Machan & Drivers)',
                  style: const TextStyle(
                    color: FleetTheme.greenMoving,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              if (_showLoginDetails)
                LoginDetailsPanel(
                  lastSession: _lastSession,
                  onFillOwner: (email, pass) {
                    setState(() {
                      _isOwnerMode = true;
                      _ownerEmailCtrl.text = email;
                      _ownerPassCtrl.text = pass;
                    });
                  },
                  onFillDriver: (mobile, pin) {
                    setState(() {
                      _isOwnerMode = false;
                      _useDriverOtp = false;
                      _driverMobileCtrl.text = mobile;
                      _driverPinCtrl.text = pin;
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roleTab({
    required String title,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? FleetTheme.greenMoving : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? FleetTheme.navyDark : Colors.white70,
              ),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: selected ? FleetTheme.navyDark : Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOwnerForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Owner / Admin Sign In',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: FleetTheme.textDark,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Access all 3 lorries, live map, maintenance, expenses & login audit',
          style: TextStyle(fontSize: 12, color: FleetTheme.textMuted),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _ownerEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Owner Email',
            prefixIcon: Icon(Icons.email_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _ownerPassCtrl,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              icon: Icon(
                  _obscurePassword ? Icons.visibility : Icons.visibility_off),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
        ),
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleOwnerLogin,
          child: _isLoading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: FleetTheme.pureWhite),
                )
              : const Text('SIGN IN AS OWNER'),
        ),
      ],
    );
  }

  Widget _buildDriverForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Driver Sign In',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: FleetTheme.textDark,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Sign in with Mobile + PIN or Mobile + Firebase OTP',
          style: TextStyle(fontSize: 12, color: FleetTheme.textMuted),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _driverMobileCtrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Registered Mobile Number',
            hintText: '+919876543201',
            prefixIcon: Icon(Icons.phone_android_rounded),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            ChoiceChip(
              label: const Text('PIN Login'),
              selected: !_useDriverOtp,
              onSelected: (_) => setState(() => _useDriverOtp = false),
              selectedColor: FleetTheme.navyDark,
              labelStyle: TextStyle(
                color: !_useDriverOtp ? FleetTheme.pureWhite : FleetTheme.textDark,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Phone OTP'),
              selected: _useDriverOtp,
              onSelected: (_) => setState(() => _useDriverOtp = true),
              selectedColor: FleetTheme.navyDark,
              labelStyle: TextStyle(
                color: _useDriverOtp ? FleetTheme.pureWhite : FleetTheme.textDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!_useDriverOtp) ...[
          TextField(
            controller: _driverPinCtrl,
            obscureText: _obscurePassword,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Driver 6-Digit PIN',
              prefixIcon: const Icon(Icons.pin_outlined),
              suffixIcon: IconButton(
                icon: Icon(
                    _obscurePassword ? Icons.visibility : Icons.visibility_off),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: _isLoading ? null : _handleDriverPinLogin,
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: FleetTheme.pureWhite),
                  )
                : const Text('SIGN IN WITH PIN'),
          ),
        ] else ...[
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _isLoading ? null : _handleDriverOtpLogin,
            icon: const Icon(Icons.sms_outlined),
            label: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: FleetTheme.pureWhite),
                  )
                : const Text('SEND OTP'),
          ),
        ],
      ],
    );
  }
}
