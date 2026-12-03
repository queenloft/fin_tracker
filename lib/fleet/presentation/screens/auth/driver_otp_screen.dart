import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinput/pinput.dart';
import '../../../app/fleet_theme.dart';
import '../../providers/fleet_providers.dart';

class DriverOtpScreen extends ConsumerStatefulWidget {
  final String verificationId;
  final String mobileNumber;

  const DriverOtpScreen({
    super.key,
    required this.verificationId,
    required this.mobileNumber,
  });

  @override
  ConsumerState<DriverOtpScreen> createState() => _DriverOtpScreenState();
}

class _DriverOtpScreenState extends ConsumerState<DriverOtpScreen> {
  final _otpController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_otpController.text.trim().length < 6) return;
    setState(() => _isLoading = true);
    try {
      final cred = PhoneAuthProvider.credential(
        verificationId: widget.verificationId,
        smsCode: _otpController.text.trim(),
      );
      await ref.read(authRepositoryProvider).signInDriverWithPhoneCredential(
            credential: cred,
            mobileNumber: widget.mobileNumber,
          );
      ref.invalidate(currentFleetUserProvider);
      if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('OTP failed: $e'),
              backgroundColor: FleetTheme.redOffline),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pinTheme = PinTheme(
      width: 48,
      height: 54,
      textStyle: const TextStyle(
          fontSize: 20, fontWeight: FontWeight.bold, color: FleetTheme.textDark),
      decoration: BoxDecoration(
        color: FleetTheme.pureWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FleetTheme.borderSlate),
      ),
    );

    return Scaffold(
      backgroundColor: FleetTheme.navyDark,
      appBar: AppBar(title: const Text('Verify Driver OTP')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.mark_email_read_outlined,
                size: 64, color: FleetTheme.greenMoving),
            const SizedBox(height: 18),
            Text(
              'Enter 6-digit OTP sent to ${widget.mobileNumber}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: FleetTheme.pureWhite, fontSize: 15),
            ),
            const SizedBox(height: 28),
            Pinput(
              length: 6,
              controller: _otpController,
              defaultPinTheme: pinTheme,
              onCompleted: (_) => _verify(),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _verify,
                style: ElevatedButton.styleFrom(
                  backgroundColor: FleetTheme.greenMoving,
                  foregroundColor: FleetTheme.navyDark,
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: FleetTheme.navyDark)
                    : const Text('VERIFY & SIGN IN'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
