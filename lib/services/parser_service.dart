import 'package:uuid/uuid.dart';
import '../data/models/transaction_model.dart';
import '../data/models/credit_card_bill_model.dart';
import '../core/constants/app_constants.dart';
import '../core/constants/sms_patterns.dart';
import 'categorization_service.dart';

class ParserService {
  static const String _numPattern =
      r'(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)';

  /// Extracts account last 4 digits (e.g. A/c XX1234, a/c ending 5678, card **4321)
  static String? extractAccountLast4(String smsBody) {
    try {
      final clean = SmsPatterns.cleanRichFormatting(smsBody);
      final patterns = [
        RegExp(
          r'(?:a/c|ac|acct|account|card|ending(?:\s+with)?)\s*(?:no\.?)?\s*(?:ending\s*)?[*xX#.\-]*(\d{4})\b',
          caseSensitive: false,
        ),
        RegExp(r'(?:[*xX]{2,}|\.\.)(\d{4})\b'),
      ];
      for (final p in patterns) {
        final match = p.firstMatch(clean);
        if (match != null && match.group(1) != null) {
          return match.group(1);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Extracts available balance from bank SMS/RCS (e.g., "Avl Bal: Rs. 1,45,230.50", "Bal INR 12,500.00")
  static double? extractAvailableBalance(String smsBody) {
    try {
      final cleanBody = SmsPatterns.cleanRichFormatting(smsBody);
      final patterns = [
        // "Avl Bal Rs. 45,000.00", "Available Bal: INR 10,000", "Updated Bal: Rs 5,000"
        RegExp(
          r'(?:avl(?:\.|\s+)?bal(?:ance)?|available\s+bal(?:ance)?|clear\s+bal(?:ance)?|updated\s+bal(?:ance)?|ac\s+bal(?:ance)?|eff(?:\.|\s+)?avail(?:able)?\s+bal(?:ance)?)\s*(?:is|:|-)?\s*(?:rs\.?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
          caseSensitive: false,
        ),
        // "Bal Rs 25,000", "Bal: INR 12000.50"
        RegExp(
          r'\bbal(?:ance)?\s*(?:is|:|-)?\s*(?:rs\.?|inr|₹)\s*([0-9,]+(?:\.[0-9]{1,2})?)',
          caseSensitive: false,
        ),
        // "Bal: 15,000.00 Cr" or "Bal: 15,000.00"
        RegExp(
          r'\bbal(?:ance)?\s*:\s*(?:rs\.?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
          caseSensitive: false,
        ),
        // "Total Avail.Bal: INR 50,000"
        RegExp(
          r'total\s+avail(?:\.|\s+)?bal(?:ance)?\s*(?:is|:|-)?\s*(?:rs\.?|inr|₹)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
          caseSensitive: false,
        ),
      ];

      for (final p in patterns) {
        final match = p.firstMatch(cleanBody);
        if (match != null && match.group(1) != null) {
          final clean = match.group(1)!.replaceAll(',', '').trim();
          final val = double.tryParse(clean);
          if (val != null && val >= 0 && val < 1000000000) {
            return val;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Extracts 12-digit UPI Ref / UTR number or transaction reference ID from SMS/RCS/Email
  static String? extractUtrOrRef(String smsBody) {
    try {
      final cleanBody = SmsPatterns.cleanRichFormatting(smsBody);
      final patterns = [
        // "UPI Ref No 412345678901", "Ref No. 412345678901", "UTR: 412345678901", "RRN 412345678901"
        RegExp(
          r'(?:upi\s*ref(?:\s*no\.?)?|ref(?:\s*no\.?|\s*id)?|utr(?:\s*no\.?)?|rrn|txn\s*(?:id|ref\.?)|reference\s*(?:no\.?|id|number))\s*[:#-]?\s*([A-Za-z0-9]{8,22})\b',
          caseSensitive: false,
        ),
        // "UPI/412345678901" or "UPI:412345678901" or "UPI-412345678901"
        RegExp(
          r'\bUPI[/:-](?:P2M/|P2A/|P2P/)?(\d{10,12})\b',
          caseSensitive: false,
        ),
      ];

      for (final p in patterns) {
        final match = p.firstMatch(cleanBody);
        if (match != null && match.group(1) != null) {
          final ref = match.group(1)!.trim();
          // Ensure it contains at least 6 digits so we don't match words
          if (RegExp(r'\d{6,}').hasMatch(ref)) {
            return ref;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Infers the payment method/channel from the raw SMS and bank/source name
  static String extractPaymentMode(String rawSms, String bankName) {
    final lower = SmsPatterns.cleanRichFormatting(rawSms).toLowerCase();
    final lowerBank = bankName.toLowerCase();

    if (lower.contains('manual entry') || lowerBank == 'cash') {
      return 'Cash';
    }
    if (lower.contains('autopay') ||
        lower.contains('auto-debit') ||
        lower.contains('autodebit') ||
        lower.contains('e-mandate') ||
        lower.contains('emandate') ||
        lower.contains('nach') ||
        lower.contains('ecs')) {
      return 'AutoPay';
    }
    if (lower.contains('atm') || lower.contains('cash withdrawal')) {
      return 'ATM';
    }
    if (lower.contains('upi') ||
        lower.contains('vpa') ||
        RegExp(r'[a-z0-9.\-_]+@[a-z]+').hasMatch(lower) ||
        lowerBank.contains('gpay') ||
        lowerBank.contains('google') ||
        lowerBank.contains('phonepe') ||
        lowerBank.contains('paytm')) {
      return 'UPI';
    }
    if (lower.contains('credit card') ||
        lower.contains('cc ending') ||
        lower.contains('cc xx') ||
        lowerBank.contains('onecard') ||
        lowerBank.contains('cred')) {
      return 'Credit Card';
    }
    if (lower.contains('debit card') ||
        lower.contains('dc ending') ||
        lower.contains('pos ') ||
        lower.contains('card ending') ||
        lower.contains('card xx') ||
        lower.contains('card no')) {
      return 'Card';
    }
    if (lower.contains('neft') ||
        lower.contains('imps') ||
        lower.contains('rtgs') ||
        lower.contains('ft ')) {
      return 'Bank Transfer';
    }
    return 'Bank';
  }

  final CategorizationService _categorizationService = CategorizationService();
  final Uuid _uuid = const Uuid();

  /// Parses Credit Card Bill / Statement / Due-Date Alerts from SMS, RCS, or Gmail
  CreditCardBillModel? parseCreditCardBill({
    required String text,
    required String sender,
    required DateTime receivedDate,
    String source = 'SMS',
  }) {
    final clean = SmsPatterns.cleanRichFormatting(text);
    final lower = clean.toLowerCase();

    // Must mention credit card / card statement / bill due
    final isCardBillContext = (lower.contains('credit card') ||
            lower.contains('card statement') ||
            lower.contains('cc statement') ||
            lower.contains('card ending') ||
            lower.contains('card xx') ||
            lower.contains('onecard') ||
            lower.contains('sbi card') ||
            lower.contains('hdfc bank credit card') ||
            lower.contains('icici bank credit card') ||
            lower.contains('axis bank credit card')) &&
        (lower.contains('total amount due') ||
            lower.contains('total due') ||
            lower.contains('amt due') ||
            lower.contains('amount due') ||
            lower.contains('bill of') ||
            lower.contains('statement is generated') ||
            lower.contains('statement generated') ||
            lower.contains('due date') ||
            lower.contains('due on') ||
            lower.contains('pay by'));

    if (!isCardBillContext) return null;

    // Avoid treating a completed credit card spend ("spent Rs 500 on Credit Card") as a bill statement
    if ((lower.contains('spent on') ||
            lower.contains('spent at') ||
            lower.contains('used for') ||
            lower.contains('txn of')) &&
        !lower.contains('total due') &&
        !lower.contains('total amount due') &&
        !lower.contains('minimum due') &&
        !lower.contains('min due') &&
        !lower.contains('due date')) {
      return null;
    }

    // Extract Total Amount Due
    double? totalDue;
    final totalDuePatterns = [
      RegExp(
        r'(?:total\s*(?:amount|amt)?\s*due|total\s*outstanding|bill\s*amount|statement\s*amount|amount\s*payable|payment\s*due\s*of)\s*(?:is|:|-|of)?\s*(?:Rs\.?|INR|₹)?\s*' +
            _numPattern,
        caseSensitive: false,
      ),
      RegExp(
        r'(?:Rs\.?|INR|₹)\s*' +
            _numPattern +
            r'\s*(?:is\s+due|due\s+on|for\s+your\s+.*credit\s+card)',
        caseSensitive: false,
      ),
    ];

    for (final p in totalDuePatterns) {
      final m = p.firstMatch(clean);
      if (m != null && m.group(1) != null) {
        totalDue = SmsPatterns.parseAmount(m.group(1)!);
        if (totalDue != null && totalDue > 0) break;
      }
    }

    // Fallback: first currency amount in the message
    totalDue ??= _extractAmount(clean);
    if (totalDue == null || totalDue <= 0) return null;

    // Extract Minimum Amount Due (optional)
    double? minDue;
    final minDuePattern = RegExp(
      r'(?:min(?:imum)?\s*(?:amount|amt)?\s*due|mad)\s*(?:is|:|-|of)?\s*(?:Rs\.?|INR|₹)?\s*' +
          _numPattern,
      caseSensitive: false,
    );
    final minMatch = minDuePattern.firstMatch(clean);
    if (minMatch != null && minMatch.group(1) != null) {
      minDue = SmsPatterns.parseAmount(minMatch.group(1)!);
    }

    // Extract Due Date
    DateTime? dueDate = _extractDueDate(clean, receivedDate);
    dueDate ??= receivedDate.add(const Duration(days: 15));

    // Extract Bank & Card Last 4
    var bankName = _detectBank(sender);
    if (bankName == 'Unknown') {
      bankName = _detectBank(clean);
    }
    if (bankName == 'Unknown') {
      bankName = 'Credit Card';
    }

    final last4 = extractAccountLast4(clean) ?? 'Card';
    final idKey = '${bankName}_${last4}_${dueDate.year}_${dueDate.month}_${dueDate.day}';

    return CreditCardBillModel(
      id: idKey,
      bankName: bankName,
      cardLast4: last4,
      totalAmountDue: totalDue,
      minAmountDue: minDue,
      dueDate: dueDate,
      detectedAt: receivedDate,
      isPaid: false,
      source: source,
      rawText: clean,
    );
  }

  DateTime? _extractDueDate(String text, DateTime refDate) {
    final months = {
      'jan': 1, 'january': 1,
      'feb': 2, 'february': 2,
      'mar': 3, 'march': 3,
      'apr': 4, 'april': 4,
      'may': 5,
      'jun': 6, 'june': 6,
      'jul': 7, 'july': 7,
      'aug': 8, 'august': 8,
      'sep': 9, 'sept': 9, 'september': 9,
      'oct': 10, 'october': 10,
      'nov': 11, 'november': 11,
      'dec': 12, 'december': 12,
    };

    // 1. DD-MMM-YYYY or DD MMM YYYY or DD-MMM-YY (e.g., 15-Nov-2026, 20 Nov 26, 05 Dec)
    final dmyText = RegExp(
      r'(?:due\s*(?:date|on|by)?|pay\s*(?:by|on|before))?\s*[:\-]?\s*(\d{1,2})[\s\-/](Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)(?:[\s\-/,]+(\d{2,4}))?',
      caseSensitive: false,
    );
    final m1 = dmyText.firstMatch(text);
    if (m1 != null) {
      final day = int.tryParse(m1.group(1)!) ?? 1;
      final monStr = m1.group(2)!.toLowerCase();
      final month = months[monStr] ?? months[monStr.substring(0, 3)] ?? refDate.month;
      var year = m1.group(3) != null ? (int.tryParse(m1.group(3)!) ?? refDate.year) : refDate.year;
      if (year < 100) year += 2000;
      var candidate = DateTime(year, month, day);
      if (m1.group(3) == null && candidate.isBefore(refDate.subtract(const Duration(days: 5)))) {
        candidate = DateTime(year + 1, month, day);
      }
      return candidate;
    }

    // 2. DD/MM/YYYY or DD-MM-YYYY or DD/MM/YY
    final numericDate = RegExp(
      r'(?:due\s*(?:date|on|by)|pay\s*(?:by|on|before))\s*[:\-]?\s*(\d{1,2})[-/](\d{1,2})[-/](\d{2,4})',
      caseSensitive: false,
    );
    final m2 = numericDate.firstMatch(text);
    if (m2 != null) {
      final day = int.tryParse(m2.group(1)!) ?? 1;
      final month = int.tryParse(m2.group(2)!) ?? 1;
      var year = int.tryParse(m2.group(3)!) ?? refDate.year;
      if (year < 100) year += 2000;
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return DateTime(year, month, day);
      }
    }

    return _extractDate(text);
  }

  // Main parsing method (handles SMS, Rich RCS cards, and Email text)
  TransactionModel? parseSMS({
    required String smsBody,
    required String sender,
    required DateTime receivedDate,
  }) {
    final cleanedBody = SmsPatterns.cleanRichFormatting(smsBody);

    // 1. Check if it's a transaction message
    if (!SmsPatterns.isTransactionSMS(cleanedBody)) {
      return null;
    }

    // 2. Exclude purely non-transaction marketing, statement notices, or payment requests
    final lower = cleanedBody.toLowerCase();
    if (lower.contains('can be converted into emis') ||
        lower.contains('service alert') ||
        lower.contains('emi offer') ||
        lower.contains('congratulations') ||
        lower.contains('pre-approved') ||
        lower.contains('claim reward') ||
        lower.contains('statement generated') ||
        lower.contains('statement is generated') ||
        lower.contains('total amount due') ||
        lower.contains('minimum amount due') ||
        lower.contains('maintenance alert') ||
        lower.contains('reset your password') ||
        lower.contains('reward points balance') ||
        lower.contains('has requested money') ||
        lower.contains('collect request')) {
      return null;
    }

    // 3. Extract amount
    final amount = _extractAmount(cleanedBody);
    if (amount == null || amount <= 0) {
      return null;
    }

    // Exclusion filter: exclude loan repayments, specific exclusion amounts or UPI IDs
    if (lower.contains('sakthipandy96-4@okicici') ||
        (amount == 31900.0) ||
        (amount == 31870.0)) {
      return null;
    }

    // 4. Determine if credit or debit
    final isCredit = _isCredit(cleanedBody);

    // 5. Extract merchant/description
    final description = _extractDescription(cleanedBody);

    // 6. Detect bank name
    var bankName = _detectBank(sender);
    if (bankName == 'Unknown') {
      bankName = _detectBank(cleanedBody);
    }

    // 7. Auto-categorize (using cleanedBody for full accuracy)
    final category = _categorizationService.categorizeTransaction(
      description: description,
      merchant: description,
      isCredit: isCredit,
      rawSms: cleanedBody,
    );

    // 8. Extract date from SMS (fallback to received date)
    final transactionDate = receivedDate;

    return TransactionModel(
      id: _uuid.v4(),
      dateTime: transactionDate,
      amount: amount,
      isCredit: isCredit,
      category: category,
      description: description,
      bankName: bankName,
      rawSms: smsBody,
    );
  }

  // Extract amount from SMS/RCS/Email, avoiding balance values and account numbers
  double? _extractAmount(String sms) {
    final clean = SmsPatterns.cleanRichFormatting(sms);

    // Priority 1: Patterns with debit/credit context or RCS key-value formatting
    // Supports Indian comma grouping (1,25,000.00) and international (125,000.00)
    final contextPatterns = [
      // RCS / Email key-value style: "Amount Credited: ₹15,000.00", "Credit Amount : Rs. 1,25,000"
      RegExp(
        r'(?:amount\s*(?:credited|debited|paid|received|transferred)|credit\s*amount|debit\s*amount|transaction\s*amount|txn\s*amount)\s*[:\-]?\s*(?:Rs\.?|INR|₹)?\s*' +
            _numPattern,
        caseSensitive: false,
      ),
      // "debited with Rs 450", "spent Rs. 1,200", "paid INR 250", "debited from A/c XX1234 for Rs. 500"
      RegExp(
        r'(?:debited|spent|paid|withdrawn|charged|deducted|transferred|sent)\s+(?:from\s+[^\n,.]{1,30}\s+)?(?:for|by|with|of|an\s+amount\s+of|:)?\s*(?:Rs\.?|INR|₹)\s*' +
            _numPattern,
        caseSensitive: false,
      ),
      // "credited with Rs 5,000", "credited to your A/c XX1234 with INR 1,25,000.00", "received ₹500"
      RegExp(
        r'(?:credited|received|deposited|refund(?:ed)?|salary|cashback|added)\s+(?:to\s+[^\n,.]{1,35}\s+|in\s+[^\n,.]{1,35}\s+)?(?:for|by|with|of|an\s+amount\s+of|:)?\s*(?:Rs\.?|INR|₹)\s*' +
            _numPattern,
        caseSensitive: false,
      ),
      // "₹ 1,25,000.00 credited to", "Rs. 500.00 has been credited", "INR 2,500 received"
      RegExp(
        r'(?:Rs\.?|INR|₹)\s*' +
            _numPattern +
            r'\s*(?:is\s+|has\s+been\s+|was\s+|successfully\s+)?(?:debited|spent|paid|withdrawn|credited|received|deposited|deducted|added|transferred)',
        caseSensitive: false,
      ),
      // "has a credit of Rs. 10,000", "credit alert of ₹5,000"
      RegExp(
        r'(?:credit|debit)\s+(?:alert\s+)?(?:of|for|:)\s*(?:Rs\.?|INR|₹)\s*' +
            _numPattern,
        caseSensitive: false,
      ),
    ];

    for (final pattern in contextPatterns) {
      final match = pattern.firstMatch(clean);
      if (match != null) {
        final amountStr = match.group(1);
        if (amountStr != null) {
          final amt = SmsPatterns.parseAmount(amountStr);
          if (amt != null && amt > 0) return amt;
        }
      }
    }

    // Priority 2: Generic currency prefix, but exclude if preceded by "bal", "balance", "limit"
    final regexCurrency = RegExp(
      r'(?:Rs\.?|INR|₹)\s*:?\s*' + _numPattern,
      caseSensitive: false,
    );
    for (final match in regexCurrency.allMatches(clean)) {
      final start = match.start;
      final prefix = clean.substring(start > 28 ? start - 28 : 0, start).toLowerCase();
      // Skip if this amount is available balance or limit
      if (prefix.contains('bal') ||
          prefix.contains('balance') ||
          prefix.contains('limit') ||
          prefix.contains('available') ||
          prefix.contains('avl')) {
        continue;
      }
      final amountStr = match.group(1);
      if (amountStr != null) {
        final amt = SmsPatterns.parseAmount(amountStr);
        if (amt != null && amt > 0) return amt;
      }
    }

    // Priority 3: Any amount followed by currency keyword
    final postfixRegex = RegExp(
      _numPattern + r'\s*(?:INR|Rs\.?|rupees)',
      caseSensitive: false,
    );
    final postMatch = postfixRegex.firstMatch(clean);
    if (postMatch != null) {
      final amountStr = postMatch.group(1);
      if (amountStr != null) {
        final amt = SmsPatterns.parseAmount(amountStr);
        if (amt != null && amt > 0) return amt;
      }
    }

    // Fallback: first currency match in text
    final firstMatch = regexCurrency.firstMatch(clean);
    if (firstMatch != null) {
      final amountStr = firstMatch.group(1);
      if (amountStr != null) {
        return SmsPatterns.parseAmount(amountStr);
      }
    }

    return null;
  }

  // Determine if transaction is credit or debit (accurately handles RCS formatted credit alerts)
  bool _isCredit(String sms) {
    final clean = SmsPatterns.cleanRichFormatting(sms);
    final lower = clean.toLowerCase();

    // 1. Explicit RCS / structured header or key-value credit indicators
    if (lower.contains('credit alert') ||
        lower.contains('amount credited') ||
        lower.contains('credit amount') ||
        lower.contains('money received') ||
        lower.contains('payment received') ||
        lower.contains('funds received') ||
        RegExp(r'\btype\s*:\s*credit\b').hasMatch(lower) ||
        RegExp(r'\btransaction\s*type\s*:\s*credit\b').hasMatch(lower) ||
        RegExp(r'\bstatus\s*:\s*credited\b').hasMatch(lower)) {
      // Make sure it's not a "debited from your A/c" message
      if (!lower.contains('debited from') && !lower.contains('is debited')) {
        return true;
      }
    }

    // 2. Check user-account DEBIT indicators (e.g., "debited from A/c XX1234 and credited to VPA...")
    if (lower.contains('debited from') ||
        lower.contains('is debited') ||
        lower.contains('has been debited') ||
        lower.contains('was debited') ||
        lower.contains('debited for') ||
        lower.contains('debited by') ||
        lower.contains('debited with') ||
        lower.contains('debited towards') ||
        lower.contains('amount debited') ||
        lower.contains('debit alert') ||
        lower.contains('paid to') ||
        lower.contains('spent on') ||
        lower.contains('spent at') ||
        lower.contains('withdrawal') ||
        lower.contains('withdrawn from') ||
        lower.contains('purchase of') ||
        lower.contains('purchase at') ||
        lower.contains('deducted from') ||
        lower.contains('auto-debited') ||
        lower.contains('autodebited')) {
      return false; // Debit
    }

    // 3. Specific user-account CREDIT phrases (Money entering user's account)
    if (lower.contains('credited to your') ||
        lower.contains('credited to a/c') ||
        lower.contains('credited to ac') ||
        lower.contains('credited to acct') ||
        lower.contains('credited in your') ||
        lower.contains('credited in a/c') ||
        lower.contains('credited with') ||
        lower.contains('credited by') ||
        lower.contains('is credited') ||
        lower.contains('has been credited') ||
        lower.contains('was credited') ||
        lower.contains('successfully credited') ||
        lower.contains('has a credit') ||
        lower.contains('credit of') ||
        lower.contains('received from') ||
        lower.contains('received in your') ||
        lower.contains('received in a/c') ||
        lower.contains('deposited to') ||
        lower.contains('deposited in') ||
        lower.contains('refund of') ||
        lower.contains('refund from') ||
        lower.contains('refund credited') ||
        lower.contains('cashback') ||
        lower.contains('salary credited') ||
        lower.contains('added to your') ||
        lower.contains('transferred to your') ||
        lower.contains('sent to your') ||
        lower.contains('neft cr') ||
        lower.contains('imps cr') ||
        lower.contains('upi cr') ||
        lower.contains('rtgs cr') ||
        lower.contains('ach cr') ||
        lower.contains('nach cr') ||
        RegExp(r'\bcr\.?\s+to\s+(?:your\s+)?(?:a/c|acct|ac)\b').hasMatch(lower) ||
        RegExp(r'\(cr\)').hasMatch(lower)) {
      return true; // Credit
    }

    // 4. If "transferred to" or "sent to" someone else (not "your" / "a/c"), it's a Debit
    if ((lower.contains('transferred to') || lower.contains('sent to')) &&
        !lower.contains('your') &&
        !lower.contains('credited')) {
      return false;
    }

    // 5. Keyword counting fallback
    final debitCount = SmsPatterns.debitKeywords.where((k) => lower.contains(k)).length;
    final creditCount = SmsPatterns.creditKeywords.where((k) => lower.contains(k)).length;

    if (creditCount > debitCount) {
      return true;
    }

    // Default to debit (majority of transactions are expenses)
    return false;
  }

  // Extract merchant/description from SMS/RCS/Email
  String _extractDescription(String sms) {
    final clean = SmsPatterns.cleanRichFormatting(sms);
    // 1. Scan for well-known merchant names in the SMS body first for clean canonical names
    const commonMerchants = [
      'Swiggy', 'Zomato', 'Blinkit', 'Zepto', 'BigBasket', 'Instamart', 'Uber', 'Ola', 'Rapido',
      'Amazon', 'Flipkart', 'Myntra', 'Ajio', 'Meesho', 'Nykaa', 'Dominos', 'Pizza Hut',
      'McDonalds', 'KFC', 'Starbucks', 'Netflix', 'Spotify', 'Prime Video', 'Hotstar',
      'YouTube Premium', 'Apple', 'Airtel', 'Jio', 'Vodafone', 'Tata Power', 'BESCOM', 'Adani',
      'CRED', 'Paytm', 'PhonePe', 'Google Pay', 'BookMyShow', 'PVR', 'Inox', 'IRCTC',
      'MakeMyTrip', 'Goibibo', 'Apollo', '1mg', 'PharmEasy', 'Netmeds', 'Zerodha', 'Groww',
      'Upstox', 'DMart', 'Reliance Fresh', 'Croma', 'Decathlon', 'IKEA'
    ];

    final lower = clean.toLowerCase();
    for (final m in commonMerchants) {
      if (lower.contains(m.toLowerCase())) {
        return m;
      }
    }

    // 2. Look for UPI VPA (e.g. to swiggy@icici or VPA: user@paytm)
    final vpaMatch = RegExp(
      r'(?:to|from|vpa|upi:?)\s*([a-zA-Z0-9.\-_]+@[a-zA-Z0-9]+)',
      caseSensitive: false,
    ).firstMatch(clean);
    if (vpaMatch != null) {
      final vpa = vpaMatch.group(1)!;
      final handle = vpa.split('@').first;
      final cleanHandle = handle.split('.').first.replaceAll(RegExp(r'\d+$'), '');
      if (cleanHandle.length >= 3 && !_isCommonBankingTerm(cleanHandle.toLowerCase())) {
        return _capitalize(cleanHandle);
      }
    }

    // 3. Try regex patterns (UPI/P2M/..., Info: ..., "at MERCHANT", "to MERCHANT", "from SENDER")
    for (final pattern in SmsPatterns.merchantPatterns) {
      final match = pattern.firstMatch(clean);
      if (match != null) {
        final merchant = match.group(1)?.trim();
        if (merchant != null &&
            merchant.length >= 2 &&
            !_isCommonBankingTerm(merchant.toLowerCase()) &&
            !RegExp(r'^\d+$').hasMatch(merchant)) {
          return _cleanDescription(merchant);
        }
      }
    }

    // 4. Fallback: extract first meaningful non-banking phrase
    final words = clean.split(RegExp(r'\s+'));
    final meaningfulWords = <String>[];

    for (final word in words) {
      final cleanWord = word.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      if (cleanWord.isEmpty) continue;
      if (_isCommonBankingTerm(cleanWord.toLowerCase())) continue;
      if (RegExp(r'^\d+$').hasMatch(cleanWord)) continue;
      if (RegExp(r'^[xX*]+\d+$').hasMatch(cleanWord)) continue;

      meaningfulWords.add(cleanWord);
      if (meaningfulWords.length >= 3) break;
    }

    return meaningfulWords.isEmpty
        ? 'Transaction'
        : _cleanDescription(meaningfulWords.join(' '));
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  // Clean up description
  String _cleanDescription(String description) {
    final cleaned = description
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s&.-]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.length > 40 ? cleaned.substring(0, 40) : cleaned;
  }

  // Check if word is a common banking term
  bool _isCommonBankingTerm(String word) {
    const terms = [
      'debited', 'credited', 'account', 'card', 'upi', 'transaction',
      'payment', 'transfer', 'from', 'your', 'has', 'been', 'the',
      'and', 'for', 'with', 'ref', 'no', 'txn', 'id', 'avl', 'bal',
      'balance', 'ending', 'ac', 'acct', 'dear', 'customer', 'user', 'bank',
      'vpa', 'inr', 'rs', 'rupees', 'dated', 'via', 'through', 'at', 'not',
      'you', 'call', 'sms', 'block', 'info', 'neft', 'imps', 'rtgs',
      'alert', 'amount', 'credit', 'debit', 'money', 'received',
    ];
    return terms.contains(word);
  }

  // Detect bank name from sender or message
  String detectBank(String text) {
    return _detectBank(text);
  }

  String _detectBank(String text) {
    final lower = text.toLowerCase();

    for (final entry in SmsPatterns.bankPatterns.entries) {
      for (final pattern in entry.value) {
        if (pattern.hasMatch(lower)) {
          return entry.key;
        }
      }
    }

    return 'Unknown';
  }

  // Extract date from SMS (if available)
  DateTime? _extractDate(String sms) {
    for (final pattern in SmsPatterns.datePatterns) {
      final match = pattern.firstMatch(sms);
      if (match != null) {
        try {
          if (match.groupCount >= 3) {
            final day = int.parse(match.group(1)!);
            final month = int.parse(match.group(2)!);
            var year = int.parse(match.group(3)!);

            if (year < 100) {
              year += 2000;
            }

            return DateTime(year, month, day);
          }
        } catch (_) {}
      }
    }

    return null;
  }

  // Parse multiple SMS messages
  List<TransactionModel> parseBulkSMS(List<Map<String, dynamic>> smsList) {
    final transactions = <TransactionModel>[];

    for (final sms in smsList) {
      final transaction = parseSMS(
        smsBody: sms['body'] as String,
        sender: sms['sender'] as String,
        receivedDate: sms['date'] as DateTime,
      );

      if (transaction != null) {
        transactions.add(transaction);
      }
    }

    return transactions;
  }

  // Create transaction from AI result
  TransactionModel? createTransactionFromAiResult({
    required Map<String, dynamic> aiResult,
    required String smsBody,
    required String sender,
    required DateTime receivedDate,
  }) {
    try {
      final rawAmount = aiResult['amount'];
      double? amount;
      if (rawAmount is num) {
        amount = rawAmount.toDouble();
      } else if (rawAmount is String) {
        amount = SmsPatterns.parseAmount(rawAmount);
      }

      if (amount == null || amount <= 0) {
        return null;
      }

      final smsLower = smsBody.toLowerCase();
      if (smsLower.contains('sakthipandy96-4@okicici') ||
          (amount == 31900.0) ||
          (amount == 31870.0)) {
        return null;
      }

      final typeStr = (aiResult['type'] ?? 'debit').toString().toLowerCase();
      final isCredit = typeStr == 'credit' || typeStr == 'income';

      var category = (aiResult['category'] ?? '').toString().trim();
      if (!AppConstants.allCategories.contains(category)) {
        category = _categorizationService.categorizeTransaction(
          description: aiResult['merchant']?.toString() ?? '',
          merchant: aiResult['merchant']?.toString() ?? '',
          isCredit: isCredit,
          rawSms: smsBody,
        );
      }

      var description = (aiResult['merchant'] ?? '').toString().trim();
      if (description.isEmpty ||
          description.toLowerCase() == 'unknown' ||
          description.toLowerCase() == 'null' ||
          description.toLowerCase() == 'transaction') {
        description = _extractDescription(smsBody);
      }

      var bankName = _detectBank(sender);
      if (bankName == 'Unknown') {
        bankName = _detectBank(smsBody);
      }
      final transactionDate = receivedDate;

      return TransactionModel(
        id: _uuid.v4(),
        dateTime: transactionDate,
        amount: amount,
        isCredit: isCredit,
        category: category,
        description: description,
        bankName: bankName,
        rawSms: smsBody,
      );
    } catch (e) {
      print('Error creating transaction from AI result: $e');
      return null;
    }
  }
}
