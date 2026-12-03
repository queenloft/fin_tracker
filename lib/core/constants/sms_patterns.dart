class SmsPatterns {
  /// Cleans RCS markdown formatting (*bold*, _italic_), HTML tags/entities,
  /// and normalizes whitespace while keeping line structure readable.
  static String cleanRichFormatting(String input) {
    if (input.isEmpty) return input;
    var text = input
        // Strip common HTML tags if from Gmail/HTML snippet
        .replaceAll(RegExp(r'<style[^>]*>[\s\S]*?</style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(?:p|div|tr|li|h[1-6])>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        // Decode common HTML entities
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#8377;', '₹')
        .replaceAll('&#x20b9;', '₹')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        // Remove zero-width characters & bullet symbols common in RCS cards
        .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '')
        .replaceAll(RegExp(r'[•▪▸►●]'), ' ');

    // Remove RCS markdown asterisks/underscores around words/amounts (*₹1,500.00* -> ₹1,500.00)
    // but preserve masked account numbers like **1234 or XX*1234
    text = text.replaceAllMapped(
      RegExp(r'\*+([^*]+)\*+'),
      (m) => m.group(1) ?? '',
    );
    text = text.replaceAll('/-', '');
    return text.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
  }

  // Common amount patterns (supports both Indian 1,00,000.00 and International 100,000.00 formats)
  static final List<RegExp> amountPatterns = [
    // Rs. 1,23,456.78 or Rs.1234.56 or Rs: 1234.56
    RegExp(
      r'Rs\.?\s*:?\s*\*?\s*(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
    // INR 1,23,456.78 or INR1234.56
    RegExp(
      r'INR\.?\s*:?\s*\*?\s*(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
    // ₹1,23,456.78 or ₹ 1234.56
    RegExp(
      r'₹\s*:?\s*\*?\s*(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
    // 1,23,456.78 rupees / INR / Rs / Cr / Dr
    RegExp(
      r'(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)\s*(?:INR|Rs\.?|rupees)',
      caseSensitive: false,
    ),
    // RCS key-value formatted amount: "Amount Credited : 5,000.00" or "Amount : 1,200.00"
    RegExp(
      r'(?:amount\s*(?:credited|debited|paid|received)?|credit\s*amount|debit\s*amount|txn\s*amount)\s*[:\-]\s*(?:Rs\.?|INR|₹)?\s*(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
      caseSensitive: false,
    ),
  ];

  // Debit/Expense Keywords
  static final List<String> debitKeywords = [
    'debited',
    'debit',
    'spent',
    'withdrawn',
    'withdrawal',
    'paid',
    'payment',
    'purchase',
    'charged',
    'deducted',
    'used',
    'sent',
    'transferred',
    'debited from',
    'deducted from',
    'auto-debited',
    'autodebited',
    'mandate',
  ];

  // Credit/Income Keywords (including RCS & Email formatted credit alerts)
  static final List<String> creditKeywords = [
    'credited',
    'credit',
    'credit alert',
    'amount credited',
    'money received',
    'payment received',
    'funds received',
    'received',
    'deposited',
    'deposit',
    'refund',
    'cashback',
    'salary',
    'income',
    'added',
    'transferred to your',
    'sent to your',
    'credited to',
    'credited with',
    'credited by',
    'credited in',
    'credit of',
    'has a credit',
    'received in',
    'reversed',
    'neft cr',
    'imps cr',
    'upi cr',
    'rtgs cr',
    'ach cr',
    'nach cr',
    'type: credit',
    'type : credit',
    'transaction type: credit',
    '(cr)',
  ];

  // Transaction Type Patterns
  static final Map<String, List<RegExp>> transactionPatterns = {
    'debit_card': [
      RegExp(r'spent.*card.*(\d+)', caseSensitive: false),
      RegExp(r'card.*(\d+).*debited', caseSensitive: false),
      RegExp(r'purchase.*card', caseSensitive: false),
    ],
    'upi': [
      RegExp(r'upi.*transaction', caseSensitive: false),
      RegExp(r'paid.*via.*upi', caseSensitive: false),
      RegExp(r'upi.*ref.*no', caseSensitive: false),
      RegExp(r'@\w+', caseSensitive: false), // UPI ID pattern
    ],
    'atm': [
      RegExp(r'atm.*withdrawal', caseSensitive: false),
      RegExp(r'cash.*withdrawn.*atm', caseSensitive: false),
    ],
    'pos': [
      RegExp(r'pos.*purchase', caseSensitive: false),
      RegExp(r'swiped.*at', caseSensitive: false),
    ],
    'neft': [
      RegExp(r'neft', caseSensitive: false),
      RegExp(r'imps', caseSensitive: false),
      RegExp(r'rtgs', caseSensitive: false),
    ],
  };

  // Bank-specific patterns
  static final Map<String, List<RegExp>> bankPatterns = {
    'SBI': [
      RegExp(r'sbi', caseSensitive: false),
      RegExp(r'state bank', caseSensitive: false),
      RegExp(r'sbipay', caseSensitive: false),
    ],
    'HDFC': [
      RegExp(r'hdfc', caseSensitive: false),
      RegExp(r'hdfcbank', caseSensitive: false),
    ],
    'ICICI': [
      RegExp(r'icici', caseSensitive: false),
      RegExp(r'icicib', caseSensitive: false),
    ],
    'Axis': [
      RegExp(r'axis', caseSensitive: false),
      RegExp(r'axisbank', caseSensitive: false),
    ],
    'Kotak': [
      RegExp(r'kotak', caseSensitive: false),
    ],
    'PNB': [
      RegExp(r'pnb', caseSensitive: false),
      RegExp(r'punjab national', caseSensitive: false),
    ],
    'IDFC First': [
      RegExp(r'idfc', caseSensitive: false),
    ],
    'IndusInd': [
      RegExp(r'indusind', caseSensitive: false),
      RegExp(r'indusb', caseSensitive: false),
    ],
    'Yes Bank': [
      RegExp(r'yes\s*bank', caseSensitive: false),
      RegExp(r'yesbnk', caseSensitive: false),
    ],
    'Federal': [
      RegExp(r'federal', caseSensitive: false),
      RegExp(r'fedbnk', caseSensitive: false),
    ],
    'Canara': [
      RegExp(r'canara', caseSensitive: false),
      RegExp(r'canbnk', caseSensitive: false),
    ],
    'BoB': [
      RegExp(r'bank of baroda', caseSensitive: false),
      RegExp(r'bobtxn', caseSensitive: false),
      RegExp(r'baroda', caseSensitive: false),
    ],
    'Union Bank': [
      RegExp(r'union bank', caseSensitive: false),
      RegExp(r'unionb', caseSensitive: false),
    ],
    'AU Bank': [
      RegExp(r'au\s*bank', caseSensitive: false),
      RegExp(r'aubank', caseSensitive: false),
    ],
    'OneCard': [
      RegExp(r'onecard', caseSensitive: false),
      RegExp(r'fpl technologies', caseSensitive: false),
    ],
    'Amazon Pay': [
      RegExp(r'amazon\s*pay', caseSensitive: false),
      RegExp(r'amzpay', caseSensitive: false),
    ],
    'CRED': [
      RegExp(r'\bcred\b', caseSensitive: false),
    ],
    'Paytm': [
      RegExp(r'paytm', caseSensitive: false),
    ],
    'PhonePe': [
      RegExp(r'phonepe', caseSensitive: false),
    ],
    'GooglePay': [
      RegExp(r'google.*pay', caseSensitive: false),
      RegExp(r'gpay', caseSensitive: false),
    ],
  };

  // Account number pattern
  static final RegExp accountPattern = RegExp(
    r'a/c.*?(\d{4,})|account.*?(\d{4,})|XX+(\d{4})',
    caseSensitive: false,
  );

  // Date patterns
  static final List<RegExp> datePatterns = [
    // DD-MM-YYYY or DD/MM/YYYY
    RegExp(r'(\d{2})[-/](\d{2})[-/](\d{4})'),
    // DD-MM-YY or DD/MM/YY
    RegExp(r'(\d{2})[-/](\d{2})[-/](\d{2})'),
    // Month DD, YYYY
    RegExp(r'(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(\d{1,2}),?\s+(\d{4})', caseSensitive: false),
  ];

  // Time patterns
  static final RegExp timePattern = RegExp(
    r'(\d{1,2}):(\d{2})\s*(am|pm)?',
    caseSensitive: false,
  );

  // Merchant/Description extraction patterns
  static final List<RegExp> merchantPatterns = [
    // UPI slash-delimited format: UPI/P2M/123456789/MERCHANT NAME
    RegExp(r'UPI/(?:P2M|P2A|P2P)?/?[0-9]+/([A-Za-z0-9\s&.-]{3,30})(?:/|\s|$)', caseSensitive: false),
    // "Info: UPI/123456/MERCHANT" or "Info: NEFT-..."
    RegExp(r'Info:\s*(?:UPI/[^/]+/)?([A-Za-z0-9\s&.-]{3,30})(?:/|\.|\s+on|$)', caseSensitive: false),
    // RCS key-value "From : SENDER" / "Sender : NAME" / "Paid to : MERCHANT" / "Merchant : NAME"
    RegExp(r'(?:merchant|paid\s+to|received\s+from|remitter|sender|beneficiary)\s*[:\-]\s*([A-Za-z0-9\s&.-]{3,30})(?:\n|\.|\s+on|\s+ref|$)', caseSensitive: false),
    // "at MERCHANT_NAME"
    RegExp(r'at\s+([A-Z][A-Za-z0-9\s&.-]+?)(?:\s+on|\s+dated|\s+ref|\s+upi|\s+avl|\s+\d|\.|$)', caseSensitive: false),
    // "to MERCHANT_NAME"
    RegExp(r'to\s+([A-Z][A-Za-z0-9\s&.-]+?)(?:\s+on|\s+dated|\s+ref|\s+upi|\s+avl|\s+\d|\.|$)', caseSensitive: false),
    // "from SENDER_NAME"
    RegExp(r'from\s+([A-Z][A-Za-z0-9\s&.-]+?)(?:\s+on|\s+dated|\s+ref|\s+upi|\s+avl|\s+via|\s+\d|\.|$)', caseSensitive: false),
    // "towards MERCHANT_NAME"
    RegExp(r'towards\s+([A-Za-z0-9\s&.-]+?)(?:\s+on|\s+dated|\s+ref|\s+\d|\.|$)', caseSensitive: false),
    // "on MERCHANT_NAME"
    RegExp(r'on\s+([A-Z][A-Za-z0-9\s&.-]+?)(?:\s+dated|\s+ref|\s+\d|\.|$)', caseSensitive: false),
  ];

  // Helper method to check if SMS / RCS / Email is a transaction message
  static bool isTransactionSMS(String sms) {
    final cleaned = cleanRichFormatting(sms);
    final lowerSms = cleaned.toLowerCase();

    // Fast-fail OTP messages
    if (lowerSms.contains('otp') ||
        lowerSms.contains('verification code') ||
        lowerSms.contains('one time password') ||
        lowerSms.contains('auth code')) {
      return false;
    }

    // Check for debit or credit keywords
    final hasDebitKeyword = debitKeywords.any((keyword) => lowerSms.contains(keyword));
    final hasCreditKeyword = creditKeywords.any((keyword) => lowerSms.contains(keyword));

    // Check for explicit currency pattern or currency symbol or RCS key-value amount
    final hasAmount = amountPatterns.any((pattern) => pattern.hasMatch(cleaned)) ||
        RegExp(r'(?:Rs\.?|INR|₹|\brupees\b)', caseSensitive: false).hasMatch(cleaned);

    return (hasDebitKeyword || hasCreditKeyword) && hasAmount;
  }

  // Helper method to check if sender is a bank/financial service (supports RCS & Gmail senders)
  static bool isBankSender(String sender, [String? messageBody]) {
    final lowerSender = sender.toLowerCase().trim();

    // RCS Business Messaging verified agent domains (@rbm.goog) or RCS markers
    if (lowerSender.contains('@rbm.goog') ||
        lowerSender.contains('rbm.') ||
        lowerSender.contains('rcs') ||
        lowerSender.contains('alerts') ||
        lowerSender.contains('notify') ||
        lowerSender.contains('statement')) {
      return true;
    }

    // Common bank sender patterns (keywords)
    final bankKeywords = [
      'bank',
      'card',
      'upi',
      'wallet',
      'paytm',
      'phonepe',
      'gpay',
      'google pay',
      'bhim',
      'sbi',
      'hdfc',
      'icici',
      'axis',
      'kotak',
      'pnb',
      'bob',
      'canara',
      'union',
      'idbi',
      'yes',
      'indus',
      'idfc',
      'federal',
      'rbl',
      'citi',
      'hsbc',
      'sc', // Standard Chartered
      'dbs',
      'baroda',
      'indian',
      'central',
      'vijaya',
      'dena',
      'andhra',
      'allahabad',
      'corporation',
      'oriental',
      'syndicate',
      'uco',
      'united',
      'karnataka',
      'maharashtra',
      'punjab',
      'rajasthan',
      'tmb', // Tamilnad Mercantile Bank
      'kvb', // Karur Vysya Bank
      'dcb', // DCB Bank
      'cub', // City Union Bank
      'equitas',
      'ujjivan',
      'bandhan',
      'saraswat',
      'south indian',
      'sib',
      'jammu',
      'kashmir',
      'aubank',
      'onecard',
      'slice',
      'jupiter',
      'fi',
      'cred',
      'amzpay',
      'amazon',
      'razorpay',
      'cashfree',
      'billdesk',
      'npci',
    ];

    // Check for bank keywords
    if (bankKeywords.any((keyword) => lowerSender.contains(keyword))) {
      return true;
    }

    // Check for common alphanumeric sender ID patterns
    // Format: XX-BANKNAME or VM-BANKNAME or AD-BANKNAME
    final alphanumericPattern = RegExp(r'^[A-Z]{2}-[A-Z0-9]+(?:-[A-Z])?$', caseSensitive: false);
    if (alphanumericPattern.hasMatch(sender)) {
      return true;
    }

    // Check for sender IDs that start with common prefixes
    final prefixes = [
      'vm-', 'ad-', 'ax-', 'tm-', 'bp-', 'tx-', 'bk-',
      'jd-', 'jm-', 'jx-', 'cp-', 'vz-', 'vk-', 'vd-', 'va-', 'jk-', 'bw-', 'bz-'
    ];
    if (prefixes.any((prefix) => lowerSender.startsWith(prefix))) {
      return true;
    }

    // Check for 6-character alphanumeric codes (common for banks)
    final sixCharPattern = RegExp(r'^[A-Z0-9]{6}$', caseSensitive: false);
    if (sixCharPattern.hasMatch(sender)) {
      // Additional check: should contain at least one letter
      if (RegExp(r'[A-Z]', caseSensitive: false).hasMatch(sender)) {
        return true;
      }
    }

    // Fallback for RCS / rich business messages where sender may be a display name or bot number:
    // accept if the message body has strong banking/UPI markers AND is a transaction SMS
    if (messageBody != null && messageBody.isNotEmpty) {
      final cleanBody = cleanRichFormatting(messageBody).toLowerCase();
      final hasStrongBankingMarker = RegExp(
        r'\b(?:a/c|acct|account|upi|utr|rrn|neft|imps|rtgs|avl\.?\s*bal|available\s*bal|credited\s+to|credited\s+with|debited\s+from|credit\s+alert|debit\s+alert|amount\s+credited|amount\s+debited|vpa)\b',
        caseSensitive: false,
      ).hasMatch(cleanBody);
      if (hasStrongBankingMarker && isTransactionSMS(cleanBody)) {
        return true;
      }
    }

    return false;
  }

  // Helper to extract clean amount (remove commas, markdown, and currency symbols)
  static double? parseAmount(String amountStr) {
    try {
      final cleanAmount = amountStr
          .replaceAll(',', '')
          .replaceAll('*', '')
          .replaceAll('_', '')
          .replaceAll('/-', '')
          .replaceAll(RegExp(r'[^\d.]'), '')
          .trim();
      if (cleanAmount.isEmpty) return null;
      return double.parse(cleanAmount);
    } catch (e) {
      return null;
    }
  }
}
