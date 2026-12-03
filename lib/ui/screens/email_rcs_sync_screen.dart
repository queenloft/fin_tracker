import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../providers/transaction_provider.dart';
import '../../services/email_sync_service.dart';
import '../../data/models/credit_card_bill_model.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';

class EmailRcsSyncScreen extends StatefulWidget {
  const EmailRcsSyncScreen({super.key});

  @override
  State<EmailRcsSyncScreen> createState() => _EmailRcsSyncScreenState();
}

class _EmailRcsSyncScreenState extends State<EmailRcsSyncScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _appPassController = TextEditingController();
  bool _autoSync = true;
  bool _isConfigured = false;
  bool _isTesting = false;
  bool _obscurePass = true;
  bool _notifListenerEnabled = false;
  DateTime? _lastSync;
  String? _statusMessage;
  bool _statusSuccess = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final settings = await EmailSyncService.getGmailSettings();
    final notifEnabled = await EmailSyncService.isNotificationListenerEnabled();
    if (!mounted) return;
    setState(() {
      _emailController.text = (settings['email'] ?? '').toString();
      _appPassController.text = (settings['appPassword'] ?? '').toString();
      _autoSync = settings['autoSync'] == true;
      _isConfigured = settings['isConfigured'] == true;
      _lastSync = settings['lastSync'] as DateTime?;
      _notifListenerEnabled = notifEnabled;
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _appPassController.dispose();
    super.dispose();
  }

  Future<void> _testAndSaveGmail() async {
    final email = _emailController.text.trim();
    final pass = _appPassController.text.trim();
    if (email.isEmpty || pass.isEmpty) {
      setState(() {
        _statusSuccess = false;
        _statusMessage = 'Please enter both your Gmail address and 16-character App Password.';
      });
      return;
    }

    setState(() {
      _isTesting = true;
      _statusMessage = null;
    });

    final result = await EmailSyncService.testGmailConnection(
      email: email,
      appPassword: pass,
    );

    if (!mounted) return;
    final success = result['success'] == true;
    if (success) {
      await EmailSyncService.saveGmailCredentials(
        email: email,
        appPassword: pass,
        autoSync: _autoSync,
      );
      await _loadSettings();
    }

    setState(() {
      _isTesting = false;
      _statusSuccess = success;
      _statusMessage = (result['message'] ?? '').toString();
    });
  }

  Future<void> _runManualSync(TransactionProvider provider) async {
    final stats = await provider.syncFromGmailAndRcs(manualTrigger: true);
    await _loadSettings();
    if (!mounted) return;
    final txCount = stats['transactions'] ?? 0;
    final billsCount = stats['bills'] ?? 0;
    final smartCount = stats['smartSms'] ?? 0;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Synced! Imported $txCount missing transactions, $billsCount Credit Card bills & $smartCount useful alerts.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<TransactionProvider>();
    final bills = provider.creditCardBills;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Gmail, RCS & Card Reminders',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Sync Gmail & RCS Now',
            icon: provider.isEmailSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
            onPressed: provider.isEmailSyncing
                ? null
                : () => _runManualSync(provider),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Live RCS & Gmail Notification Capture Card
          _buildNotificationBridgeCard(isDark),
          const SizedBox(height: 16),

          // 2. Connect Gmail (IMAP Fallback for Missing SMS Transactions)
          _buildGmailConnectCard(provider, isDark),
          const SizedBox(height: 16),

          // 3. Credit Card Bills & Due Reminders Section
          _buildCreditCardRemindersSection(context, provider, bills, isDark),
        ],
      ),
    );
  }

  Widget _buildNotificationBridgeCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161925) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (_notifListenerEnabled ? AppColors.incomeGreen : Colors.orange)
              .withOpacity(0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_notifListenerEnabled ? AppColors.incomeGreen : Colors.orange)
                      .withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.chat_bubble_outline_rounded,
                  color: _notifListenerEnabled ? AppColors.incomeGreen : Colors.orange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Live RCS & Gmail Alert Capture',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    Text(
                      _notifListenerEnabled
                          ? 'Active • Capturing formatted RCS credit alerts & Gmail notifications automatically'
                          : 'Recommended • Captures rich RCS credit cards & Gmail bank alerts in real time',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await EmailSyncService.openNotificationListenerSettings();
                    await Future.delayed(const Duration(seconds: 2));
                    await _loadSettings();
                  },
                  icon: Icon(
                    _notifListenerEnabled
                        ? Icons.check_circle_rounded
                        : Icons.settings_backup_restore_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _notifListenerEnabled
                        ? 'Notification Access Enabled'
                        : 'Enable RCS & Gmail Notification Access',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Refresh Status',
                onPressed: _loadSettings,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGmailConnectCard(TransactionProvider provider, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161925) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.primaryPurple.withOpacity(0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.mail_rounded, color: Colors.redAccent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Gmail Transaction Fallback Sync',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ),
                        if (_isConfigured)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.incomeGreen.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Connected',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.incomeGreen,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'If any bank/UPI transaction SMS is missed, Expensify checks your Gmail and imports missing transactions & Credit Card statements.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Gmail Address',
              hintText: 'yourname@gmail.com',
              prefixIcon: const Icon(Icons.alternate_email_rounded, size: 19),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _appPassController,
            obscureText: _obscurePass,
            decoration: InputDecoration(
              labelText: 'Google 16-Digit App Password',
              hintText: 'xxxx xxxx xxxx xxxx',
              prefixIcon: const Icon(Icons.key_rounded, size: 19),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePass ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                  size: 19,
                ),
                onPressed: () => setState(() => _obscurePass = !_obscurePass),
              ),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tip: Create an App Password in Google Account → Security → 2-Step Verification → App passwords.',
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Auto-check Gmail when syncing SMS',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: _lastSync != null
                ? Text(
                    'Last synced: ${DateFormat('dd MMM, hh:mm a').format(_lastSync!)}',
                    style: const TextStyle(fontSize: 11.5),
                  )
                : null,
            value: _autoSync,
            onChanged: (v) async {
              setState(() => _autoSync = v);
              await EmailSyncService.setAutoSync(v);
            },
          ),
          if (_statusMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: (_statusSuccess ? AppColors.incomeGreen : AppColors.expenseRed)
                    .withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _statusSuccess ? AppColors.incomeGreen : AppColors.expenseRed,
                ),
              ),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryPurple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isTesting ? null : _testAndSaveGmail,
                  icon: _isTesting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.verified_rounded, size: 18),
                  label: Text(_isConfigured ? 'Update & Verify' : 'Connect Gmail'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: provider.isEmailSyncing
                      ? null
                      : () => _runManualSync(provider),
                  icon: const Icon(Icons.cloud_download_rounded, size: 18),
                  label: const Text('Sync Now'),
                ),
              ),
            ],
          ),
          if (_isConfigured)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () async {
                  await EmailSyncService.disconnectGmail();
                  await _loadSettings();
                },
                child: const Text(
                  'Disconnect Gmail',
                  style: TextStyle(color: AppColors.expenseRed, fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCreditCardRemindersSection(
    BuildContext context,
    TransactionProvider provider,
    List<CreditCardBillModel> bills,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161925) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFEC4899).withOpacity(0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEC4899).withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.credit_card_rounded,
                  color: Color(0xFFEC4899),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Credit Card Bill Reminders',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    Text(
                      'Auto-detected from SMS, RCS & Gmail statements + custom reminders',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Add Custom Card Reminder',
                onPressed: () => _showAddCreditCardBillDialog(context, provider),
                icon: const Icon(Icons.add_circle_rounded, color: Color(0xFFEC4899)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (bills.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Column(
                  children: [
                    const Text(
                      'No Credit Card bills detected yet.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Bills from SMS, RCS & Gmail appear here automatically, or tap + to add a card reminder.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            ...bills.map((bill) => _buildBillTile(context, provider, bill, isDark)),
        ],
      ),
    );
  }

  Widget _buildBillTile(
    BuildContext context,
    TransactionProvider provider,
    CreditCardBillModel bill,
    bool isDark,
  ) {
    final days = bill.daysUntilDue;
    Color badgeColor;
    String statusText;
    if (bill.isPaid) {
      badgeColor = AppColors.incomeGreen;
      statusText = 'PAID';
    } else if (days < 0) {
      badgeColor = AppColors.expenseRed;
      statusText = 'Overdue by ${days.abs()}d';
    } else if (days == 0) {
      badgeColor = AppColors.expenseRed;
      statusText = 'Due TODAY';
    } else if (days <= 5) {
      badgeColor = Colors.orange;
      statusText = 'Due in ${days}d';
    } else {
      badgeColor = AppColors.primaryPurple;
      statusText = 'Due ${DateFormat('dd MMM').format(bill.dueDate)}';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: badgeColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${bill.bankName} (..${bill.cardLast4})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Total Due: ${CurrencyFormatter.format(bill.totalAmountDue)}'
                  '${bill.minAmountDue != null ? " • Min: ${CurrencyFormatter.format(bill.minAmountDue!)}" : ""}'
                  ' • Due: ${DateFormat('dd MMM yyyy').format(bill.dueDate)} (${bill.source})',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
          Checkbox(
            value: bill.isPaid,
            activeColor: AppColors.incomeGreen,
            onChanged: (v) =>
                provider.markCreditCardBillPaid(bill.id, isPaid: v ?? false),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            onPressed: () => provider.removeCreditCardBill(bill.id),
          ),
        ],
      ),
    );
  }

  void _showAddCreditCardBillDialog(
    BuildContext context,
    TransactionProvider provider,
  ) {
    final bankCtrl = TextEditingController();
    final last4Ctrl = TextEditingController();
    final amountCtrl = TextEditingController();
    DateTime selectedDue = DateTime.now().add(const Duration(days: 7));

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Add Credit Card Reminder'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: bankCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Bank / Card Name (e.g. HDFC, SBI, ICICI)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: last4Ctrl,
                      maxLength: 4,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Card Last 4 Digits',
                      ),
                    ),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Total Amount Due (₹)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Due Date: ${DateFormat('dd MMM yyyy').format(selectedDue)}',
                      ),
                      trailing: const Icon(Icons.calendar_today_rounded, size: 18),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDue,
                          firstDate: DateTime.now().subtract(const Duration(days: 30)),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedDue = picked);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                    if (amt <= 0) return;
                    final bill = CreditCardBillModel(
                      id: const Uuid().v4(),
                      bankName: bankCtrl.text.trim().isEmpty
                          ? 'Credit Card'
                          : bankCtrl.text.trim(),
                      cardLast4: last4Ctrl.text.trim().isEmpty
                          ? 'Card'
                          : last4Ctrl.text.trim(),
                      totalAmountDue: amt,
                      dueDate: selectedDue,
                      detectedAt: DateTime.now(),
                      source: 'Manual',
                    );
                    provider.addCustomCreditCardReminder(bill);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Save Reminder'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
