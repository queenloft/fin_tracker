import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../providers/transaction_provider.dart';
import '../../data/models/transaction_model.dart';
import '../../data/models/otp_model.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../services/export_service.dart';
import '../widgets/transaction_card.dart';
import 'import_sms_screen.dart';

enum MainFilterTab { all, expenses, income, creditAutoPay, waste, senders, otps }

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  MainFilterTab _currentTab = MainFilterTab.all;
  bool _isTableView = false;
  static final DateFormat _tableDateFormat = DateFormat('dd MMM yy, hh:mm a');

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Transactions & Intelligence',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 20,
            letterSpacing: -0.5,
            color: isDark ? Colors.white : const Color(0xFF080C14),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.sms_outlined,
              color: isDark ? Colors.white70 : const Color(0xFF1E293B),
            ),
            tooltip: 'Paste & Parse Bank SMS',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ImportSmsScreen()),
              );
            },
          ),
          IconButton(
            icon: Icon(
              _isTableView ? Icons.view_agenda_outlined : Icons.table_chart_outlined,
              color: _isTableView
                  ? AppTheme.primaryColor
                  : (isDark ? Colors.white70 : const Color(0xFF1E293B)),
            ),
            tooltip: _isTableView ? 'Switch to Card View' : 'Switch to All-Details Table View',
            onPressed: () {
              setState(() {
                _isTableView = !_isTableView;
              });
            },
          ),
          PopupMenuButton<String>(
            icon: Icon(
              Icons.ios_share_rounded,
              color: isDark ? Colors.white70 : const Color(0xFF1E293B),
            ),
            tooltip: 'Export Statement',
            color: isDark ? const Color(0xFF131B2E) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (val) async {
              final provider = Provider.of<TransactionProvider>(context, listen: false);
              if (val == 'pdf') {
                await _exportCurrentTransactionsToPdf(provider);
              } else if (val == 'excel') {
                final txns = _getDisplayedTransactions(provider);
                if (txns.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No transactions to export in current view!')),
                  );
                  return;
                }
                await ExportService.exportToExcel(transactions: txns);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'pdf',
                child: Row(
                  children: [
                    Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFEF4444), size: 18),
                    SizedBox(width: 10),
                    Text('Export PDF (Full Details Table)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'excel',
                child: Row(
                  children: [
                    Icon(Icons.table_chart_rounded, color: Color(0xFF10B981), size: 18),
                    SizedBox(width: 10),
                    Text('Export as Excel (.xlsx)'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Consumer<TransactionProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final totalTxns = provider.allTransactions.length;
          final totalOtps = provider.allOtps.length;
          final hasDrillDownFilter = provider.selectedCategory != null ||
              provider.selectedBank != null ||
              provider.selectedApp != null ||
              provider.selectedPayee != null ||
              provider.selectedPaymentMode != null ||
              provider.onlyWastedSpends;
          final isOtpView = _currentTab == MainFilterTab.otps && !hasDrillDownFilter;
          final isSendersView = _currentTab == MainFilterTab.senders && !hasDrillDownFilter;

          return Column(
            children: [
              // Search bar with integrated Filter action
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF131B2E) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: TextField(
                          controller: _searchController,
                          style: TextStyle(color: isDark ? Colors.white : const Color(0xFF080C14), fontSize: 13.5),
                          decoration: InputDecoration(
                            hintText: isOtpView
                                ? 'Search OTPs...'
                                : (isSendersView
                                    ? 'Search payees...'
                                    : 'Search merchant, UTR, A/c last 4, bank, amount...'),
                            hintStyle: TextStyle(
                              fontSize: 13,
                              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 19,
                              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                            ),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      setState(() {
                                        _searchController.clear();
                                        _searchQuery = '';
                                      });
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                          ),
                          onChanged: (val) {
                            setState(() {
                              _searchQuery = val;
                            });
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      height: 44,
                      width: 44,
                      decoration: BoxDecoration(
                        color: provider.hasActiveFilters
                            ? AppTheme.primaryColor
                            : (isDark ? const Color(0xFF131B2E) : Colors.white),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: provider.hasActiveFilters
                              ? AppTheme.primaryColor
                              : (isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0)),
                        ),
                      ),
                      child: IconButton(
                        icon: Icon(
                          Icons.tune_rounded,
                          size: 20,
                          color: provider.hasActiveFilters
                              ? Colors.white
                              : (isDark ? Colors.white : const Color(0xFF080C14)),
                        ),
                        onPressed: () => _showFilterBottomSheet(context),
                        tooltip: 'Filter & Sort',
                      ),
                    ),
                  ],
                ),
              ),

              // Time Range Filter Pills (Synchronized across all pages)
              if (!isOtpView)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      _buildTimeRangeChip('Today', DateRangeType.today, provider, isDark),
                      const SizedBox(width: 8),
                      _buildTimeRangeChip('This Week', DateRangeType.week, provider, isDark),
                      const SizedBox(width: 8),
                      _buildTimeRangeChip('This Month', DateRangeType.month, provider, isDark),
                      const SizedBox(width: 8),
                      _buildTimeRangeChip('6 Months', DateRangeType.sixMonths, provider, isDark),
                      const SizedBox(width: 8),
                      _buildTimeRangeChip('This Year', DateRangeType.year, provider, isDark),
                      const SizedBox(width: 8),
                      _buildTimeRangeChip('All Time', DateRangeType.all, provider, isDark),
                    ],
                  ),
                ),

              // Segmented Tab Bar
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    _buildSegmentTab(
                      tab: MainFilterTab.all,
                      label: 'All ($totalTxns)',
                      icon: Icons.list_rounded,
                      provider: provider,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 8),
                    _buildSegmentTab(
                      tab: MainFilterTab.expenses,
                      label: 'Expenses',
                      icon: Icons.arrow_upward_rounded,
                      color: AppTheme.expenseColor,
                      provider: provider,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 8),
                    _buildSegmentTab(
                      tab: MainFilterTab.income,
                      label: 'Income',
                      icon: Icons.arrow_downward_rounded,
                      color: AppTheme.incomeColor,
                      provider: provider,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 8),
                    _buildSegmentTab(
                      tab: MainFilterTab.creditAutoPay,
                      label: 'Credit, AutoPay & Subs',
                      icon: Icons.autorenew_rounded,
                      color: const Color(0xFF8B5CF6),
                      provider: provider,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 8),
                    _buildSegmentTab(
                      tab: MainFilterTab.waste,
                      label: 'Waste Spends',
                      icon: Icons.delete_sweep_rounded,
                      color: const Color(0xFFEF4444),
                      provider: provider,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 8),
                    _buildSegmentTab(
                      tab: MainFilterTab.senders,
                      label: 'Top Payees',
                      icon: Icons.person_search_rounded,
                      color: const Color(0xFF8B5CF6),
                      provider: provider,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 8),
                    _buildSegmentTab(
                      tab: MainFilterTab.otps,
                      label: '🔐 OTPs ($totalOtps)',
                      icon: Icons.security_rounded,
                      color: const Color(0xFF6366F1),
                      provider: provider,
                      isDark: isDark,
                    ),
                  ],
                ),
              ),

              // Quick Filter Pills (Category, Year, Mode, App, Bank, Payee) OR OTP Filters
              if (isOtpView)
                _buildOtpQuickFilterPills(provider, isDark)
              else if (!isSendersView)
                _buildQuickFilterPills(provider, isDark),

              // Sum of all amounts dynamic card
              if (!isSendersView && !isOtpView)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: _buildFilterSumCard(provider, isDark),
                ),

              // OTP Filter count banner
              if (isOtpView && provider.hasActiveOtpFilters)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: _buildOtpFilterSummaryCard(provider, isDark),
                ),

              const SizedBox(height: 4),

              // Content List
              Expanded(
                child: _buildCurrentContent(provider, isDark, isOtpView: isOtpView, isSendersView: isSendersView),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCurrentContent(
    TransactionProvider provider,
    bool isDark, {
    required bool isOtpView,
    required bool isSendersView,
  }) {
    if (isOtpView) {
      return _buildOtpList(provider, isDark);
    } else if (isSendersView) {
      return _buildTopPayeesList(provider, isDark);
    } else {
      return _buildTransactionList(provider, isDark);
    }
  }

  Widget _buildTimeRangeChip(
    String label,
    DateRangeType range,
    TransactionProvider provider,
    bool isDark,
  ) {
    final isSelected = provider.dateRangeType == range;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        provider.setDateRange(range);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor
              : (isDark ? const Color(0xFF131B2E) : Colors.white),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? AppTheme.primaryColor
                : (isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? Colors.white
                : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }

  Widget _buildSegmentTab({
    required MainFilterTab tab,
    required String label,
    required IconData icon,
    Color? color,
    required TransactionProvider provider,
    required bool isDark,
  }) {
    final MainFilterTab effectiveTab;
    if (_currentTab == MainFilterTab.otps || _currentTab == MainFilterTab.senders) {
      effectiveTab = _currentTab;
    } else if (provider.selectedCategory == AppConstants.categoryCreditAutoPay) {
      effectiveTab = MainFilterTab.creditAutoPay;
    } else if (provider.onlyWastedSpends) {
      effectiveTab = MainFilterTab.waste;
    } else if (provider.selectedType == false) {
      effectiveTab = MainFilterTab.expenses;
    } else if (provider.selectedType == true) {
      effectiveTab = MainFilterTab.income;
    } else {
      effectiveTab = MainFilterTab.all;
    }
    final isSelected = effectiveTab == tab;
    final activeColor = color ?? AppTheme.primaryColor;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _currentTab = tab;
        });

        if (tab == MainFilterTab.creditAutoPay) {
          provider.drillDownByCreditAutoPaySub();
          return;
        }

        if (provider.selectedCategory == AppConstants.categoryCreditAutoPay) {
          provider.setCategoryFilter(null);
        }

        if (tab == MainFilterTab.all) {
          provider.setTypeFilter(null);
          provider.setOnlyWastedFilter(false);
        } else if (tab == MainFilterTab.expenses) {
          provider.setTypeFilter(false);
          provider.setOnlyWastedFilter(false);
        } else if (tab == MainFilterTab.income) {
          provider.setTypeFilter(true);
          provider.setOnlyWastedFilter(false);
        } else if (tab == MainFilterTab.waste) {
          provider.setTypeFilter(false);
          provider.setOnlyWastedFilter(true);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor
              : (isDark ? const Color(0xFF131B2E) : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? activeColor
                : (isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0)),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected
                  ? Colors.white
                  : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? Colors.white
                    : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<TransactionModel> _getDisplayedTransactions(TransactionProvider provider) {
    var list = provider.filteredTransactions;

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      list = list.where((t) {
        final matchesDesc = t.description.toLowerCase().contains(q);
        final matchesBank = t.bankName.toLowerCase().contains(q);
        final matchesCat = t.category.toLowerCase().contains(q);
        final matchesRaw = t.rawSms.toLowerCase().contains(q);
        final matchesAmt = t.amount.toString().contains(q);
        final matchesMode = t.paymentMode.toLowerCase().contains(q);
        final matchesUtr = (t.utrNumber ?? '').toLowerCase().contains(q);
        final matchesLast4 = (t.accountLast4 ?? '').toLowerCase().contains(q);

        return matchesDesc ||
            matchesBank ||
            matchesCat ||
            matchesRaw ||
            matchesAmt ||
            matchesMode ||
            matchesUtr ||
            matchesLast4;
      }).toList();
    }

    return list;
  }

  String _getActiveFilterLabel(TransactionProvider provider) {
    if (provider.selectedCategory != null) {
      return 'Category: ${provider.selectedCategory}';
    } else if (provider.selectedBank != null) {
      return 'Bank: ${provider.selectedBank}';
    } else if (provider.selectedApp != null) {
      return 'App: ${provider.selectedApp}';
    } else if (provider.selectedPayee != null) {
      return 'Payee: ${provider.selectedPayee}';
    } else if (provider.selectedPaymentMode != null) {
      return 'Mode: ${provider.selectedPaymentMode}';
    } else if (provider.onlyWastedSpends) {
      return 'Wasted Spends';
    }
    return 'All Filtered Transactions';
  }

  Future<void> _exportCurrentTransactionsToPdf(TransactionProvider provider) async {
    final displayed = _getDisplayedTransactions(provider);
    if (displayed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No transactions to export in current view!')),
      );
      return;
    }

    final totalSum = displayed.fold<double>(0.0, (sum, t) => sum + t.amount);
    final totalExpense = displayed
        .where((t) => !t.isCredit && t.category != 'Self Transfer')
        .fold<double>(0.0, (sum, t) => sum + t.amount);
    final totalIncome = displayed
        .where((t) => t.isCredit && t.category != 'Self Transfer')
        .fold<double>(0.0, (sum, t) => sum + t.amount);
    final filterLabel = _getActiveFilterLabel(provider);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Generating PDF Table Statement for $filterLabel...'),
        duration: const Duration(seconds: 1),
      ),
    );

    await ExportService.exportToPdf(
      transactions: displayed,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netBalance: totalIncome - totalExpense,
      title: '$filterLabel • Total: ${CurrencyFormatter.format(totalSum).replaceAll('₹', 'Rs. ')} (${displayed.length} Txns)',
      filterLabel: filterLabel,
      filteredSum: totalSum,
    );
  }

  // Sum of all filtered amounts card
  Widget _buildFilterSumCard(TransactionProvider provider, bool isDark) {
    final displayed = _getDisplayedTransactions(provider);
    final count = displayed.length;
    final totalSum = displayed.fold<double>(0.0, (sum, t) => sum + t.amount);
    final totalExpense = displayed
        .where((t) => !t.isCredit && t.category != 'Self Transfer')
        .fold<double>(0.0, (sum, t) => sum + t.amount);
    final totalIncome = displayed
        .where((t) => t.isCredit && t.category != 'Self Transfer')
        .fold<double>(0.0, (sum, t) => sum + t.amount);

    String summaryLabel = 'SUM OF TRANSACTIONS';
    if (provider.selectedCategory != null) {
      summaryLabel = 'CATEGORY: ${provider.selectedCategory!.toUpperCase()}';
    } else if (provider.selectedBank != null) {
      summaryLabel = 'BANK: ${provider.selectedBank!.toUpperCase()}';
    } else if (provider.selectedApp != null) {
      summaryLabel = 'APP: ${provider.selectedApp!.toUpperCase()}';
    } else if (provider.selectedPayee != null) {
      summaryLabel = 'PAYEE: ${provider.selectedPayee!.toUpperCase()}';
    } else if (provider.selectedPaymentMode != null) {
      summaryLabel = 'MODE: ${provider.selectedPaymentMode!.toUpperCase()}';
    } else if (provider.onlyWastedSpends) {
      summaryLabel = 'WASTED SPENDS SUM';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2E) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.25 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            summaryLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$count txns',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      CurrencyFormatter.format(totalSum),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: isDark ? Colors.white : const Color(0xFF080C14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (totalIncome > 0)
                    _buildSmallSummaryTag('+${CurrencyFormatter.format(totalIncome)}', const Color(0xFF10B981), isDark),
                  if (totalIncome > 0 && totalExpense > 0) const SizedBox(width: 6),
                  if (totalExpense > 0)
                    _buildSmallSummaryTag('-${CurrencyFormatter.format(totalExpense)}', const Color(0xFFEF4444), isDark),
                ],
              ),
            ],
          ),
          if (count > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _exportCurrentTransactionsToPdf(provider),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withOpacity(isDark ? 0.18 : 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFEF4444).withOpacity(0.35),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.picture_as_pdf_rounded, size: 15, color: Color(0xFFEF4444)),
                          SizedBox(width: 6),
                          Text(
                            'Export PDF (Table)',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _isTableView = !_isTableView;
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                      decoration: BoxDecoration(
                        color: _isTableView
                            ? AppTheme.primaryColor
                            : AppTheme.primaryColor.withOpacity(isDark ? 0.18 : 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.primaryColor.withOpacity(0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _isTableView ? Icons.view_agenda_rounded : Icons.table_rows_rounded,
                            size: 15,
                            color: _isTableView ? Colors.white : AppTheme.primaryColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _isTableView ? 'Card View' : 'Table View',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _isTableView ? Colors.white : AppTheme.primaryColor,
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
        ],
      ),
    );
  }

  Widget _buildSmallSummaryTag(String text, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildOtpFilterSummaryCard(TransactionProvider provider, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF6366F1).withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.security, size: 16, color: Color(0xFF6366F1)),
              const SizedBox(width: 8),
              Text(
                'Showing ${provider.filteredOtps.length} filtered OTP codes',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF6366F1)),
              ),
            ],
          ),
          GestureDetector(
            onTap: () => provider.clearOtpFilters(),
            child: const Text('Reset', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6366F1))),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickFilterPills(TransactionProvider provider, bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          // Category Filter
          _buildPillDropdown<String>(
            label: provider.selectedCategory != null ? 'Category: ${provider.selectedCategory}' : 'Category',
            isSelected: provider.selectedCategory != null,
            items: [null, ...provider.availableCategories],
            itemLabel: (c) => c ?? 'All Categories',
            onSelected: (c) => provider.setCategoryFilter(c),
            isDark: isDark,
          ),
          const SizedBox(width: 8),

          // Year Filter
          _buildPillDropdown<int>(
            label: provider.selectedYear != null ? 'Year: ${provider.selectedYear}' : 'Year: All',
            isSelected: provider.selectedYear != null,
            items: [null, ...provider.availableYears],
            itemLabel: (y) => y != null ? '$y' : 'All Years',
            onSelected: (y) => provider.setYearFilter(y),
            isDark: isDark,
          ),
          const SizedBox(width: 8),

          // Payment Mode Filter (UPI, Credit Card, Card, AutoPay, ATM, Cash)
          _buildPillDropdown<String>(
            label: provider.selectedPaymentMode != null ? 'Mode: ${provider.selectedPaymentMode}' : 'Payment Mode',
            isSelected: provider.selectedPaymentMode != null,
            items: [null, ...provider.availablePaymentModes],
            itemLabel: (m) => m ?? 'All Payment Modes',
            onSelected: (m) => provider.setPaymentModeFilter(m),
            isDark: isDark,
          ),
          const SizedBox(width: 8),

          // App Filter (Recognized Consumer Apps only)
          _buildPillDropdown<String>(
            label: provider.selectedApp != null ? 'App: ${provider.selectedApp}' : 'Apps',
            isSelected: provider.selectedApp != null,
            items: [null, ...provider.availableApps],
            itemLabel: (a) => a ?? 'All Recognized Apps',
            onSelected: (a) => provider.setAppFilter(a),
            isDark: isDark,
          ),
          const SizedBox(width: 8),

          // Payee Filter (Most paid to)
          _buildPillDropdown<String>(
            label: provider.selectedPayee != null ? 'Payee: ${provider.selectedPayee}' : 'Paid To',
            isSelected: provider.selectedPayee != null,
            items: [null, ...provider.availablePayees],
            itemLabel: (p) => p ?? 'All Payees',
            onSelected: (p) => provider.setPayeeFilter(p),
            isDark: isDark,
          ),
          const SizedBox(width: 8),

          // Bank Filter
          _buildPillDropdown<String>(
            label: provider.selectedBank != null ? 'Bank: ${provider.selectedBank}' : 'Bank',
            isSelected: provider.selectedBank != null,
            items: [null, ...provider.availableBanks],
            itemLabel: (b) => b ?? 'All Banks',
            onSelected: (b) => provider.setBankFilter(b),
            isDark: isDark,
          ),

          if (provider.hasActiveFilters) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => provider.clearFilters(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'Reset Filters',
                  style: TextStyle(
                    color: Color(0xFFEF4444),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOtpQuickFilterPills(TransactionProvider provider, bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          _buildPillDropdown<String>(
            label: provider.selectedOtpService != null
                ? 'Service: ${provider.selectedOtpService}'
                : 'Service: All',
            isSelected: provider.selectedOtpService != null,
            items: [null, ...provider.availableOtpServices],
            itemLabel: (s) => s ?? 'All Services',
            onSelected: (s) => provider.setOtpServiceFilter(s),
            isDark: isDark,
          ),
          const SizedBox(width: 8),
          _buildPillDropdown<String>(
            label: provider.selectedOtpSender != null
                ? 'Sender: ${provider.selectedOtpSender}'
                : 'Sender: All',
            isSelected: provider.selectedOtpSender != null,
            items: [null, ...provider.availableOtpSenders],
            itemLabel: (s) => s ?? 'All Senders',
            onSelected: (s) => provider.setOtpSenderFilter(s),
            isDark: isDark,
          ),
          if (provider.hasActiveOtpFilters) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => provider.clearOtpFilters(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'Reset',
                  style: TextStyle(
                    color: Color(0xFFEF4444),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPillDropdown<T>({
    required String label,
    required bool isSelected,
    required List<T?> items,
    required String Function(T?) itemLabel,
    required ValueChanged<T?> onSelected,
    required bool isDark,
  }) {
    return PopupMenuButton<T?>(
      onSelected: onSelected,
      color: isDark ? const Color(0xFF131B2E) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (context) {
        return items.map((item) {
          return PopupMenuItem<T?>(
            value: item,
            child: Text(
              itemLabel(item),
              style: TextStyle(color: isDark ? Colors.white : const Color(0xFF080C14)),
            ),
          );
        }).toList();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor.withOpacity(0.15)
              : (isDark ? const Color(0xFF131B2E) : Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppTheme.primaryColor
                : (isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? AppTheme.primaryColor
                    : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: isSelected
                  ? AppTheme.primaryColor
                  : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionList(TransactionProvider provider, bool isDark) {
    final list = _getDisplayedTransactions(provider);

    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 54, color: isDark ? const Color(0xFF475569) : Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              'No matching transactions found',
              style: TextStyle(
                color: isDark ? const Color(0xFF94A3B8) : Colors.grey[600],
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Try adjusting your year, payment mode, app, or payee filters',
              style: TextStyle(color: isDark ? const Color(0xFF64748B) : Colors.grey[400], fontSize: 12),
            ),
          ],
        ),
      );
    }

    if (_isTableView) {
      return _buildTransactionTableView(list, provider, isDark);
    }

    return RefreshIndicator(
      onRefresh: () async {
        await provider.syncFromSMS(limit: 200);
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final txn = list[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TransactionCard(transaction: txn),
          );
        },
      ),
    );
  }

  Widget _buildTransactionTableView(
    List<TransactionModel> list,
    TransactionProvider provider,
    bool isDark,
  ) {
    final totalSum = list.fold<double>(0.0, (sum, t) => sum + t.amount);
    final headerStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w800,
      color: isDark ? Colors.white : const Color(0xFF0F172A),
    );
    final cellStyle = TextStyle(
      fontSize: 11.5,
      color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF1E293B),
    );

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131B2E) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: DataTable(
              headingRowHeight: 42,
              dataRowMinHeight: 40,
              dataRowMaxHeight: 54,
              columnSpacing: 18,
              horizontalMargin: 14,
              headingRowColor: WidgetStateProperty.all(
                isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
              ),
              columns: [
                DataColumn(label: Text('#', style: headerStyle)),
                DataColumn(label: Text('Date & Time', style: headerStyle)),
                DataColumn(label: Text('Merchant / Payee', style: headerStyle)),
                DataColumn(label: Text('Category', style: headerStyle)),
                DataColumn(label: Text('Payment Mode', style: headerStyle)),
                DataColumn(label: Text('Bank & A/c', style: headerStyle)),
                DataColumn(label: Text('UTR / Ref No.', style: headerStyle)),
                DataColumn(label: Text('Type', style: headerStyle)),
                DataColumn(label: Text('Amount', style: headerStyle), numeric: true),
              ],
              rows: [
                ...List.generate(list.length, (i) {
                  final t = list[i];
                  final isCredit = t.isCredit;
                  final isTransfer = t.category.toLowerCase().contains('transfer');
                  final acctSuffix = (t.accountLast4 != null && t.accountLast4!.isNotEmpty)
                      ? ' (••${t.accountLast4})'
                      : '';
                  final bankAndAcct =
                      '${t.bankName.isNotEmpty ? t.bankName : "Bank"}$acctSuffix';
                  final amountColor = isTransfer
                      ? const Color(0xFF3B82F6)
                      : (isCredit ? const Color(0xFF10B981) : const Color(0xFFEF4444));
                  final sign = isTransfer ? '↔ ' : (isCredit ? '+ ' : '- ');

                  return DataRow(
                    cells: [
                      DataCell(Text('${i + 1}', style: cellStyle)),
                      DataCell(Text(_tableDateFormat.format(t.dateTime), style: cellStyle)),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 170),
                          child: Text(
                            t.description.isNotEmpty ? t.description : t.category,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: cellStyle.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      DataCell(Text(t.category, style: cellStyle)),
                      DataCell(Text(ExportService.inferPaymentMode(t), style: cellStyle)),
                      DataCell(Text(bankAndAcct, style: cellStyle)),
                      DataCell(Text(ExportService.extractUtrOrRef(t), style: cellStyle)),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: amountColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isTransfer ? 'TRANSFER' : (isCredit ? 'CREDIT' : 'DEBIT'),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: amountColor,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '$sign${CurrencyFormatter.format(t.amount)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: amountColor,
                          ),
                        ),
                      ),
                    ],
                  );
                }),
                DataRow(
                  color: WidgetStateProperty.all(
                    AppTheme.primaryColor.withOpacity(isDark ? 0.18 : 0.08),
                  ),
                  cells: [
                    DataCell(Text('', style: headerStyle)),
                    DataCell(
                      Text(
                        'GRAND TOTAL (${list.length} Txns)',
                        style: headerStyle.copyWith(color: AppTheme.primaryColor),
                      ),
                    ),
                    DataCell(Text(_getActiveFilterLabel(provider), style: headerStyle)),
                    DataCell(Text('-', style: cellStyle)),
                    DataCell(Text('-', style: cellStyle)),
                    DataCell(Text('-', style: cellStyle)),
                    DataCell(Text('-', style: cellStyle)),
                    DataCell(
                      Text(
                        'TOTAL',
                        style: headerStyle.copyWith(color: AppTheme.primaryColor),
                      ),
                    ),
                    DataCell(
                      Text(
                        CurrencyFormatter.format(totalSum),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Top Payees / Senders List
  Widget _buildTopPayeesList(TransactionProvider provider, bool isDark) {
    var senders = provider.topPaidSenders;

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      senders = senders.where((s) => s.name.toLowerCase().contains(q)).toList();
    }

    if (senders.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person_search_outlined, size: 54, color: isDark ? const Color(0xFF475569) : Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              'No payee history available',
              style: TextStyle(
                color: isDark ? const Color(0xFF94A3B8) : Colors.grey[600],
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
      itemCount: senders.length,
      itemBuilder: (context, index) {
        final payee = senders[index];
        final isSelected = provider.selectedPayee == payee.name;

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            onTap: () {
              provider.setPayeeFilter(payee.name);
              setState(() {
                _currentTab = MainFilterTab.all;
              });
            },
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF131B2E) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isSelected
                      ? AppTheme.primaryColor
                      : (isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0)),
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppTheme.secondaryColor.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        payee.name.isNotEmpty ? payee.name[0].toUpperCase() : '?',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.secondaryColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          payee.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF080C14),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${payee.count} transactions • ${payee.percentage.toStringAsFixed(1)}% of total spends',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        CurrencyFormatter.format(payee.totalAmount),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF080C14),
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Tap to filter',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOtpList(TransactionProvider provider, bool isDark) {
    var otps = provider.filteredOtps;

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      otps = otps.where((o) {
        return o.serviceName.toLowerCase().contains(q) ||
            o.sender.toLowerCase().contains(q) ||
            o.code.contains(q) ||
            o.body.toLowerCase().contains(q);
      }).toList();
    }

    if (otps.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.security_rounded, size: 54, color: isDark ? const Color(0xFF475569) : Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              'No OTP messages found',
              style: TextStyle(
                color: isDark ? const Color(0xFF94A3B8) : Colors.grey[600],
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Sync from SMS or wait for new incoming verification codes',
              style: TextStyle(color: isDark ? const Color(0xFF64748B) : Colors.grey[400], fontSize: 12),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
      itemCount: otps.length,
      itemBuilder: (context, index) {
        final otp = otps[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildOtpCard(context, otp, isDark),
        );
      },
    );
  }

  Widget _buildOtpCard(BuildContext context, OtpModel otp, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.25 : 0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.lock_rounded, size: 16, color: AppTheme.primaryColor),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        otp.serviceName,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: isDark ? Colors.white : const Color(0xFF080C14),
                        ),
                      ),
                      Text(
                        otp.sender,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Text(
                _formatRelativeTime(otp.dateTime),
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Monospace OTP digits + One-tap Copy
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF080C14) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      'OTP: ',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    Text(
                      otp.code,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 4,
                        color: isDark ? Colors.white : const Color(0xFF080C14),
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Clipboard.setData(ClipboardData(text: otp.code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Copied OTP: ${otp.code}'),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: const Color(0xFF10B981),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy_rounded, size: 14, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Copy',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),
          Text(
            otp.body,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              height: 1.3,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  String _formatRelativeTime(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }

  void _showFilterBottomSheet(BuildContext context) {
    final provider = context.read<TransactionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF131B2E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              maxChildSize: 0.92,
              minChildSize: 0.4,
              builder: (_, scrollController) {
                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(24),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF475569) : Colors.grey[300],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Sort & Filter',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : const Color(0xFF080C14),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            provider.clearFilters();
                            provider.clearOtpFilters();
                            Navigator.pop(ctx);
                          },
                          child: const Text('Reset All', style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Text(
                      'FILTER BY CATEGORY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All Categories'),
                          selected: provider.selectedCategory == null,
                          onSelected: (val) {
                            provider.setCategoryFilter(null);
                            setModalState(() {});
                          },
                        ),
                        ...provider.availableCategories.map((c) {
                          return ChoiceChip(
                            label: Text(c),
                            selected: provider.selectedCategory == c,
                            onSelected: (val) {
                              provider.setCategoryFilter(val ? c : null);
                              setModalState(() {});
                            },
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'FILTER BY YEAR',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All Years'),
                          selected: provider.selectedYear == null,
                          onSelected: (val) {
                            provider.setYearFilter(null);
                            setModalState(() {});
                          },
                        ),
                        ...provider.availableYears.map((y) {
                          return ChoiceChip(
                            label: Text('$y'),
                            selected: provider.selectedYear == y,
                            onSelected: (val) {
                              provider.setYearFilter(val ? y : null);
                              setModalState(() {});
                            },
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'FILTER BY PAYMENT MODE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All Modes'),
                          selected: provider.selectedPaymentMode == null,
                          onSelected: (val) {
                            provider.setPaymentModeFilter(null);
                            setModalState(() {});
                          },
                        ),
                        ...provider.availablePaymentModes.map((m) {
                          return ChoiceChip(
                            label: Text(m),
                            selected: provider.selectedPaymentMode == m,
                            onSelected: (val) {
                              provider.setPaymentModeFilter(val ? m : null);
                              setModalState(() {});
                            },
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'FILTER BY RECOGNIZED APP',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All Apps'),
                          selected: provider.selectedApp == null,
                          onSelected: (val) {
                            provider.setAppFilter(null);
                            setModalState(() {});
                          },
                        ),
                        ...provider.availableApps.take(12).map((a) {
                          return ChoiceChip(
                            label: Text(a),
                            selected: provider.selectedApp == a,
                            onSelected: (val) {
                              provider.setAppFilter(val ? a : null);
                              setModalState(() {});
                            },
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'FILTER BY BANK ACCOUNT',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All Banks'),
                          selected: provider.selectedBank == null,
                          onSelected: (val) {
                            provider.setBankFilter(null);
                            setModalState(() {});
                          },
                        ),
                        ...provider.availableBanks.map((b) {
                          return ChoiceChip(
                            label: Text(b),
                            selected: provider.selectedBank == b,
                            onSelected: (val) {
                              provider.setBankFilter(val ? b : null);
                              setModalState(() {});
                            },
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 28),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Apply Filters', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
