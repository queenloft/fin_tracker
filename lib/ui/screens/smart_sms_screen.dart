import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../providers/transaction_provider.dart';
import '../../data/models/smart_sms_model.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';

class SmartSmsScreen extends StatefulWidget {
  final String? initialCategory;

  const SmartSmsScreen({
    super.key,
    this.initialCategory,
  });

  @override
  State<SmartSmsScreen> createState() => _SmartSmsScreenState();
}

class _SmartSmsScreenState extends State<SmartSmsScreen> {
  String? _selectedCategory;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  IconData _iconForCategory(String category) {
    switch (category) {
      case SmartSmsModel.categoryLoanEnquiry:
        return Icons.account_balance_rounded;
      case SmartSmsModel.categoryCreditCardBill:
        return Icons.credit_card_rounded;
      case SmartSmsModel.categoryInvestmentPf:
        return Icons.trending_up_rounded;
      case SmartSmsModel.categoryTravelBooking:
        return Icons.flight_takeoff_rounded;
      case SmartSmsModel.categoryOrderDelivery:
        return Icons.local_shipping_rounded;
      case SmartSmsModel.categoryUtilityInsurance:
        return Icons.receipt_long_rounded;
      case SmartSmsModel.categoryBankMandate:
      default:
        return Icons.verified_user_rounded;
    }
  }

