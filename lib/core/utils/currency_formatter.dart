import 'package:intl/intl.dart';

class CurrencyFormatter {
  static final NumberFormat _indianFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final NumberFormat _indianFormatNoSymbol = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '',
    decimalDigits: 2,
  );

  // Format in concise denomination (k, L, Cr) everywhere so digits are never cut off
  static String format(dynamic amount, {bool forceFull = false}) {
    if (amount == null) return '₹0';
    final double numAmount = (amount is num)
        ? amount.toDouble()
        : (double.tryParse(amount.toString()) ?? 0.0);

    if (forceFull) {
      return _indianFormat.format(numAmount);
    }

    final abs = numAmount.abs();
    final sign = numAmount < 0 ? '-' : '';

    if (abs >= 10000000) {
      // Crores
      final val = abs / 10000000;
      final formatted = val >= 10 ? val.toStringAsFixed(1) : val.toStringAsFixed(2);
      return '$sign₹${_cleanTrailingZeros(formatted)}Cr';
    } else if (abs >= 100000) {
      // Lakhs
      final val = abs / 100000;
      final formatted = val >= 10 ? val.toStringAsFixed(1) : val.toStringAsFixed(2);
      return '$sign₹${_cleanTrailingZeros(formatted)}L';
    } else if (abs >= 1000) {
      // Thousands (k)
      final val = abs / 1000;
      final formatted = val >= 10 ? val.toStringAsFixed(1) : val.toStringAsFixed(2);
      return '$sign₹${_cleanTrailingZeros(formatted)}k';
    } else {
      return '$sign₹${abs.toStringAsFixed(abs.truncateToDouble() == abs ? 0 : 2)}';
    }
  }

  static String _cleanTrailingZeros(String val) {
    if (val.contains('.')) {
      val = val.replaceAll(RegExp(r'0+$'), '');
      val = val.replaceAll(RegExp(r'\.$'), '');
    }
    return val;
  }

  // Format amount without symbol: 1,234.56
  static String formatWithoutSymbol(double amount) {
    return _indianFormatNoSymbol.format(amount).trim();
  }

  // Format in compact form: ₹1.2k, ₹1.5L, ₹1.2Cr
  static String formatCompact(dynamic amount) {
    return format(amount);
  }

  // Format with sign prefix for income/expense
  static String formatWithSign(double amount, bool isCredit) {
    final formatted = format(amount.abs());
    return isCredit ? '+$formatted' : '-$formatted';
  }

  // Parse currency string to double
  static double? parse(String amountStr) {
    try {
      final cleanStr = amountStr
          .replaceAll('₹', '')
          .replaceAll('Rs.', '')
          .replaceAll('Rs', '')
          .replaceAll('INR', '')
          .replaceAll(',', '')
          .trim();

      return double.parse(cleanStr);
    } catch (e) {
      return null;
    }
  }

  // Format percentage
  static String formatPercentage(double percentage) {
    return '${percentage.toStringAsFixed(1)}%';
  }
}
