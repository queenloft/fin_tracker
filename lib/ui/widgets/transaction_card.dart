import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/transaction_provider.dart';
import '../../data/models/transaction_model.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_utils.dart' as app_date_utils;

class TransactionCard extends StatelessWidget {
  final TransactionModel transaction;
  final VoidCallback? onTap;

  const TransactionCard({
    super.key,
    required this.transaction,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final categoryIcon = AppConstants.categoryIcons[transaction.category] ?? Icons.category_rounded;
    final categoryColor = AppConstants.categoryColors[transaction.category] ?? const Color(0xFF6366F1);
    final isWaste = transaction.isUselessSpend() && !transaction.isCredit;
    final mode = transaction.paymentMode;
    final last4 = transaction.accountLast4;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.3 : 0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap ?? () => _showDetails(context, isDark),
          onLongPress: () {
            HapticFeedback.mediumImpact();
            _showDetails(context, isDark);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                // Category / App Icon
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: categoryColor.withOpacity(isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    categoryIcon,
                    color: categoryColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),

                // Description, Category & Badges
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              transaction.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                letterSpacing: -0.2,
                                color: isDark ? Colors.white : const Color(0xFF080C14),
                              ),
                            ),
                          ),
                          if (isWaste) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444).withOpacity(isDark ? 0.2 : 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Waste',
                                style: TextStyle(
                                  color: Color(0xFFEF4444),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              transaction.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                          if (transaction.bankName.isNotEmpty && transaction.bankName != 'Unknown') ...[
                            Text(
                              ' • ',
                              style: TextStyle(
                                color: isDark ? const Color(0xFF64748B) : const Color(0xFFCBD5E1),
                              ),
                            ),
                            Text(
                              last4 != null ? '${transaction.bankName} ..$last4' : transaction.bankName,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
                              ),
                            ),
                          ],
                          if (mode.isNotEmpty && mode != 'Bank') ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white : const Color(0xFF0F172A)).withOpacity(0.07),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                mode,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // Amount & Date
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      transaction.isCredit
                          ? '+${CurrencyFormatter.format(transaction.amount)}'
                          : '-${CurrencyFormatter.format(transaction.amount)}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: transaction.category == AppConstants.categoryTransfer
                            ? const Color(0xFF6366F1)
                            : (transaction.isCredit
                                ? const Color(0xFF10B981)
                                : (isDark ? Colors.white : const Color(0xFF080C14))),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      app_date_utils.DateUtils.formatRelativeDate(transaction.dateTime),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                        fontWeight: FontWeight.w500,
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

  void _showDetails(BuildContext context, bool isDark) {
    bool applyToAllFromMerchant = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final utr = transaction.utrNumber;
            final last4 = transaction.accountLast4;
            final postBal = transaction.postTransactionBalance;
            final mode = transaction.paymentMode;

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.86,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF131B2E) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(
                  color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0),
                  width: 1,
                ),
              ),
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                    Center(
                      child: Column(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: (AppConstants.categoryColors[transaction.category] ?? Colors.grey)
                                  .withOpacity(isDark ? 0.25 : 0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(
                              AppConstants.categoryIcons[transaction.category] ?? Icons.category_rounded,
                              color: AppConstants.categoryColors[transaction.category] ?? Colors.grey,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            transaction.isCredit
                                ? '+${CurrencyFormatter.format(transaction.amount)}'
                                : '-${CurrencyFormatter.format(transaction.amount)}',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: transaction.isCredit
                                  ? const Color(0xFF10B981)
                                  : (isDark ? Colors.white : const Color(0xFF080C14)),
                            ),
                          ),
                          const SizedBox(height: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _showEditMerchantDialog(context, sheetCtx, isDark),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      transaction.description,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: isDark ? Colors.white : const Color(0xFF080C14),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.edit_rounded,
                                    size: 14,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Divider(color: isDark ? const Color(0x22FFFFFF) : const Color(0xFFE2E8F0)),
                    const SizedBox(height: 8),
                    _buildDetailRow('Category', transaction.category, isDark),
                    _buildDetailRow(
                      'Date & Time',
                      app_date_utils.DateUtils.formatDateTime(transaction.dateTime),
                      isDark,
                    ),
                    _buildDetailRow(
                      'Bank / Source',
                      last4 != null ? '${transaction.bankName} (A/c ..$last4)' : transaction.bankName,
                      isDark,
                    ),
                    _buildDetailRow('Payment Mode', mode, isDark),
                    if (utr != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'UTR / Ref No.',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            ),
                            GestureDetector(
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: utr));
                                HapticFeedback.lightImpact();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Copied Reference ID: $utr'),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    utr,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF6366F1),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.copy_rounded, size: 13, color: Color(0xFF6366F1)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (postBal != null)
                      _buildDetailRow(
                        'Balance After Txn',
                        CurrencyFormatter.format(postBal),
                        isDark,
                      ),
                    _buildDetailRow(
                      'Type',
                      transaction.isCredit ? 'Income (Credit)' : 'Expense (Debit)',
                      isDark,
                    ),
                    if (transaction.isUselessSpend() && !transaction.isCredit)
                      _buildDetailRow(
                        'Classification',
                        'Discretionary / Waste of Money',
                        isDark,
                        isAlert: true,
                      ),
                    const SizedBox(height: 16),

                    // Interactive Category Switcher
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'CHANGE CATEGORY',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark ? const Color(0xFF94A3B8) : Colors.grey,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: Checkbox(
                                value: applyToAllFromMerchant,
                                activeColor: const Color(0xFF6366F1),
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                onChanged: (val) {
                                  setSheetState(() {
                                    applyToAllFromMerchant = val ?? false;
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Apply to all from payee',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: AppConstants.allCategories.map((cat) {
                          final isSelected = transaction.category == cat;
                          final catColor = AppConstants.categoryColors[cat] ?? const Color(0xFF6366F1);
                          final catIcon = AppConstants.categoryIcons[cat] ?? Icons.category_rounded;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: isSelected,
                              avatar: Icon(
                                catIcon,
                                size: 15,
                                color: isSelected ? Colors.white : catColor,
                              ),
                              label: Text(
                                cat,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isSelected
                                      ? Colors.white
                                      : (isDark ? Colors.white : const Color(0xFF0F172A)),
                                ),
                              ),
                              selectedColor: const Color(0xFF6366F1),
                              backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                              onSelected: (selected) async {
                                if (!selected || isSelected) return;
                                HapticFeedback.selectionClick();
                                final tp = context.read<TransactionProvider>();
                                if (applyToAllFromMerchant) {
                                  final count = await tp.batchUpdateCategoryForMerchant(
                                    transaction.description,
                                    cat,
                                  );
                                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Updated $count transaction(s) for "${transaction.description}" to $cat',
                                        ),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                } else {
                                  await tp.updateTransaction(transaction.copyWith(category: cat));
                                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Moved to $cat'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                }
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'RAW SMS BODY',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark ? const Color(0xFF94A3B8) : Colors.grey,
                            letterSpacing: 0.8,
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: transaction.rawSms));
                            HapticFeedback.lightImpact();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Raw SMS copied to clipboard'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.copy_rounded, size: 13, color: Color(0xFF6366F1)),
                              SizedBox(width: 4),
                              Text(
                                'Copy SMS',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF6366F1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF080C14) : const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? const Color(0x22FFFFFF) : Colors.grey[200]!,
                        ),
                      ),
                      child: Text(
                        transaction.rawSms,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? const Color(0xFFCBD5E1) : Colors.grey[700],
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Action Buttons Row (Self Transfer Toggle + Delete)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF6366F1),
                              side: const BorderSide(color: Color(0xFF6366F1)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                            ),
                            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                            label: Text(
                              transaction.category == AppConstants.categoryTransfer
                                  ? 'Unmark Transfer'
                                  : 'Mark Self Transfer',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                            onPressed: () async {
                              final tp = context.read<TransactionProvider>();
                              final newCat = transaction.category == AppConstants.categoryTransfer
                                  ? AppConstants.categoryOther
                                  : AppConstants.categoryTransfer;
                              await tp.updateTransaction(transaction.copyWith(category: newCat));
                              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFEF4444).withOpacity(0.15),
                            foregroundColor: const Color(0xFFEF4444),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          tooltip: 'Delete Transaction',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () async {
                            final tp = context.read<TransactionProvider>();
                            await tp.deleteTransaction(transaction.id);
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Transaction deleted'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showEditMerchantDialog(BuildContext parentContext, BuildContext sheetCtx, bool isDark) {
    final controller = TextEditingController(text: transaction.description);
    showDialog(
      context: parentContext,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF131B2E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Edit Merchant / Payee',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Merchant or Note',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newDesc = controller.text.trim();
              if (newDesc.isNotEmpty) {
                await parentContext.read<TransactionProvider>().updateTransaction(
                      transaction.copyWith(description: newDesc),
                    );
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                if (sheetCtx.mounted) Navigator.pop(sheetCtx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, bool isDark, {bool isAlert = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isAlert
                    ? const Color(0xFFEF4444)
                    : (isDark ? Colors.white : const Color(0xFF080C14)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
