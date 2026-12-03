import '../../providers/settings_provider.dart';
import '../../data/models/transaction_model.dart';
import '../../data/models/smart_sms_model.dart';
import '../../data/models/credit_card_bill_model.dart';
import '../../core/constants/app_constants.dart';
import '../widgets/voice_assistant_modal.dart';
import '../widgets/set_balance_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../providers/transaction_provider.dart';
import '../../providers/analytics_provider.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/transaction_card.dart';
import '../widgets/ios18_floating_tab_bar.dart';
import 'analytics_screen.dart';
import 'transactions_screen.dart';
import 'ai_waste_screen.dart';
import 'settings_screen.dart';
import 'import_sms_screen.dart';
import 'smart_sms_screen.dart';
import 'email_rcs_sync_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const MethodChannel _actionChannel = MethodChannel('com.expensify.assistant/actions');
  int _selectedIndex = 0;
  final List<int> _navigationHistory = [0]; // tracks tab navigation for hardware Back button
  TransactionProvider? _transactionProvider;

  @override
  void initState() {
    super.initState();
    _initGeminiActionChannel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _transactionProvider = context.read<TransactionProvider>();
      _transactionProvider?.addListener(_onTransactionUpdate);
      _refreshData();
      _checkInitialGeminiAction();
    });
  }

  void _initGeminiActionChannel() {
    _actionChannel.setMethodCallHandler((call) async {
      if (call.method == 'onActionReceived') {
        final data = Map<String, dynamic>.from(call.arguments as Map);
        _handleIncomingAction(data);
      }
    });
  }

  Future<void> _checkInitialGeminiAction() async {
    try {
      final res = await _actionChannel.invokeMethod<Map>('getInitialAction');
      if (res != null) {
        final data = Map<String, dynamic>.from(res);
        _handleIncomingAction(data);
      }
    } catch (e) {
      debugPrint('Gemini initial action error: $e');
    }
  }

  void _handleIncomingAction(Map<String, dynamic> data) {
    final action = data['action'] as String?;
    if (action == null) return;

    if (action == 'voice_assistant') {
      VoiceAssistantModal.show(context, onNavigateTab: (idx) => _navigateToTab(idx));
    } else if (action == 'add_spend' || action == 'add_cash') {
      final amtStr = data['amount'] as String?;
      final note = data['note'] as String? ?? 'Cash Expense';
      final amt = double.tryParse(amtStr ?? '') ?? 0.0;
      _showQuickCashDialog(initialAmount: amt > 0 ? amt : null, initialNote: note);
    }
  }

  void _showQuickCashDialog({double? initialAmount, String? initialNote}) {
    final amtController = TextEditingController(text: initialAmount != null ? initialAmount.toStringAsFixed(0) : '');
    final noteController = TextEditingController(text: initialNote ?? '');
    String selectedCategory = AppConstants.categoryOther;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF131B2E) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.add_circle_outline_rounded, color: Color(0xFF10B981)),
              SizedBox(width: 8),
              Text('Quick Cash Spend', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                autofocus: true,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                decoration: const InputDecoration(
                  prefixText: '₹ ',
                  labelText: 'Amount',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(
                  labelText: 'Description / Payee (e.g. Tea, Fuel)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedCategory,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
                items: AppConstants.allCategories.map((c) {
                  return DropdownMenuItem(value: c, child: Text(c));
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setDialogState(() => selectedCategory = val);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () async {
                final amt = double.tryParse(amtController.text.trim()) ?? 0.0;
                final desc = noteController.text.trim().isNotEmpty ? noteController.text.trim() : 'Cash Spend';
                if (amt > 0) {
                  final tp = context.read<TransactionProvider>();
                  final sp = context.read<SettingsProvider>();
                  await tp.addManualTransaction(TransactionModel(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    dateTime: DateTime.now(),
                    amount: amt,
                    isCredit: false,
                    category: selectedCategory,
                    description: 'Cash: $desc',
                    bankName: 'Cash Wallet',
                    rawSms: 'Manual Cash Spend: Spent Rs.$amt on $desc',
                  ));
                  if (sp.manualCurrentBalance != null) {
                    await sp.setManualCurrentBalance(sp.manualCurrentBalance! - amt);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Recorded cash spend of ₹$amt for $desc')),
                    );
                  }
                }
              },
              child: const Text('Save Spend', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showSetBudgetDialog(SettingsProvider settingsProvider) {
    final current = settingsProvider.monthlyBudget;
    final controller = TextEditingController(
      text: current != null && current > 0 ? current.toStringAsFixed(0) : '',
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF131B2E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.track_changes_rounded, color: AppTheme.primaryColor),
            SizedBox(width: 8),
            Text('Monthly Spend Budget', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Set your target monthly spending limit to track daily safe-to-spend and burn rate.',
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: false),
              autofocus: true,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              decoration: const InputDecoration(
                prefixText: '₹ ',
                labelText: 'Monthly Limit (e.g. 30000)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          if (current != null && current > 0)
            TextButton(
              onPressed: () async {
                await settingsProvider.setMonthlyBudget(null);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Remove Limit', style: TextStyle(color: Color(0xFFEF4444))),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              final val = double.tryParse(controller.text.trim());
              if (val != null && val > 0) {
                await settingsProvider.setMonthlyBudget(val);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Budget', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _transactionProvider?.removeListener(_onTransactionUpdate);
    super.dispose();
  }

  void _onTransactionUpdate() {
    if (mounted) {
      _refreshData();
    }
  }

  void _refreshData() {
    if (!mounted) return;
    
    final transactionProvider = context.read<TransactionProvider>();
    final analyticsProvider = context.read<AnalyticsProvider>();

    final dateRange = transactionProvider.getCurrentDateRange();
    final startDate = dateRange['start'];
    final endDate = dateRange['end'];

    var rangeTransactions = startDate != null && endDate != null
        ? transactionProvider.allTransactions.where((t) {
            return t.dateTime.isAfter(startDate.subtract(const Duration(seconds: 1))) && 
                   t.dateTime.isBefore(endDate.add(const Duration(seconds: 1)));
          }).toList()
        : transactionProvider.allTransactions;

    if (transactionProvider.selectedYear != null) {
      rangeTransactions = rangeTransactions
          .where((t) => t.dateTime.year == transactionProvider.selectedYear)
          .toList();
    }

    analyticsProvider.updateAnalytics(rangeTransactions);

    if (startDate != null && endDate != null) {
      final previousTransactions = AnalyticsProvider.getPreviousPeriodTransactions(
        transactionProvider.allTransactions,
        startDate,
        endDate,
      );

      analyticsProvider.updateWithComparison(
        rangeTransactions,
        previousTransactions,
      );
    }

    analyticsProvider.updateMonthlyTrend(
      transactionProvider.allTransactions,
      null,
    );
  }

  void _applyTabDefaults(int index) {
    final tp = context.read<TransactionProvider>();
    if (index == 0) {
      tp.drillDownAll();
    }
    _refreshData();
  }

  void _navigateToTab(int index) {
    if (_selectedIndex == index) return;
    setState(() {
      _selectedIndex = index;
      _navigationHistory.add(index);
    });
    _applyTabDefaults(index);
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      _buildDashboardContent(),
      AnalyticsScreen(
        onNavigateTab: (index) => _navigateToTab(index),
      ),
      const TransactionsScreen(),
      AiWasteScreen(
        onNavigateTab: (index) => _navigateToTab(index),
      ),
      const SettingsScreen(),
    ];

    // PopScope intercepts Android Back button so app doesn't immediately close
    return PopScope(
      canPop: _selectedIndex == 0 && _navigationHistory.length <= 1,
      onPopInvoked: (didPop) {
        if (didPop) return;

        // If currently on any subtab (e.g. Activity, Analytics, Waste, Settings), pop back to Dashboard
        if (_navigationHistory.length > 1) {
          setState(() {
            _navigationHistory.removeLast();
            _selectedIndex = _navigationHistory.last;
          });
          _applyTabDefaults(_selectedIndex);
        } else if (_selectedIndex != 0) {
          setState(() {
            _selectedIndex = 0;
            _navigationHistory.clear();
            _navigationHistory.add(0);
          });
          _applyTabDefaults(0);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: screens[_selectedIndex],
        bottomNavigationBar: Ios18FloatingTabBar(
          selectedIndex: _selectedIndex,
          onTabSelected: (index) => _navigateToTab(index),
        ),
      ),
    );
  }

  Widget _buildDashboardContent() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    return Consumer3<TransactionProvider, AnalyticsProvider, SettingsProvider>(
      builder: (context, transactionProvider, analyticsProvider, settingsProvider, child) {
        if (transactionProvider.isLoading && transactionProvider.allTransactions.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        return RefreshIndicator(
          onRefresh: () async {
            await transactionProvider.syncFromSMS();
            if (mounted) _refreshData();
          },
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // iOS 18 Styled App Bar
              SliverAppBar(
                floating: true,
                backgroundColor: bg.withOpacity(0.9),
                elevation: 0,
                title: Row(
                  children: [
                    Text(
                      'Expensify',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                        letterSpacing: -0.6,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'AI',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primaryColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                actions: [
                  // Voice Assistant Launcher Mic
                  IconButton(
                    icon: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF6366F1).withOpacity(0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.mic_rounded, size: 18, color: Colors.white),
                    ),
                    tooltip: 'AI Voice Assistant',
                    onPressed: () => VoiceAssistantModal.show(context, onNavigateTab: (idx) => _navigateToTab(idx)),
                  ),

                  // Quick Add Cash / Paste SMS Menu
                  PopupMenuButton<String>(
                    tooltip: 'Quick Add or Paste SMS',
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    icon: Icon(
                      Icons.add_circle_outline_rounded,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                    ),
                    onSelected: (val) {
                      if (val == 'cash') {
                        _showQuickCashDialog();
                      } else if (val == 'paste_sms') {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ImportSmsScreen()),
                        );
                      } else if (val == 'budget') {
                        _showSetBudgetDialog(settingsProvider);
                      } else if (val == 'gmail_rcs') {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const EmailRcsSyncScreen()),
                        );
                      } else if (val == 'smart_sms') {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const SmartSmsScreen()),
                        );
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'cash',
                        child: Row(
                          children: [
                            Icon(Icons.payments_outlined, size: 18, color: Color(0xFF10B981)),
                            SizedBox(width: 10),
                            Text('Add Cash Spend'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'paste_sms',
                        child: Row(
                          children: [
                            Icon(Icons.sms_outlined, size: 18, color: AppTheme.primaryColor),
                            SizedBox(width: 10),
                            Text('Paste & Parse Bank SMS'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'gmail_rcs',
                        child: Row(
                          children: [
                            Icon(Icons.mark_email_read_rounded, size: 18, color: Color(0xFFEC4899)),
                            SizedBox(width: 10),
                            Text('Gmail, RCS & Card Reminders'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'smart_sms',
                        child: Row(
                          children: [
                            Icon(Icons.fact_check_rounded, size: 18, color: Color(0xFF6366F1)),
                            SizedBox(width: 10),
                            Text('Loan Enquiries & Useful SMS'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'budget',
                        child: Row(
                          children: [
                            Icon(Icons.track_changes_rounded, size: 18, color: Color(0xFFF59E0B)),
                            SizedBox(width: 10),
                            Text('Set Monthly Budget'),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // Year Filter Dropdown Pill
                  PopupMenuButton<int?>(
                    initialValue: transactionProvider.selectedYear,
                    tooltip: 'Filter by Year',
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: transactionProvider.selectedYear != null
                              ? AppTheme.primaryColor
                              : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 13,
                            color: transactionProvider.selectedYear != null
                                ? AppTheme.primaryColor
                                : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            transactionProvider.selectedYear != null
                                ? '${transactionProvider.selectedYear}'
                                : 'All Years',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: transactionProvider.selectedYear != null
                                  ? AppTheme.primaryColor
                                  : (isDark ? Colors.white : const Color(0xFF0F172A)),
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down, size: 16),
                        ],
                      ),
                    ),
                    onSelected: (year) {
                      transactionProvider.setYearFilter(year);
                      _refreshData();
                    },
                    itemBuilder: (context) {
                      return [
                        const PopupMenuItem<int?>(
                          value: null,
                          child: Text('All Years'),
                        ),
                        ...transactionProvider.availableYears.map((y) {
                          return PopupMenuItem<int?>(
                            value: y,
                            child: Text('$y'),
                          );
                        }),
                      ];
                    },
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.sync_rounded,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                    ),
                    tooltip: 'Sync SMS',
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Analyzing new SMS with Gemini AI...'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                      await transactionProvider.syncFromSMS();
                      if (mounted) _refreshData();
                    },
                  ),
                  const SizedBox(width: 4),
                ],
              ),

              // AI Batch Sync Progress Bar
              if (transactionProvider.isSyncing)
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withOpacity(isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.primaryColor.withOpacity(0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'AI Validating & Categorizing SMS...',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              transactionProvider.syncTotalCount > 0
                                  ? '${transactionProvider.syncProcessedCount}/${transactionProvider.syncTotalCount}'
                                  : 'Scanning...',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                          ],
                        ),
                        if (transactionProvider.syncTotalCount > 0) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (transactionProvider.syncProcessedCount / transactionProvider.syncTotalCount).clamp(0.0, 1.0),
                              minHeight: 6,
                              backgroundColor: isDark ? const Color(0xFF080C14) : Colors.white,
                              valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primaryColor),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

              // Date Range Chips
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        _buildFilterChip(
                          context,
                          label: 'Today',
                          isSelected: transactionProvider.dateRangeType == DateRangeType.today,
                          onTap: () {
                            transactionProvider.setDateRange(DateRangeType.today);
                            _refreshData();
                          },
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          context,
                          label: 'This Week',
                          isSelected: transactionProvider.dateRangeType == DateRangeType.week,
                          onTap: () {
                            transactionProvider.setDateRange(DateRangeType.week);
                            _refreshData();
                          },
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          context,
                          label: 'This Month',
                          isSelected: transactionProvider.dateRangeType == DateRangeType.month,
                          onTap: () {
                            transactionProvider.setDateRange(DateRangeType.month);
                            _refreshData();
                          },
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          context,
                          label: '6 Months',
                          isSelected: transactionProvider.dateRangeType == DateRangeType.sixMonths,
                          onTap: () {
                            transactionProvider.setDateRange(DateRangeType.sixMonths);
                            _refreshData();
                          },
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          context,
                          label: 'This Year',
                          isSelected: transactionProvider.dateRangeType == DateRangeType.year,
                          onTap: () {
                            transactionProvider.setDateRange(DateRangeType.year);
                            _refreshData();
                          },
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          context,
                          label: 'All Time',
                          isSelected: transactionProvider.dateRangeType == DateRangeType.all,
                          onTap: () {
                            transactionProvider.setDateRange(DateRangeType.all);
                            _refreshData();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Hero Balance Card (iOS 18 Glass Card)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: _buildHeroBalanceCard(
                    context,
                    analyticsProvider,
                    transactionProvider,
                    isDark,
                  ),
                ),
              ),

              // Bank-Wise Spends & Account Balances Strip
              SliverToBoxAdapter(
                child: _buildMultiBankBalancesStrip(
                  context,
                  transactionProvider,
                  analyticsProvider,
                  isDark,
                ),
              ),

              // Monthly Budget & Daily Safe-to-Spend / Burn Rate Card
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: _buildBudgetAndBurnRateCard(
                    context,
                    transactionProvider,
                    settingsProvider,
                    isDark,
                  ),
                ),
              ),

              // AI Waste of Money Alert Banner
              if (analyticsProvider.uselessSpends > 0)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: _buildWasteBanner(context, analyticsProvider, isDark),
                  ),
                ),

              // Unified Credit Charges, AutoPay & Subscriptions Strip
              if (transactionProvider.allCreditAutoPaySubTransactions.isNotEmpty ||
                  analyticsProvider.recurringCommitments.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: _buildRecurringCommitmentsStrip(
                      context,
                      analyticsProvider,
                      transactionProvider,
                      isDark,
                    ),
                  ),
                ),

              // Top 3 Apps Quick Strip
              if (analyticsProvider.topApps.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: _buildAppQuickStrip(context, analyticsProvider, transactionProvider, isDark),
                  ),
                ),

              // Category-Wise Spends Quick Strip
              if (analyticsProvider.categoryBreakdown.isNotEmpty ||
                  transactionProvider.allCreditAutoPaySubTransactions.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: _buildCategoryQuickStrip(context, analyticsProvider, transactionProvider, isDark),
                  ),
                ),

              // Credit Card Due Reminders & Gmail / RCS Sync Banner
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: _buildCreditCardAndGmailBanner(
                    context,
                    transactionProvider,
                    isDark,
                  ),
                ),
              ),

              // Loan Enquiries Section (Synced with Home Time Filter)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: _buildLoanEnquiriesSection(
                    context,
                    transactionProvider,
                    isDark,
                  ),
                ),
              ),

              // Categorized Useful SMS Hub Section (Synced with Home Time Filter)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: _buildUsefulSmartSmsSection(
                    context,
                    transactionProvider,
                    isDark,
                  ),
                ),
              ),

              // Recent Transactions Header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Recent Activity',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          transactionProvider.drillDownAll();
                          _navigateToTab(2); // Jump to activity/transactions
                        },
                        child: const Text(
                          'See All',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Recent Transactions List
              if (transactionProvider.filteredTransactions.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 48,
                            color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No transactions found for this period',
                            style: TextStyle(
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final tx = transactionProvider.filteredTransactions.take(8).toList()[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TransactionCard(
                            transaction: tx,
                          ),
                        );
                      },
                      childCount: transactionProvider.filteredTransactions.take(8).length,
                    ),
                  ),
                ),

              // Floating action bar cushion
              const SliverToBoxAdapter(
                child: SizedBox(height: 110),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(
    BuildContext context, {
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor
              : (isDark ? const Color(0xFF1E293B) : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? AppTheme.primaryColor
                : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? Colors.white
                : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroBalanceCard(
    BuildContext context,
    AnalyticsProvider provider,
    TransactionProvider transactionProvider,
    bool isDark,
  ) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  const Color(0xFF1E1B4B),
                  const Color(0xFF0F172A),
                ]
              : [
                  const Color(0xFF4F46E5),
                  const Color(0xFF7C3AED),
                ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withOpacity(isDark ? 0.3 : 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
            spreadRadius: -4,
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              transactionProvider.drillDownAll();
              _navigateToTab(2);
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      'NET SPENDABLE / NET FLOW',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                        color: Colors.white.withOpacity(0.8),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.open_in_new_rounded,
                      size: 12,
                      color: Colors.white.withOpacity(0.75),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.receipt_long_rounded, size: 12, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'View All Txns',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Consumer<SettingsProvider>(
            builder: (context, settings, _) {
              final bal = settings.manualCurrentBalance ?? provider.balance;
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        transactionProvider.drillDownAll();
                        _navigateToTab(2);
                      },
                      child: Text(
                        CurrencyFormatter.format(bal),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1.2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => SetBalanceDialog.show(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white.withOpacity(0.25)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.account_balance_wallet_rounded, size: 12, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            'Set Bank Bal',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    transactionProvider.drillDownByType(true);
                    _navigateToTab(2);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withOpacity(0.3),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.arrow_downward_rounded,
                            size: 14,
                            color: Color(0xFF6EE7B7),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Income',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white.withOpacity(0.75),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                CurrencyFormatter.format(provider.totalIncome),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    transactionProvider.drillDownByType(false);
                    _navigateToTab(2);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withOpacity(0.3),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.arrow_upward_rounded,
                            size: 14,
                            color: Color(0xFFFCA5A5),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Net Spent',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.white.withOpacity(0.75),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                CurrencyFormatter.format(provider.totalExpense),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBudgetAndBurnRateCard(
    BuildContext context,
    TransactionProvider transactionProvider,
    SettingsProvider settingsProvider,
    bool isDark,
  ) {
    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysElapsed = now.day.clamp(1, daysInMonth);
    final daysRemaining = (daysInMonth - now.day + 1).clamp(1, daysInMonth);

    final monthSpend = transactionProvider.currentMonthExpense;
    final todaySpend = transactionProvider.todayExpense;
    final budget = settingsProvider.monthlyBudget;
    final dailyBurnRate = monthSpend / daysElapsed;
    final projectedMonthSpend = dailyBurnRate * daysInMonth;

    if (budget == null || budget <= 0) {
      return Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131B2E) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.speed_rounded,
                color: AppTheme.primaryColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'This Month Burn Rate: ${CurrencyFormatter.format(dailyBurnRate)}/day',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Today: ${CurrencyFormatter.format(todaySpend)}  •  Est. Month: ${CurrencyFormatter.format(projectedMonthSpend)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _showSetBudgetDialog(settingsProvider),
              style: TextButton.styleFrom(
                backgroundColor: AppTheme.primaryColor.withOpacity(0.12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text(
                'Set Budget',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final ratio = (monthSpend / budget).clamp(0.0, 1.5);
    final isOverBudget = monthSpend > budget;
    final remaining = (budget - monthSpend).clamp(0.0, double.infinity);
    final safePerDay = remaining / daysRemaining;
    final statusColor = isOverBudget
        ? const Color(0xFFEF4444)
        : (ratio > 0.8 ? const Color(0xFFF59E0B) : const Color(0xFF10B981));

    return GestureDetector(
      onTap: () => _showSetBudgetDialog(settingsProvider),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131B2E) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: statusColor.withOpacity(0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.track_changes_rounded, size: 16, color: statusColor),
                    const SizedBox(width: 6),
                    Text(
                      'Monthly Budget Tracker',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                Text(
                  '${(monthSpend / budget * 100).toStringAsFixed(0)}% used',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${CurrencyFormatter.format(monthSpend)} / ${CurrencyFormatter.format(budget)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                  ),
                ),
                Text(
                  isOverBudget
                      ? 'Exceeded by ${CurrencyFormatter.format(monthSpend - budget)}'
                      : 'Safe to spend: ${CurrencyFormatter.format(safePerDay)}/day',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecurringCommitmentsStrip(
    BuildContext context,
    AnalyticsProvider analyticsProvider,
    TransactionProvider transactionProvider,
    bool isDark,
  ) {
    final commitments = analyticsProvider.recurringCommitments;
    final periodCreditAutoPayTxns = transactionProvider.filteredTransactions
        .where((t) => t.isCreditAutoPayOrSubscription())
        .toList();
    final allCreditAutoPayTxns = transactionProvider.allCreditAutoPaySubTransactions;
    final activeTxns = periodCreditAutoPayTxns.isNotEmpty
        ? periodCreditAutoPayTxns
        : allCreditAutoPayTxns;
    final totalSum = activeTxns.fold<double>(0.0, (sum, t) => sum + t.amount);
    final totalCount = activeTxns.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              transactionProvider.drillDownByCreditAutoPaySub();
              _navigateToTab(2);
            },
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.autorenew_rounded,
                    color: Color(0xFF8B5CF6),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Credit Charges, AutoPay & Subscriptions',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${CurrencyFormatter.format(totalSum)} ($totalCount txns) • Tap to view all',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF8B5CF6),
                ),
              ],
            ),
          ),
          if (commitments.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () {
                        transactionProvider.drillDownByCreditAutoPaySub();
                        _navigateToTab(2);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF8B5CF6),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.list_alt_rounded, size: 13, color: Colors.white),
                            const SizedBox(width: 4),
                            Text(
                              'View All ($totalCount)',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ...commitments.map((c) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () {
                          transactionProvider.drillDownByPayee(
                            c.merchantName,
                            expectedTotal: c.totalSpent,
                          );
                          _navigateToTab(2);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF8B5CF6).withOpacity(isDark ? 0.16 : 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFF8B5CF6).withOpacity(0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                c.occurrences > 1
                                    ? '${c.merchantName} (${c.occurrences})'
                                    : c.merchantName,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                CurrencyFormatter.format(c.totalSpent),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF8B5CF6),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWasteBanner(
    BuildContext context,
    AnalyticsProvider provider,
    bool isDark,
  ) {
    return GestureDetector(
      onTap: () => _navigateToTab(3), // Navigate to AI & Waste tab
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF450A0A) : const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFECACA),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withOpacity(isDark ? 0.3 : 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.delete_sweep_rounded,
                color: Color(0xFFDC2626),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Waste of Money Detected',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${provider.uselessSpendPercentage.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${CurrencyFormatter.format(provider.uselessSpends)} in food delivery, shopping & impulses',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFFDC2626),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppQuickStrip(
    BuildContext context,
    AnalyticsProvider analyticsProvider,
    TransactionProvider transactionProvider,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'High Spending Apps',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
            ),
          ),
        ),
        Row(
          children: analyticsProvider.topApps.take(3).map((item) {
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  transactionProvider.drillDownByApp(
                    item.appName,
                    expectedTotal: item.totalAmount,
                  );
                  _navigateToTab(2); // Jump to activity filtered
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        CurrencyFormatter.format(item.totalAmount),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildCategoryQuickStrip(
    BuildContext context,
    AnalyticsProvider analyticsProvider,
    TransactionProvider transactionProvider,
    bool isDark,
  ) {
    final sorted = analyticsProvider.categoryBreakdown.entries
        .where((e) => e.key != AppConstants.categoryCreditAutoPay)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final periodCreditAutoPaySum = transactionProvider.filteredTransactions
        .where((t) => t.isCreditAutoPayOrSubscription())
        .fold<double>(0.0, (sum, t) => sum + t.amount);
    final creditAutoPaySum = periodCreditAutoPaySum > 0
        ? periodCreditAutoPaySum
        : transactionProvider.allCreditAutoPaySubSum;

    if (creditAutoPaySum > 0) {
      sorted.insert(
        0,
        MapEntry(AppConstants.categoryCreditAutoPay, creditAutoPaySum),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Category-Wise Spends',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                ),
              ),
              const Text(
                'Tap to view txns',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryColor,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 68,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: sorted.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final entry = sorted[index];
              final catColor = AppConstants.categoryColors[entry.key] ?? AppTheme.primaryColor;
              final catIcon = AppConstants.categoryIcons[entry.key] ?? Icons.category_rounded;

              return GestureDetector(
                onTap: () {
                  transactionProvider.drillDownByCategory(
                    entry.key,
                    expectedTotal: entry.value,
                  );
                  _navigateToTab(2);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: catColor.withOpacity(isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(catIcon, size: 16, color: catColor),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            entry.key,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            CurrencyFormatter.format(entry.value),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: catColor,
                            ),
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
  }

  Widget _buildMultiBankBalancesStrip(
    BuildContext context,
    TransactionProvider transactionProvider,
    AnalyticsProvider analyticsProvider,
    bool isDark,
  ) {
    final breakdown = analyticsProvider.bankBreakdown;
    final balancesMap = transactionProvider.bankBalances;

    // Combine bank breakdown from active period + any detected account balances
    final bankItems = <Map<String, dynamic>>[];
    final seenBaseBanks = <String>{};

    final sortedBreakdown = breakdown.entries.toList()
      ..sort((a, b) => ((b.value['debit'] ?? 0) + (b.value['credit'] ?? 0))
          .compareTo((a.value['debit'] ?? 0) + (a.value['credit'] ?? 0)));

    for (final entry in sortedBreakdown) {
      final bankName = entry.key;
      seenBaseBanks.add(bankName.toLowerCase());
      double? matchedBalance;
      for (final balEntry in balancesMap.entries) {
        final k = balEntry.key.toLowerCase();
        if (k == bankName.toLowerCase() || k.startsWith('${bankName.toLowerCase()} (')) {
          matchedBalance = balEntry.value.balance;
          break;
        }
      }
      bankItems.add({
        'bankName': bankName,
        'debit': entry.value['debit'] ?? 0.0,
        'credit': entry.value['credit'] ?? 0.0,
        'count': (entry.value['count'] ?? 0.0).toInt(),
        'balance': matchedBalance,
      });
    }

    // Also include banks with detected balances even if 0 transactions in current filter
    for (final balEntry in balancesMap.entries) {
      final baseName = balEntry.key.split(' (').first.trim();
      if (!seenBaseBanks.contains(baseName.toLowerCase()) &&
          !seenBaseBanks.contains(balEntry.key.toLowerCase())) {
        seenBaseBanks.add(balEntry.key.toLowerCase());
        bankItems.add({
          'bankName': balEntry.key,
          'debit': 0.0,
          'credit': 0.0,
          'count': 0,
          'balance': balEntry.value.balance,
        });
      }
    }

    if (bankItems.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Bank-Wise Spends & Accounts',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              Text(
                'Tap to view txns',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primaryColor,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 98,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: bankItems.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final item = bankItems[index];
              final bankName = item['bankName'] as String;
              final debit = item['debit'] as double;
              final credit = item['credit'] as double;
              final balance = item['balance'] as double?;

              return GestureDetector(
                onTap: () {
                  transactionProvider.drillDownByBank(bankName);
                  _navigateToTab(2);
                },
                child: Container(
                  width: 185,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF131B2E) : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark ? Colors.black.withOpacity(0.25) : Colors.black.withOpacity(0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6366F1).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.account_balance_rounded, size: 14, color: AppTheme.primaryColor),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              bankName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF94A3B8)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            debit > 0
                                ? 'Spent: ${CurrencyFormatter.format(debit)}'
                                : (credit > 0
                                    ? 'In: +${CurrencyFormatter.format(credit)}'
                                    : (balance != null ? CurrencyFormatter.format(balance) : '₹0')),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: debit > 0
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF10B981),
                              letterSpacing: -0.3,
                            ),
                          ),
                          if (balance != null && (debit > 0 || credit > 0))
                            Text(
                              'Bal: ${CurrencyFormatter.format(balance)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            )
                          else if (credit > 0 && debit > 0)
                            Text(
                              'In: +${CurrencyFormatter.format(credit)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF10B981),
                              ),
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
  }

  String _getSelectedTimeLabel(DateRangeType type) {
    switch (type) {
      case DateRangeType.today:
        return 'Today';
      case DateRangeType.week:
        return 'This Week';
      case DateRangeType.month:
        return 'This Month';
      case DateRangeType.sixMonths:
        return '6 Months';
      case DateRangeType.year:
        return 'This Year';
      case DateRangeType.all:
        return 'All Time';
      case DateRangeType.custom:
        return 'Selected Period';
    }
  }

  Widget _buildCreditCardAndGmailBanner(
    BuildContext context,
    TransactionProvider provider,
    bool isDark,
  ) {
    final upcomingBills = provider.upcomingCreditCardBills;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: upcomingBills.isNotEmpty
              ? const Color(0xFFF59E0B).withOpacity(0.45)
              : (isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0)),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EmailRcsSyncScreen()),
              );
            },
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFEC4899), Color(0xFF6366F1)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.mark_email_read_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gmail Fallback, RCS & Credit Card Reminders',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        upcomingBills.isNotEmpty
                            ? '${upcomingBills.length} Credit Card bill reminder(s) active • Tap to manage or sync Gmail'
                            : 'Recover missing SMS from Gmail, capture RCS credit alerts & set card reminders',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Open',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (upcomingBills.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            ...upcomingBills.take(2).map((CreditCardBillModel bill) {
              final days = bill.daysUntilDue;
              final isUrgent = days <= 3;
              final badgeColor = isUrgent ? const Color(0xFFEF4444) : const Color(0xFFF59E0B);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const EmailRcsSyncScreen()),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: badgeColor.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: badgeColor.withOpacity(0.25)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.credit_card_rounded, size: 16, color: badgeColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${bill.bankName} ${bill.cardLast4 != "XXXX" ? "••${bill.cardLast4}" : ""} • ${CurrencyFormatter.format(bill.totalAmountDue)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeColor.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            days < 0
                                ? 'Overdue'
                                : (days == 0 ? 'Due Today' : 'Due in $days d'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildLoanEnquiriesSection(
    BuildContext context,
    TransactionProvider provider,
    bool isDark,
  ) {
    final periodEnquiries = provider.loanEnquiriesForSelectedTime;
    final allEnquiries = provider.allLoanEnquiries;
    final timeLabel = _getSelectedTimeLabel(provider.dateRangeType);
    final displayList = periodEnquiries.isNotEmpty
        ? periodEnquiries.take(4).toList()
        : allEnquiries.take(3).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2E) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFFF59E0B).withOpacity(0.35),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.fact_check_rounded,
                        color: Color(0xFFF59E0B),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Loan Enquiries ($timeLabel)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B).withOpacity(0.16),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${periodEnquiries.length}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFF59E0B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            periodEnquiries.isNotEmpty
                                ? 'CIBIL / Experian / CRIF checks & loan applications in $timeLabel'
                                : (allEnquiries.isNotEmpty
                                    ? '0 in $timeLabel • Showing recent from ${allEnquiries.length} total enquiries'
                                    : 'Tracks CIBIL/bureau checks & bank loan enquiries'),
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SmartSmsScreen(
                        initialCategory: SmartSmsModel.categoryLoanEnquiry,
                      ),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'View All',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF59E0B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (displayList.isEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SmartSmsScreen(
                      initialCategory: SmartSmsModel.categoryLoanEnquiry,
                    ),
                  ),
                );
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0A0F1D) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 16,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'No loan enquiries detected for $timeLabel. Tap to open Loan Enquiry & Bureau tracker.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...displayList.map((SmartSmsModel item) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const SmartSmsScreen(
                          initialCategory: SmartSmsModel.categoryLoanEnquiry,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0A0F1D) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? const Color(0x18FFFFFF) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withOpacity(0.14),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(
                            Icons.account_balance_rounded,
                            size: 15,
                            color: Color(0xFFF59E0B),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    DateFormat('dd MMM, hh:mm a').format(item.dateTime),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF59E0B).withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      item.subtitle,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFFF59E0B),
                                      ),
                                    ),
                                  ),
                                  if (item.amount != null && item.amount! > 0) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      CurrencyFormatter.format(item.amount!),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.body.replaceAll('\n', ' '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildUsefulSmartSmsSection(
    BuildContext context,
    TransactionProvider provider,
    bool isDark,
  ) {
    final periodGrouped = provider.smartSmsByCategoryForSelectedTime;
    final allGrouped = provider.allSmartSmsByCategory;
    final periodList = provider.filteredSmartSms;
    final allList = provider.allSmartSms;
    final timeLabel = _getSelectedTimeLabel(provider.dateRangeType);

    final Map<String, Map<String, dynamic>> categoryMeta = {
      SmartSmsModel.categoryLoanEnquiry: {
        'icon': Icons.fact_check_rounded,
        'color': const Color(0xFFF59E0B),
      },
      SmartSmsModel.categoryCreditCardBill: {
        'icon': Icons.credit_card_rounded,
        'color': const Color(0xFFEC4899),
      },
      SmartSmsModel.categoryInvestmentPf: {
        'icon': Icons.trending_up_rounded,
        'color': const Color(0xFF10B981),
      },
      SmartSmsModel.categoryTravelBooking: {
        'icon': Icons.flight_takeoff_rounded,
        'color': const Color(0xFF3B82F6),
      },
      SmartSmsModel.categoryOrderDelivery: {
        'icon': Icons.local_shipping_rounded,
        'color': const Color(0xFF8B5CF6),
      },
      SmartSmsModel.categoryUtilityInsurance: {
        'icon': Icons.bolt_rounded,
        'color': const Color(0xFF06B6D4),
      },
      SmartSmsModel.categoryBankMandate: {
        'icon': Icons.account_balance_rounded,
        'color': const Color(0xFF6366F1),
      },
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2E) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_mosaic_rounded,
                        color: AppTheme.primaryColor,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Useful SMS Hub ($timeLabel)',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${periodList.length} in $timeLabel (${allList.length} total) • PF, Travel, Orders, Bills & Alerts',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SmartSmsScreen()),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Open Hub',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: SmartSmsModel.allCategories.map((cat) {
                final meta = categoryMeta[cat]!;
                final Color color = meta['color'] as Color;
                final IconData icon = meta['icon'] as IconData;
                final int periodCount = periodGrouped[cat]?.length ?? 0;
                final int totalCount = allGrouped[cat]?.length ?? 0;

                return Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SmartSmsScreen(initialCategory: cat),
                        ),
                      );
                    },
                    child: Container(
                      width: 148,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0A0F1D) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: periodCount > 0
                              ? color.withOpacity(0.45)
                              : (isDark ? const Color(0x18FFFFFF) : const Color(0xFFE2E8F0)),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(icon, size: 15, color: color),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$periodCount',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            cat,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            periodCount > 0
                                ? '$periodCount in $timeLabel'
                                : '$totalCount all-time',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
