import 'dart:convert';
import '../../core/constants/sms_patterns.dart';

class SmartSmsModel {
  final String id;
  final String sender;
  final String body;
  final DateTime dateTime;
  final String category; // e.g., 'Loan Enquiry', 'Credit Card & Bills', 'Investments & PF', 'Travel & Tickets', 'Orders & Delivery', 'Utility & Insurance', 'Bank & Mandate Alerts'
  final String title; // Extracted institution / lender / merchant / service name
  final String subtitle; // Extracted summary (e.g., "CIBIL Credit Enquiry by HDFC Bank", "PNR: 2451890123", "Out for Delivery")
  final double? amount; // Optional amount if mentioned in SMS
  final String? referenceId; // Optional Loan App No, PNR, AWB, Policy No, etc.
  final String source; // 'SMS', 'RCS', 'Gmail'

  const SmartSmsModel({
    required this.id,
    required this.sender,
    required this.body,
    required this.dateTime,
    required this.category,
    required this.title,
    required this.subtitle,
    this.amount,
    this.referenceId,
    this.source = 'SMS',
  });

  bool get isLoanEnquiry => category == categoryLoanEnquiry;

  static const String categoryLoanEnquiry = 'Loan Enquiries';
  static const String categoryCreditCardBill = 'Credit Card & Bills';
  static const String categoryInvestmentPf = 'Investments & PF';
  static const String categoryTravelBooking = 'Travel & Bookings';
  static const String categoryOrderDelivery = 'Orders & Deliveries';
  static const String categoryUtilityInsurance = 'Bills & Insurance';
  static const String categoryBankMandate = 'Bank & Mandate Alerts';

