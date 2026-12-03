import '../core/constants/app_constants.dart';
import '../data/models/transaction_model.dart';

class CategorizationService {
  // Categorize a transaction based on description, merchant, and raw SMS
  String categorizeTransaction({
    required String description,
    required String merchant,
    required bool isCredit,
    String? rawSms,
  }) {
    final lowerDescription = description.toLowerCase();
    final lowerMerchant = merchant.toLowerCase();
    final lowerRaw = (rawSms ?? '').toLowerCase();
    final combinedText = '$lowerDescription $lowerMerchant $lowerRaw';

        // Self-transfer / internal movement detection
    if (combinedText.contains('self transfer') ||
        combinedText.contains('to own a/c') ||
        combinedText.contains('to self') ||
        combinedText.contains('transfer to self') ||
        combinedText.contains('from own a/c') ||
        combinedText.contains('linked account') ||
        combinedText.contains('internal transfer')) {
      return AppConstants.categoryTransfer;
    }

    // Special handling for credit transactions
    if (isCredit) {
      // Check for salary keywords
      if (_containsAnyKeyword(combinedText, AppConstants.merchantKeywords[AppConstants.categorySalary] ?? [])) {
        return AppConstants.categorySalary;
      }
      
      // Check for refund keywords
      if (_containsAnyKeyword(combinedText, AppConstants.merchantKeywords[AppConstants.categoryRefund] ?? [])) {
        return AppConstants.categoryRefund;
      }
      
      // Check for investment returns
      if (_containsAnyKeyword(combinedText, AppConstants.merchantKeywords[AppConstants.categoryInvestment] ?? [])) {
        return AppConstants.categoryInvestment;
      }
      
      // Default for other credits
      return AppConstants.categoryOther;
    }

    // For debit transactions, check each category
    for (final entry in AppConstants.merchantKeywords.entries) {
      final category = entry.key;
      final keywords = entry.value;

      if (_containsAnyKeyword(combinedText, keywords)) {
        return category;
      }
    }

    // Default category
    return AppConstants.categoryOther;
  }

  // Normalize category from AI or external input to standard AppConstants categories
  String normalizeCategory(String rawCategory) {
    final clean = rawCategory.trim().toLowerCase();
    
    // Exact match check
    for (final cat in AppConstants.allCategories) {
      if (cat.toLowerCase() == clean) return cat;
    }

    // Synonym & substring mapping
    if (clean.contains('food') || clean.contains('dining') || clean.contains('restaurant') || clean.contains('cafe') || clean.contains('swiggy') || clean.contains('zomato')) {
      return AppConstants.categoryFood;
    }
    if (clean.contains('grocer') || clean.contains('supermarket') || clean.contains('mart') || clean.contains('blinkit') || clean.contains('zepto') || clean.contains('instamart')) {
      return AppConstants.categoryGroceries;
    }
    if (clean.contains('transport') || clean.contains('travel') || clean.contains('cab') || clean.contains('ride') || clean.contains('fuel') || clean.contains('petrol') || clean.contains('uber') || clean.contains('ola') || clean.contains('toll')) {
      return AppConstants.categoryTransport;
    }
    if (clean.contains('shop') || clean.contains('cloth') || clean.contains('store') || clean.contains('amazon') || clean.contains('flipkart') || clean.contains('myntra')) {
      return AppConstants.categoryShopping;
    }
    if (clean.contains('bill') || clean.contains('utilit') || clean.contains('recharge') || clean.contains('electricity') || clean.contains('water') || clean.contains('gas') || clean.contains('broadband')) {
      return AppConstants.categoryBills;
    }
    if (clean.contains('emi') || clean.contains('loan') || clean.contains('credit card bill') || clean.contains('installment')) {
      return AppConstants.categoryEMI;
    }
    if (clean.contains('rent')) {
      return AppConstants.categoryRent;
    }
    if (clean.contains('salary') || clean.contains('wage') || clean.contains('payroll')) {
      return AppConstants.categorySalary;
    }
    if (clean.contains('entertain') || clean.contains('movie') || clean.contains('cinema') || clean.contains('pvr') || clean.contains('theatre') || clean.contains('gaming')) {
      return AppConstants.categoryEntertainment;
    }
    if (clean.contains('subscript') || clean.contains('streaming') || clean.contains('netflix') || clean.contains('spotify') || clean.contains('prime') || clean.contains('hotstar')) {
      return AppConstants.categorySubscriptions;
    }
    if (clean.contains('health') || clean.contains('medic') || clean.contains('pharma') || clean.contains('hospital') || clean.contains('doctor') || clean.contains('clinic')) {
      return AppConstants.categoryHealth;
    }
    if (clean.contains('educat') || clean.contains('school') || clean.contains('college') || clean.contains('course') || clean.contains('tuition') || clean.contains('fee')) {
      return AppConstants.categoryEducation;
    }
    if (clean.contains('invest') || clean.contains('mutual fund') || clean.contains('stock') || clean.contains('sip') || clean.contains('zerodha') || clean.contains('groww')) {
      return AppConstants.categoryInvestment;
    }
    if (clean.contains('refund') || clean.contains('cashback') || clean.contains('reversal')) {
      return AppConstants.categoryRefund;
    }

    return AppConstants.categoryOther;
  }

  // Check if text contains any of the keywords
  bool _containsAnyKeyword(String text, List<String> keywords) {
    for (final keyword in keywords) {
      if (text.contains(keyword.toLowerCase())) {
        return true;
      }
    }
    return false;
  }

  // Check if a category is considered "useless spend"
  bool isUselessSpend(String category) {
    return AppConstants.uselessSpendCategories.contains(category);
  }

  // Calculate useless spend percentage
  double getUselessSpendPercentage(List<TransactionModel> transactions) {
    if (transactions.isEmpty) return 0.0;

    final expenses = transactions.where((t) => !t.isCredit).toList();
    if (expenses.isEmpty) return 0.0;

    final totalExpense = expenses.fold<double>(
      0.0,
      (sum, t) => sum + t.amount,
    );

    final uselessExpense = expenses
        .where((t) => isUselessSpend(t.category))
        .fold<double>(0.0, (sum, t) => sum + t.amount);

    return (uselessExpense / totalExpense) * 100;
  }

  // Get total useless spends
  double getTotalUselessSpends(List<TransactionModel> transactions) {
    return transactions
        .where((t) => !t.isCredit && isUselessSpend(t.category))
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  // Get category breakdown
  Map<String, double> getCategoryBreakdown(List<TransactionModel> transactions) {
    final breakdown = <String, double>{};

    for (final transaction in transactions) {
      if (!transaction.isCredit) {
        breakdown[transaction.category] = 
            (breakdown[transaction.category] ?? 0.0) + transaction.amount;
      }
    }

    return breakdown;
  }

  // Get top spending category
  String? getTopSpendingCategory(List<TransactionModel> transactions) {
    final breakdown = getCategoryBreakdown(transactions);
    
    if (breakdown.isEmpty) return null;

    var topCategory = breakdown.keys.first;
    var maxAmount = breakdown[topCategory]!;

    for (final entry in breakdown.entries) {
      if (entry.value > maxAmount) {
        maxAmount = entry.value;
        topCategory = entry.key;
      }
    }

    return topCategory;
  }

  // Recategorize a transaction (for manual corrections)
  String recategorizeTransaction(String newCategory) {
    // Validate category
    if (AppConstants.allCategories.contains(newCategory)) {
      return newCategory;
    }
    return AppConstants.categoryOther;
  }
}
