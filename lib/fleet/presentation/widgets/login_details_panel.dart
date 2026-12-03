import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app/fleet_theme.dart';
import '../../core/config/fleet_config.dart';

/// Displays complete Owner ("Machan") and Driver login details, Firebase info,
/// and last saved session details directly on the Login Screen.
class LoginDetailsPanel extends StatelessWidget {
  final Map<String, String>? lastSession;
  final void Function(String email, String password) onFillOwner;
  final void Function(String mobile, String pin) onFillDriver;

  const LoginDetailsPanel({
    super.key,
    this.lastSession,
    required this.onFillOwner,
    required this.onFillDriver,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: FleetTheme.navyMid,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded,
                  color: FleetTheme.greenMoving, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Machan All Login Details',
                  style: TextStyle(
                    color: FleetTheme.pureWhite,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: FleetTheme.greenMoving.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Firebase Auth',
                  style: TextStyle(
                    color: FleetTheme.greenMoving,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Project: goldscheme-b4f0e • Mobile-Only Fleet Auth (No Web Login)',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11),
          ),
          if (lastSession != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: FleetTheme.greenMoving.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'LAST DEVICE SESSION',
                    style: TextStyle(
                      color: FleetTheme.greenMoving,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${lastSession!['name']} (${lastSession!['role']?.toUpperCase()}) • ${lastSession!['identifier']}',
                    style: const TextStyle(
                      color: FleetTheme.pureWhite,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Method: ${lastSession!['authMethod']}'
                    '${(lastSession!['vehicleRegNo'] ?? '').isNotEmpty ? ' • Lorry: ${lastSession!['vehicleRegNo']}' : ''}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          _sectionLabel('OWNER / ADMIN LOGIN (MACHAN)'),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: FleetTheme.navyDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _credRow(context, 'Name', FleetConfig.defaultOwnerName),
                _credRow(context, 'Email', FleetConfig.defaultOwnerEmail, copyable: true),
                _credRow(context, 'Password', FleetConfig.defaultOwnerPass, copyable: true),
                _credRow(context, 'Mobile', FleetConfig.defaultOwnerMobile),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => onFillOwner(
                      FleetConfig.defaultOwnerEmail,
                      FleetConfig.defaultOwnerPass,
                    ),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Use Owner Login Details'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FleetTheme.greenMoving,
                      foregroundColor: FleetTheme.navyDark,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel('3 DRIVER LOGINS (MOBILE + PIN OR PHONE OTP)'),
          const SizedBox(height: 6),
          ...FleetConfig.seedDrivers.map((d) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: FleetTheme.navyDark,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${d.name} • ${d.vehicleRegNo}',
                            style: const TextStyle(
                              color: FleetTheme.pureWhite,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => onFillDriver(d.mobile, d.pin),
                          style: TextButton.styleFrom(
                            foregroundColor: FleetTheme.greenMoving,
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Fill Login'),
                        ),
                      ],
                    ),
                    _credRow(context, 'Lorry', d.vehicleModel),
                    _credRow(context, 'Mobile', d.mobile, copyable: true),
                    _credRow(context, 'PIN', d.pin, copyable: true),
                    _credRow(context, 'License', d.licenseNo),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.75),
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }

  Widget _credRow(BuildContext context, String label, String value,
      {bool copyable = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 68,
            child: Text(
              '$label:',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                color: FleetTheme.pureWhite,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (copyable)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Copied $label'),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.copy, size: 14, color: FleetTheme.greenMoving),
              ),
            ),
        ],
      ),
    );
  }
}