  Color _colorForCategory(String category) {
    switch (category) {
      case SmartSmsModel.categoryLoanEnquiry:
        return const Color(0xFFF59E0B);
      case SmartSmsModel.categoryCreditCardBill:
        return const Color(0xFFEC4899);
      case SmartSmsModel.categoryInvestmentPf:
        return const Color(0xFF10B981);
      case SmartSmsModel.categoryTravelBooking:
        return const Color(0xFF3B82F6);
      case SmartSmsModel.categoryOrderDelivery:
        return const Color(0xFF8B5CF6);
      case SmartSmsModel.categoryUtilityInsurance:
        return const Color(0xFF06B6D4);
      case SmartSmsModel.categoryBankMandate:
      default:
        return const Color(0xFF6366F1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<TransactionProvider>();

    final timeFiltered = provider.filteredSmartSms;
    final allHistory = provider.allSmartSms;

    // Apply category + search filter on timeFiltered
    var displayed = timeFiltered.where((item) {
      if (_selectedCategory != null && item.category != _selectedCategory) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return item.title.toLowerCase().contains(q) ||
            item.subtitle.toLowerCase().contains(q) ||
            item.body.toLowerCase().contains(q) ||
            item.sender.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    // Count in all history for fallback notice if current time range has 0
    final allMatchingCategoryCount = allHistory.where((item) {
      if (_selectedCategory != null && item.category != _selectedCategory) {
        return false;
      }
      return true;
    }).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selectedCategory == SmartSmsModel.categoryLoanEnquiry
              ? 'Loan Enquiries & Bureau'
              : 'Useful Categorized SMS',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Rescan SMS & RCS',
            icon: provider.isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
            onPressed: provider.isSyncing
                ? null
                : () => provider.syncFromSMS(limit: 250),
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Time Period Selector (Synced with Home Screen)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildTimeChip(provider, 'Today', DateRangeType.today, isDark),
                  const SizedBox(width: 8),
                  _buildTimeChip(provider, '7 Days', DateRangeType.week, isDark),
                  const SizedBox(width: 8),
                  _buildTimeChip(provider, '30 Days', DateRangeType.month, isDark),
                  const SizedBox(width: 8),
                  _buildTimeChip(provider, '6 Months', DateRangeType.sixMonths, isDark),
                  const SizedBox(width: 8),
                  _buildTimeChip(provider, '1 Year', DateRangeType.year, isDark),
                  const SizedBox(width: 8),
                  _buildTimeChip(provider, 'All Time', DateRangeType.all, isDark),
                ],
              ),
            ),
          ),

          // 2. Category Selector Pills
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildCategoryPill(
                    label: 'All (${timeFiltered.length})',
                    category: null,
                    color: AppColors.primaryPurple,
                    icon: Icons.inbox_rounded,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  ...SmartSmsModel.allCategories.map((cat) {
                    final count = timeFiltered.where((s) => s.category == cat).length;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _buildCategoryPill(
                        label: '$cat ($count)',
                        category: cat,
                        color: _colorForCategory(cat),
                        icon: _iconForCategory(cat),
                        isDark: isDark,
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

          // 3. Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: 'Search lender, CIBIL, bank, PNR, order, policy...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                isDense: true,
                filled: true,
                fillColor: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.04),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // 4. Summary Banner
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    (_selectedCategory != null
                            ? _colorForCategory(_selectedCategory!)
                            : AppColors.primaryPurple)
                        .withOpacity(0.18),
                    (_selectedCategory != null
                            ? _colorForCategory(_selectedCategory!)
                            : AppColors.primaryPurple)
                        .withOpacity(0.06),
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: (_selectedCategory != null
                          ? _colorForCategory(_selectedCategory!)
                          : AppColors.primaryPurple)
                      .withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _selectedCategory != null
                        ? _iconForCategory(_selectedCategory!)
                        : Icons.auto_awesome_rounded,
                    color: _selectedCategory != null
                        ? _colorForCategory(_selectedCategory!)
                        : AppColors.primaryPurple,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Showing ${displayed.length} ${_selectedCategory ?? "Useful SMS"} for selected time period',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  if (provider.dateRangeType != DateRangeType.all &&
                      allMatchingCategoryCount > displayed.length)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => provider.setDateRange(DateRangeType.all),
                      child: Text(
                        'View All ($allMatchingCategoryCount)',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 5. Message List
          Expanded(
            child: displayed.isEmpty
                ? _buildEmptyState(provider, allMatchingCategoryCount, isDark)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: displayed.length,
                    itemBuilder: (context, index) {
                      final item = displayed[index];
                      return _buildSmartSmsCard(context, item, isDark);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeChip(
    TransactionProvider provider,
    String label,
    DateRangeType type,
    bool isDark,
  ) {
    final isSelected = provider.dateRangeType == type;
    return GestureDetector(
      onTap: () => provider.setDateRange(type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryPurple
              : (isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected
                ? Colors.white
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryPill({
    required String label,
    required String? category,
    required Color color,
    required IconData icon,
    required bool isDark,
  }) {
    final isSelected = _selectedCategory == category;
    return GestureDetector(
      onTap: () => setState(() => _selectedCategory = category),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? color : color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : color.withOpacity(0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : color,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white : Colors.black87),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    TransactionProvider provider,
    int allHistoryCount,
    bool isDark,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _selectedCategory == SmartSmsModel.categoryLoanEnquiry
                  ? Icons.account_balance_rounded
                  : Icons.mark_chat_read_rounded,
              size: 54,
              color: Colors.grey.withOpacity(0.5),
            ),
            const SizedBox(height: 14),
            Text(
              _selectedCategory == SmartSmsModel.categoryLoanEnquiry
                  ? 'No Loan Enquiries in Selected Time'
                  : 'No Useful SMS in Selected Time',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              allHistoryCount > 0
                  ? 'Found $allHistoryCount matching messages across your full SMS/RCS history.'
                  : 'Tap Sync to scan your inbox for Loan Enquiries, CIBIL checks, Credit Card bills, Travel PNRs, Orders & PF updates.',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (allHistoryCount > 0 && provider.dateRangeType != DateRangeType.all)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryPurple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => provider.setDateRange(DateRangeType.all),
                icon: const Icon(Icons.history_rounded, size: 18),
                label: Text('Show All $allHistoryCount Messages'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmartSmsCard(
    BuildContext context,
    SmartSmsModel item,
    bool isDark,
  ) {
    final color = _colorForCategory(item.category);
    final icon = _iconForCategory(item.category);
    final formattedDate = DateFormat('dd MMM yyyy, hh:mm a').format(item.dateTime);

    return GestureDetector(
      onTap: () => _showFullMessageSheet(context, item, color, icon),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF161925) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: color.withOpacity(0.25),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.2 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              item.source,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.category} • ${item.sender}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white60 : Colors.black54,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.amount != null && item.amount! > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      CurrencyFormatter.formatCompact(item.amount!),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              item.subtitle,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: isDark ? Colors.white.withOpacity(0.85) : Colors.black87,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formattedDate,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
                if (item.referenceId != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Ref: ${item.referenceId}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showFullMessageSheet(
    BuildContext context,
    SmartSmsModel item,
    Color color,
    IconData icon,
  ) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withOpacity(0.15),
                    child: Icon(icon, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${item.category} • Sender: ${item.sender} (${item.source})',
                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy Text',
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: item.body));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Message copied to clipboard')),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SelectableText(
                  item.body,
                  style: const TextStyle(fontSize: 13.5, height: 1.45),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    DateFormat('dd MMM yyyy, hh:mm a').format(item.dateTime),
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  if (item.amount != null && item.amount! > 0)
                    Text(
                      'Amount: ${CurrencyFormatter.format(item.amount!)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}
