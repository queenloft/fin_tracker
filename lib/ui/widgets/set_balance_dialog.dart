import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/settings_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../services/parser_service.dart';

class SetBalanceDialog extends StatefulWidget {
  const SetBalanceDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (ctx) => const SetBalanceDialog(),
    );
  }

  @override
  State<SetBalanceDialog> createState() => _SetBalanceDialogState();
}

class _SetBalanceDialogState extends State<SetBalanceDialog> {
  final TextEditingController _customController = TextEditingController();
  
  // Scanned options from bank SMS
  List<Map<String, dynamic>> _detectedBankBalances = [];
  bool _isScanning = true;

  @override
  void initState() {
    super.initState();
    _scanBankBalances();
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _scanBankBalances() {
    final txProvider = context.read<TransactionProvider>();
    final settings = context.read<SettingsProvider>();

    if (settings.manualCurrentBalance != null) {
      _customController.text = settings.manualCurrentBalance!.toStringAsFixed(0);
    }

    final found = <String, Map<String, dynamic>>{};

    // Scan through all transactions' raw SMS for bank balances
    for (final tx in txProvider.allTransactions) {
      final bal = ParserService.extractAvailableBalance(tx.rawSms);
      if (bal != null && bal > 0) {
        final bank = tx.bankName.isNotEmpty && tx.bankName != 'Unknown' ? tx.bankName : 'Bank Account';
        if (!found.containsKey(bank)) {
          found[bank] = {
            'bank': bank,
            'balance': bal,
            'date': tx.dateTime,
            'sms': tx.rawSms,
          };
        }
      }
    }

    setState(() {
      _detectedBankBalances = found.values.toList();
      _isScanning = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = context.watch<SettingsProvider>();

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF131B2E) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(
          color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
        ),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Text(
            'Set Current Balance',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Feed your real-time bank balance or select one auto-detected from your bank SMS. Future SMS transactions will dynamically calculate from this point.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 18),

            // Section 1: Detected Bank Balances from SMS
            Text(
              'DETECTED FROM BANK SMS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 8),

            if (_isScanning)
              const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
            else if (_detectedBankBalances.isEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF080C14) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 16, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'No balance SMS detected yet. You can enter your balance manually below.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              ..._detectedBankBalances.map((item) {
                final bank = item['bank'] as String;
                final bal = item['balance'] as double;
                final isCurrent = settings.manualCurrentBalance != null &&
                    (settings.manualCurrentBalance! - bal).abs() < 1.0;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () {
                      _customController.text = bal.toStringAsFixed(0);
                      settings.setManualCurrentBalance(bal);
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Current balance updated from $bank: ₹${CurrencyFormatter.format(bal)}'),
                          backgroundColor: const Color(0xFF10B981),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? const Color(0xFF10B981).withOpacity(0.15)
                            : (isDark ? const Color(0xFF080C14) : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isCurrent
                              ? const Color(0xFF10B981)
                              : (isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0)),
                          width: isCurrent ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6366F1).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.account_balance_rounded, color: AppTheme.primaryColor, size: 18),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  bank,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  'Tap to use this balance',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            CurrencyFormatter.format(bal),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),

            const SizedBox(height: 16),

            // Section 2: Custom / Manual Balance Input
            Text(
              'OR ENTER CUSTOM AMOUNT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF080C14) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
                ),
              ),
              child: TextField(
                controller: _customController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  prefixText: '₹ ',
                  prefixStyle: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  hintText: 'e.g. 50000',
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (settings.manualCurrentBalance != null)
          TextButton(
            onPressed: () {
              settings.setManualCurrentBalance(null);
              Navigator.pop(context);
            },
            child: const Text('Reset', style: TextStyle(color: Colors.red)),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            final val = double.tryParse(_customController.text.trim());
            if (val != null) {
              settings.setManualCurrentBalance(val);
            }
            Navigator.pop(context);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: const Text('Save Balance'),
        ),
      ],
    );
  }
}