  static const List<String> allCategories = [
    categoryLoanEnquiry,
    categoryCreditCardBill,
    categoryInvestmentPf,
    categoryTravelBooking,
    categoryOrderDelivery,
    categoryUtilityInsurance,
    categoryBankMandate,
  ];

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'sender': sender,
      'body': body,
      'dateTime': dateTime.toIso8601String(),
      'category': category,
      'title': title,
      'subtitle': subtitle,
      'amount': amount,
      'referenceId': referenceId,
      'source': source,
    };
  }

  factory SmartSmsModel.fromMap(Map<String, dynamic> map) {
    return SmartSmsModel(
      id: map['id']?.toString() ?? '',
      sender: map['sender']?.toString() ?? '',
      body: map['body']?.toString() ?? '',
      dateTime: DateTime.tryParse(map['dateTime']?.toString() ?? '') ?? DateTime.now(),
      category: map['category']?.toString() ?? categoryBankMandate,
      title: map['title']?.toString() ?? 'Alert',
      subtitle: map['subtitle']?.toString() ?? '',
      amount: map['amount'] is num ? (map['amount'] as num).toDouble() : null,
      referenceId: map['referenceId']?.toString(),
      source: map['source']?.toString() ?? 'SMS',
    );
  }

  String toJson() => jsonEncode(toMap());

  factory SmartSmsModel.fromJson(String source) =>
      SmartSmsModel.fromMap(jsonDecode(source) as Map<String, dynamic>);

  /// Classifies any non-OTP SMS/RCS/Email into a Loan Enquiry or Useful Categorized SMS.
  /// Returns `null` if it's junk/spam or not a useful informational SMS.
  static SmartSmsModel? classifyMessage({
    required String sender,
    required String body,
    required DateTime dateTime,
    String source = 'SMS',
  }) {
    final cleanBody = SmsPatterns.cleanRichFormatting(body);
    if (cleanBody.length < 12) return null;

    final lower = cleanBody.toLowerCase();
    final lowerSender = sender.toLowerCase();

    // Skip pure OTPs
    if (lower.contains('one time password') ||
        lower.contains('verification code') ||
        RegExp(r'\botp\b').hasMatch(lower) && cleanBody.length < 160) {
      return null;
    }

    final amount = _extractAnyAmount(cleanBody);
    final entity = _extractEntityName(sender, cleanBody);

    // 1. LOAN ENQUIRIES & CREDIT BUREAU (CIBIL, Experian, CRIF, Equifax, Loan Application, Personal/Home/Gold/Car Loan)
    if (_isLoanEnquiryMessage(lower, lowerSender)) {
      final sub = _buildLoanEnquirySubtitle(cleanBody, lower, entity, amount);
      final ref = _extractReference(cleanBody);
      return SmartSmsModel(
        id: '${dateTime.millisecondsSinceEpoch}_${sender.hashCode}_loan',
        sender: sender,
        body: cleanBody,
        dateTime: dateTime,
        category: categoryLoanEnquiry,
        title: entity,
        subtitle: sub,
        amount: amount,
        referenceId: ref,
        source: source,
      );
    }

    // 2. CREDIT CARD BILLS, STATEMENTS & LIMIT ALERTS
    if ((lower.contains('credit card') ||
            lower.contains('card statement') ||
            lower.contains('cc statement') ||
            lower.contains('onecard') ||
            lower.contains('sbi card')) &&
        (lower.contains('statement') ||
            lower.contains('total amount due') ||
            lower.contains('total due') ||
            lower.contains('minimum due') ||
            lower.contains('min due') ||
            lower.contains('due date') ||
            lower.contains('credit limit') ||
            lower.contains('bill'))) {
      return SmartSmsModel(
        id: '${dateTime.millisecondsSinceEpoch}_${sender.hashCode}_cc',
        sender: sender,
        body: cleanBody,
        dateTime: dateTime,
        category: categoryCreditCardBill,
        title: '$entity Credit Card',
        subtitle: _buildShortSummary(cleanBody, 'Credit Card Statement / Alert'),
        amount: amount,
        referenceId: _extractReference(cleanBody),
        source: source,
      );
    }

    // 3. INVESTMENTS, MUTUAL FUNDS, STOCKS, EPFO / PF, NPS, GOLD, TAX
    if (lower.contains('epfo') ||
        lower.contains('passbook') ||
        lower.contains('uan') ||
        lower.contains('provident fund') ||
        lower.contains('mutual fund') ||
        lower.contains('folio') ||
        lower.contains('nav ') ||
        lower.contains('sip ') ||
        lower.contains('cdsl') ||
        lower.contains('nsdl') ||
        lower.contains('demat') ||
        lower.contains('zerodha') ||
        lower.contains('groww') ||
        lower.contains('upstox') ||
        lower.contains('dividend') ||
        lower.contains('income tax') ||
        lower.contains('itr ')) {
      return SmartSmsModel(
        id: '${dateTime.millisecondsSinceEpoch}_${sender.hashCode}_inv',
        sender: sender,
        body: cleanBody,
        dateTime: dateTime,
        category: categoryInvestmentPf,
        title: entity,
        subtitle: _buildShortSummary(cleanBody, 'Investment / PF Update'),
        amount: amount,
        referenceId: _extractReference(cleanBody),
        source: source,
      );
    }

    // 4. TRAVEL, TRAIN (IRCTC PNR), FLIGHT, BUS, HOTEL BOOKINGS
    if (lower.contains('pnr') ||
        lower.contains('irctc') ||
        lower.contains('flight') ||
        lower.contains('boarding') ||
        lower.contains('indigo') ||
        lower.contains('air india') ||
        lower.contains('spicejet') ||
        lower.contains('redbus') ||
        lower.contains('makemytrip') ||
        lower.contains('goibibo') ||
        lower.contains('train no') ||
        lower.contains('coach ') ||
        lower.contains('seat ') ||
        lower.contains('ticket booked')) {
      return SmartSmsModel(
        id: '${dateTime.millisecondsSinceEpoch}_${sender.hashCode}_trv',
        sender: sender,
        body: cleanBody,
        dateTime: dateTime,
        category: categoryTravelBooking,
        title: entity,
        subtitle: _buildShortSummary(cleanBody, 'Travel & Booking Alert'),
        amount: amount,
        referenceId: _extractReference(cleanBody),
        source: source,
      );
    }

    // 5. E-COMMERCE ORDERS, SHIPMENTS & DELIVERIES
    if (lower.contains('out for delivery') ||
        lower.contains('has been shipped') ||
        lower.contains('dispatched') ||
        lower.contains('order #') ||
        lower.contains('order id') ||
        lower.contains('awb') ||
        lower.contains('delhivery') ||
        lower.contains('bluedart') ||
        lower.contains('ekart') ||
        lower.contains('xpressbees') ||
        lower.contains('shadowfax') ||
        lower.contains('dtdc') ||
        lower.contains('arriving today') ||
        lower.contains('package')) {
      return SmartSmsModel(
        id: '${dateTime.millisecondsSinceEpoch}_${sender.hashCode}_ord',
        sender: sender,
        body: cleanBody,
        dateTime: dateTime,
        category: categoryOrderDelivery,
        title: entity,
        subtitle: _buildShortSummary(cleanBody, 'Order & Delivery Update'),
        amount: amount,
        referenceId: _extractReference(cleanBody),
        source: source,
      );
    }

    // 6. UTILITY BILLS, RECHARGE, FASTAG & INSURANCE
    if (lower.contains('electricity bill') ||
        lower.contains('water bill') ||
        lower.contains('gas bill') ||
        lower.contains('broadband') ||
        lower.contains('fastag') ||
        lower.contains('policy') ||
        lower.contains('premium due') ||
        lower.contains('insurance') ||
        lower.contains('lic ') ||
        lower.contains('plan expiring') ||
        lower.contains('recharge') ||
        lower.contains('validity') ||
        lower.contains('bill is due') ||
        lower.contains('bill generated')) {
      return SmartSmsModel(
        id: '${dateTime.millisecondsSinceEpoch}_${sender.hashCode}_util',
        sender: sender,
        body: cleanBody,
        dateTime: dateTime,
        category: categoryUtilityInsurance,
        title: entity,
        subtitle: _buildShortSummary(cleanBody, 'Bill / Insurance Reminder'),
        amount: amount,
        referenceId: _extractReference(cleanBody),
        source: source,
      );
    }

    // 7. BANK BALANCE, CHEQUE, MANDATE, E-NACH, KYC & SECURITY ALERTS
    if (lower.contains('e-mandate') ||
        lower.contains('emandate') ||
        lower.contains('autopay') ||
        lower.contains('nach') ||
        lower.contains('standing instruction') ||
        lower.contains('cheque') ||
        lower.contains('avail bal') ||
        lower.contains('available balance') ||
        lower.contains('avl bal') ||
        lower.contains('minimum balance') ||
        lower.contains('mab ') ||
        lower.contains('nominee') ||
        lower.contains('kyc') ||
        lower.contains('fd ') ||
        lower.contains('fixed deposit')) {
      return SmartSmsModel(
        id: '${dateTime.millisecondsSinceEpoch}_${sender.hashCode}_bnk',
        sender: sender,
        body: cleanBody,
        dateTime: dateTime,
        category: categoryBankMandate,
        title: entity,
        subtitle: _buildShortSummary(cleanBody, 'Bank & Mandate Update'),
        amount: amount,
        referenceId: _extractReference(cleanBody),
        source: source,
      );
    }

    return null;
  }

  static bool _isLoanEnquiryMessage(String lower, String lowerSender) {
    // Direct loan / bureau enquiry & loan offer/application/EMI keywords
    if (lower.contains('cibil') ||
        lower.contains('experian') ||
        lower.contains('equifax') ||
        lower.contains('crif') ||
        lower.contains('credit report') ||
        lower.contains('credit score') ||
        lower.contains('credit bureau') ||
        lower.contains('credit enquiry') ||
        lower.contains('credit inquiry') ||
        lower.contains('loan enquiry') ||
        lower.contains('loan inquiry') ||
        lower.contains('enquired') ||
        lower.contains('inquired') ||
        lower.contains('accessed your credit') ||
        lower.contains('viewed your credit')) {
      return true;
    }

    if (lower.contains('loan') ||
        lower.contains('personal loan') ||
        lower.contains('home loan') ||
        lower.contains('gold loan') ||
        lower.contains('car loan') ||
        lower.contains('two wheeler loan') ||
        lower.contains('business loan') ||
        lower.contains('education loan') ||
        lower.contains('mudra loan') ||
        lower.contains('cash loan') ||
        lower.contains('insta loan') ||
        lower.contains('xpress credit') ||
        lower.contains('jumbo loan') ||
        lower.contains('kreditbee') ||
        lower.contains('moneytap') ||
        lower.contains('navi ') ||
        lower.contains('fibe') ||
        lower.contains('cashe') ||
        lower.contains('mpokket') ||
        lower.contains('kissht') ||
        lower.contains('moneyview') ||
        lower.contains('bajaj finserv') ||
        lower.contains('bajaj finance') ||
        lower.contains('tata capital') ||
        lower.contains('muthoot') ||
        lower.contains('manappuram') ||
        lower.contains('chola') ||
        lower.contains('shriram finance') ||
        lower.contains('l&t finance') ||
        lower.contains('aditya birla finance') ||
        lower.contains('hdb financial') ||
        lower.contains('idfc first') && lower.contains('emi')) {
      // Check if it has loan/enquiry/EMI/approval/application context
      if (lower.contains('loan') ||
          lower.contains('enquir') ||
          lower.contains('inquir') ||
          lower.contains('application') ||
          lower.contains('approved') ||
          lower.contains('pre-approved') ||
          lower.contains('preapproved') ||
          lower.contains('sanction') ||
          lower.contains('disburs') ||
          lower.contains('eligible') ||
          lower.contains('emi') ||
          lower.contains('offer') ||
          lower.contains('limit') ||
          lower.contains('interest')) {
        return true;
      }
    }

    if (lowerSender.contains('cibil') ||
        lowerSender.contains('expern') ||
        lowerSender.contains('equifx') ||
        lowerSender.contains('bajaj') ||
        lowerSender.contains('muthot') ||
        lowerSender.contains('manapr') ||
        lowerSender.contains('kredit') ||
        lowerSender.contains('mnyvw') ||
        lowerSender.contains('tatacp') ||
        lowerSender.contains('hdbfin') ||
        lowerSender.contains('shrirm')) {
      return true;
    }

    return false;
  }

  static String _buildLoanEnquirySubtitle(
    String cleanBody,
    String lower,
    String entity,
    double? amount,
  ) {
    String typeTag = 'Loan Enquiry';
    if (lower.contains('cibil') ||
        lower.contains('experian') ||
        lower.contains('equifax') ||
        lower.contains('crif') ||
        lower.contains('credit report') ||
        lower.contains('accessed your credit')) {
      typeTag = 'Bureau Credit Check';
    } else if (lower.contains('disburs')) {
      typeTag = 'Loan Disbursal';
    } else if (lower.contains('sanction') || lower.contains('application')) {
      typeTag = 'Loan Application';
    } else if (lower.contains('emi') && (lower.contains('due') || lower.contains('bounce') || lower.contains('overdue'))) {
      typeTag = 'Loan EMI Due Alert';
    } else if (lower.contains('gold loan') || lower.contains('muthoot') || lower.contains('manappuram')) {
      typeTag = 'Gold Loan Enquiry';
    } else if (lower.contains('home loan')) {
      typeTag = 'Home Loan Enquiry';
    } else if (lower.contains('personal loan') || lower.contains('pre-approved') || lower.contains('preapproved') || lower.contains('eligible')) {
      typeTag = 'Personal Loan Offer / Enquiry';
    }

    final snippet = cleanBody.replaceAll('\n', ' ').trim();
    final shortSnippet = snippet.length > 75 ? '${snippet.substring(0, 75)}...' : snippet;
    return '$typeTag • $shortSnippet';
  }

  static String _buildShortSummary(String cleanBody, String fallback) {
    final oneLine = cleanBody.replaceAll('\n', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (oneLine.isEmpty) return fallback;
    return oneLine.length > 85 ? '${oneLine.substring(0, 85)}...' : oneLine;
  }

  static double? _extractAnyAmount(String text) {
    for (final pattern in SmsPatterns.amountPatterns) {
      final m = pattern.firstMatch(text);
      if (m != null && m.group(1) != null) {
        final val = SmsPatterns.parseAmount(m.group(1)!);
        if (val != null && val > 0) return val;
      }
    }
    return null;
  }

  static String? _extractReference(String text) {
    final patterns = [
      RegExp(r'\b(?:PNR|Order\s*(?:ID|No|#)|AWB|Application\s*(?:No|ID)|Loan\s*(?:A/c|No|ID)|Policy\s*(?:No|ID)|Folio(?:\s*No)?|UAN)\s*[:#\-]?\s*([A-Za-z0-9\-]{5,20})\b', caseSensitive: false),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(text);
      if (m != null && m.group(1) != null) {
        return m.group(1)!.trim();
      }
    }
    return null;
  }

  static String _extractEntityName(String sender, String body) {
    final combined = '$sender $body'.toLowerCase();
    const knownEntities = <String, String>{
      'bajaj': 'Bajaj Finserv',
      'tata capital': 'Tata Capital',
      'muthoot': 'Muthoot Finance',
      'manappuram': 'Manappuram Finance',
      'hdb': 'HDB Financial',
      'shriram': 'Shriram Finance',
      'chola': 'Chola Finance',
      'aditya birla': 'Aditya Birla Finance',
      'l&t finance': 'L&T Finance',
      'kreditbee': 'KreditBee',
      'moneyview': 'MoneyView',
      'navi': 'Navi Finserv',
      'fibe': 'Fibe (EarlySalary)',
      'cashe': 'CASHe',
      'kissht': 'Kissht',
      'mpokket': 'mPokket',
      'cibil': 'TransUnion CIBIL',
      'experian': 'Experian Bureau',
      'equifax': 'Equifax Bureau',
      'crif': 'CRIF High Mark',
      'hdfc': 'HDFC Bank',
      'sbi': 'SBI',
      'icici': 'ICICI Bank',
      'axis': 'Axis Bank',
      'kotak': 'Kotak Mahindra',
      'idfc': 'IDFC First Bank',
      'indusind': 'IndusInd Bank',
      'pnb': 'Punjab National Bank',
      'canara': 'Canara Bank',
      'baroda': 'Bank of Baroda',
      'union bank': 'Union Bank',
      'federal': 'Federal Bank',
      'yes bank': 'Yes Bank',
      'rbl': 'RBL Bank',
      'au bank': 'AU Small Finance',
      'onecard': 'OneCard',
      'epfo': 'EPFO India',
      'irctc': 'IRCTC Railways',
      'indigo': 'IndiGo Airlines',
      'air india': 'Air India',
      'makemytrip': 'MakeMyTrip',
      'redbus': 'redBus',
      'amazon': 'Amazon',
      'flipkart': 'Flipkart',
      'ekart': 'Ekart Logistics',
      'delhivery': 'Delhivery',
      'bluedart': 'BlueDart',
      'lic': 'LIC India',
      'airtel': 'Airtel',
      'jio': 'Jio',
      'zerodha': 'Zerodha',
      'groww': 'Groww',
      'cdsl': 'CDSL Demat',
      'nsdl': 'NSDL Demat',
    };

    for (final entry in knownEntities.entries) {
      if (combined.contains(entry.key)) {
        return entry.value;
      }
    }

    // Clean sender ID (e.g. VM-HDFCBK -> HDFCBK)
    final cleanSender = sender
        .replaceAll(RegExp(r'^[A-Za-z]{2}-'), '')
        .replaceAll(RegExp(r'-[A-Za-z]$'), '')
        .replaceAll('@rbm.goog', '')
        .trim();
    if (cleanSender.isNotEmpty && cleanSender.length <= 20) {
      return cleanSender.toUpperCase();
    }
    return 'SMS Alert';
  }
}
