import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/models/bank_account_balance.dart';
import '../data/models/transaction_model.dart';
import '../data/models/otp_model.dart';
import '../data/models/credit_card_bill_model.dart';
import '../data/models/smart_sms_model.dart';
import '../data/repositories/transaction_repository.dart';
import '../services/sms_service.dart';
import '../services/parser_service.dart';
import '../services/analytics_service.dart';
import '../services/categorization_service.dart';
import '../services/notification_service.dart';
import '../services/email_sync_service.dart';
import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart' as app_date_utils;

enum DateRangeType { today, week, month, sixMonths, year, all, custom }

class PayeeSummary {
  final String name;
  final double totalAmount;
  final int count;
  final double percentage;

  PayeeSummary({
    required this.name,
    required this.totalAmount,
    required this.count,
    required this.percentage,
  });
}

class TransactionProvider with ChangeNotifier {
  static const String _prefCreditCardBills = 'credit_card_bills_v1';
  static const String _prefSmartSmsCache = 'smart_sms_cache_v1';

  // Multi-bank real-time account balances
  final Map<String, BankAccountBalance> _bankBalances = {};
  Map<String, BankAccountBalance> get bankBalances => Map.unmodifiable(_bankBalances);

  void _updateBankBalancesFromTransactions() {
    _bankBalances.clear();

    // 1. First, scan for explicit balance declarations in SMS
    for (final t in _allTransactions) {
      final bal = ParserService.extractAvailableBalance(t.rawSms);
      if (bal != null && bal > 0) {
        final bank = t.bankName.isNotEmpty && t.bankName != 'Unknown' ? t.bankName : 'Bank';
        final last4 = ParserService.extractAccountLast4(t.rawSms);
        final key = last4 != null ? '$bank (..$last4)' : bank;

        if (!_bankBalances.containsKey(key) || t.dateTime.isAfter(_bankBalances[key]!.lastUpdated)) {
          _bankBalances[key] = BankAccountBalance(
            bankName: key,
            balance: bal,
            lastUpdated: t.dateTime,
            accountLast4: last4,
          );
        }
      }
    }

    // 2. Self Transfer auto-tagging: pair matching debit and credit within 15 minutes
    final debits = _allTransactions.where((t) => !t.isCredit).toList();
    final credits = _allTransactions.where((t) => t.isCredit).toList();

    for (final d in debits) {
      for (final c in credits) {
        if (d.id != c.id &&
            (d.amount - c.amount).abs() < 0.01 &&
            d.category != 'Self Transfer' &&
            c.category != 'Self Transfer' &&
            d.bankName != c.bankName) {
          final diff = d.dateTime.difference(c.dateTime).inMinutes.abs();
          if (diff <= 15) {
            final dIdx = _allTransactions.indexWhere((tx) => tx.id == d.id);
            final cIdx = _allTransactions.indexWhere((tx) => tx.id == c.id);
            if (dIdx != -1) _allTransactions[dIdx] = d.copyWith(category: 'Self Transfer');
            if (cIdx != -1) _allTransactions[cIdx] = c.copyWith(category: 'Self Transfer');
          }
        }
      }
    }
  }

  double? _latestDetectedBankBalance;
  String? _latestDetectedBank;
  double? get latestDetectedBankBalance => _latestDetectedBankBalance;
  String? get latestDetectedBank => _latestDetectedBank;

  final TransactionRepository _repository = TransactionRepository();
  final SmsService _smsService = SmsService();
  final ParserService _parserService = ParserService();
  final NotificationService _notificationService = NotificationService.instance;

  List<TransactionModel> _allTransactions = [];
  List<TransactionModel> _filteredTransactions = [];
  List<OtpModel> _allOtps = [];
  List<CreditCardBillModel> _creditCardBills = [];
  List<SmartSmsModel> _allSmartSms = [];
  bool _isLoading = false;
  bool _isSyncing = false;
  bool _isEmailSyncing = false;
  int _syncProcessedCount = 0;
  int _syncTotalCount = 0;
  int _lastEmailImportedCount = 0;
  int get syncProcessedCount => _syncProcessedCount;
  int get syncTotalCount => _syncTotalCount;
  bool get isEmailSyncing => _isEmailSyncing;
  int get lastEmailImportedCount => _lastEmailImportedCount;

  String? _error;

  // Filters
  DateRangeType _dateRangeType = DateRangeType.today;
  DateTime? _customStartDate;
  DateTime? _customEndDate;
  String? _selectedCategory;
  String? _selectedBank;
  String? _selectedApp;
  String? _selectedPayee;
  String? _selectedPaymentMode;
  int? _selectedYear;
  bool? _selectedType; // null = all, true = credit, false = debit
  bool _onlyWastedSpends = false;

  // OTP Filters
  String? _selectedOtpService;
  String? _selectedOtpSender;

  // Getters
  List<TransactionModel> get allTransactions => _allTransactions;
  List<TransactionModel> get filteredTransactions => _filteredTransactions;
  List<OtpModel> get allOtps => _allOtps;
  List<CreditCardBillModel> get creditCardBills => List.unmodifiable(_creditCardBills);
  List<CreditCardBillModel> get upcomingCreditCardBills =>
      _creditCardBills.where((b) => !b.isPaid).toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

  List<SmartSmsModel> get allSmartSms => List.unmodifiable(_allSmartSms);

  /// Smart Categorized SMS filtered by the currently selected time filter on Home Screen
  List<SmartSmsModel> get filteredSmartSms {
    final range = getCurrentDateRange();
    final start = range['start'];
    final end = range['end'];
    var list = List<SmartSmsModel>.from(_allSmartSms);
    if (start != null && end != null) {
      list = list.where((s) => app_date_utils.DateUtils.isDateInRange(s.dateTime, start, end)).toList();
    }
    if (_selectedYear != null) {
      list = list.where((s) => s.dateTime.year == _selectedYear).toList();
    }
    list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return list;
  }

  /// All Loan Enquiries across all history (sorted newest first)
  List<SmartSmsModel> get allLoanEnquiries {
    final list = _allSmartSms.where((s) => s.isLoanEnquiry).toList();
    list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return list;
  }

  /// Loan Enquiries filtered by the time selected on the Home Screen
  List<SmartSmsModel> get loanEnquiriesForSelectedTime {
    final list = filteredSmartSms.where((s) => s.isLoanEnquiry).toList();
    list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return list;
  }

  /// Grouped Useful Categorized SMS for the currently selected time range
  Map<String, List<SmartSmsModel>> get smartSmsByCategoryForSelectedTime {
    final map = <String, List<SmartSmsModel>>{};
    for (final item in filteredSmartSms) {
      map.putIfAbsent(item.category, () => []).add(item);
    }
    return map;
  }

  /// Grouped Useful Categorized SMS across all history
  Map<String, List<SmartSmsModel>> get allSmartSmsByCategory {
    final map = <String, List<SmartSmsModel>>{};
    for (final item in _allSmartSms) {
      map.putIfAbsent(item.category, () => []).add(item);
    }
    return map;
  }

  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  String? get error => _error;
  DateRangeType get dateRangeType => _dateRangeType;
  String? get selectedCategory => _selectedCategory;
  String? get selectedBank => _selectedBank;
  String? get selectedApp => _selectedApp;
  String? get selectedPayee => _selectedPayee;
  String? get selectedPaymentMode => _selectedPaymentMode;
  int? get selectedYear => _selectedYear;
  bool? get selectedType => _selectedType;
  bool get onlyWastedSpends => _onlyWastedSpends;

  String? get selectedOtpService => _selectedOtpService;
  String? get selectedOtpSender => _selectedOtpSender;

  // Current month spending metrics for Budget & Safe-to-Spend tracker
  double get currentMonthExpense {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    return _allTransactions
        .where((t) => !t.isCredit && t.category != 'Self Transfer' && !t.dateTime.isBefore(start))
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  double get currentMonthIncome {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    return _allTransactions
        .where((t) => t.isCredit && t.category != 'Self Transfer' && !t.dateTime.isBefore(start))
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  double get todayExpense {
    final start = app_date_utils.DateUtils.startOfToday;
    return _allTransactions
        .where((t) => !t.isCredit && t.category != 'Self Transfer' && !t.dateTime.isBefore(start))
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  // Filtered OTPs
  List<OtpModel> get filteredOtps {
    var otps = List<OtpModel>.from(_allOtps);
    if (_selectedOtpService != null) {
      otps = otps.where((o) => o.serviceName.toLowerCase() == _selectedOtpService!.toLowerCase()).toList();
    }
    if (_selectedOtpSender != null) {
      otps = otps.where((o) => o.sender.toLowerCase() == _selectedOtpSender!.toLowerCase()).toList();
    }
    return otps;
  }

  // OTP available filters
  List<String> get availableOtpServices {
    final services = _allOtps.map((o) => o.serviceName).toSet().toList();
    services.sort();
    return services;
  }

  List<String> get availableOtpSenders {
    final senders = _allOtps.map((o) => o.sender).toSet().toList();
    senders.sort();
    return senders;
  }

  // Sum of all amounts for currently filtered transactions
  double get filteredTotalAmount {
    return _filteredTransactions.fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  double get filteredExpenseSum {
    return _filteredTransactions
        .where((t) => !t.isCredit && t.category != 'Self Transfer')
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  double get filteredIncomeSum {
    return _filteredTransactions
        .where((t) => t.isCredit && t.category != 'Self Transfer')
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  double get filteredNetBalance => filteredIncomeSum - filteredExpenseSum;

  int get filteredTransactionCount => _filteredTransactions.length;

  bool get hasActiveFilters {
    return _selectedCategory != null ||
        _selectedBank != null ||
        _selectedApp != null ||
        _selectedPayee != null ||
        _selectedPaymentMode != null ||
        _selectedYear != null ||
        _selectedType != null ||
        _onlyWastedSpends ||
        _dateRangeType != DateRangeType.all;
  }

  bool get hasActiveOtpFilters {
    return _selectedOtpService != null || _selectedOtpSender != null;
  }

  // Get list of unique categories from transactions + standard categories
  List<String> get availableCategories {
    final cats = <String>{...AppConstants.allCategories};
    for (final t in _allTransactions) {
      if (t.category.trim().isNotEmpty) {
        cats.add(t.category.trim());
      }
    }
    cats.remove(AppConstants.categoryCreditAutoPay);
    final sorted = cats.toList()..sort();
    return [AppConstants.categoryCreditAutoPay, ...sorted];
  }

  /// All transactions matching Credit Charges, AutoPay, EMI, or Subscriptions (across all history)
  List<TransactionModel> get allCreditAutoPaySubTransactions {
    return _allTransactions.where((t) => t.isCreditAutoPayOrSubscription()).toList();
  }

  /// Total sum of all Credit Charges, AutoPay, EMI & Subscription transactions (across all history)
  double get allCreditAutoPaySubSum {
    return allCreditAutoPaySubTransactions.fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  /// Drill down directly into the unified Credit, AutoPay & Subscriptions category
  void drillDownByCreditAutoPaySub() {
    drillDownByCategory(AppConstants.categoryCreditAutoPay);
  }

  // Get list of unique payment modes from transactions
  List<String> get availablePaymentModes {
    final modes = _allTransactions
        .map((t) => t.paymentMode)
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();
    modes.sort();
    return modes;
  }

  // Get list of unique banks from transactions
  List<String> get availableBanks {
    final banks = _allTransactions
        .map((t) => t.bankName)
        .where((name) => name.isNotEmpty && name != 'Unknown')
        .toSet()
        .toList();
    banks.sort();
    return banks;
  }

  // Get distinct years from transactions
  List<int> get availableYears {
    final currentYear = DateTime.now().year;
    final years = _allTransactions
        .map((t) => t.dateTime.year)
        .where((y) => y >= 2025)
        .toSet()
        .toList();
    if (!years.contains(currentYear) && currentYear >= 2025) {
      years.add(currentYear);
    }
    if (years.isEmpty) {
      years.add(2025);
    }
    years.sort((a, b) => b.compareTo(a));
    return years;
  }

  // Get recognized corporate/e-commerce Apps only (Swiggy, Amazon, Uber, Zomato, etc.)
  List<String> get availableApps {
    const recognizedAppNames = [
      'Swiggy', 'Zomato', 'Amazon', 'Flipkart', 'Blinkit', 'Zepto', 'Instamart',
      'Uber', 'Ola', 'Rapido', 'Myntra', 'Ajio', 'Meesho', 'Netflix', 'Spotify',
      'Prime Video', 'Hotstar', 'BigBasket', 'DMart', 'Paytm', 'PhonePe', 'Google Pay',
      'Cred', 'IRCTC', 'MakeMyTrip', 'BookMyShow', 'Dominos', 'McDonalds', 'Starbucks',
      'KFC', 'Pizza Hut', 'Apollo Pharmacy', 'PharmEasy', 'Netmeds', 'Tata 1mg',
      'Zerodha', 'Groww', 'Upstox', 'Airtel', 'Jio', 'Vodafone'
    ];

    final apps = <String>{};
    for (final t in _allTransactions) {
      if (!t.isCredit) {
        final identified = _identifyCorporateApp(t.description);
        if (identified != null) {
          apps.add(identified);
        }
      }
    }
    final sorted = apps.toList()..sort();
    return sorted.isNotEmpty ? sorted : recognizedAppNames.take(8).toList();
  }

  // Top Payees / Senders (Who money was paid to most often or highest sum)
  List<PayeeSummary> get topPaidSenders {
    final expenses = _allTransactions.where((t) => !t.isCredit && t.category != 'Self Transfer').toList();
    if (expenses.isEmpty) return [];

    final total = expenses.fold<double>(0.0, (s, t) => s + t.amount);
    final mapTotals = <String, double>{};
    final mapCounts = <String, int>{};

    for (final t in expenses) {
      final name = _cleanPayeeName(t.description);
      mapTotals[name] = (mapTotals[name] ?? 0.0) + t.amount;
      mapCounts[name] = (mapCounts[name] ?? 0) + 1;
    }

    final sorted = mapTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return sorted.take(15).map((e) {
      return PayeeSummary(
        name: e.key,
        totalAmount: e.value,
        count: mapCounts[e.key] ?? 1,
        percentage: total > 0 ? (e.value / total) * 100 : 0.0,
      );
    }).toList();
  }

  List<String> get availablePayees {
    return topPaidSenders.map((p) => p.name).toList();
  }

  // Check if a newly parsed transaction is a duplicate of an existing one (by UTR or same amount+type on same day)
  bool _isDuplicateTransaction(
    TransactionModel candidate,
    List<TransactionModel> pool, {
    bool isCrossChannelEmailFallback = false,
  }) {
    final candidateUtr = candidate.utrNumber;
    for (final existing in pool) {
      if (existing.rawSms == candidate.rawSms) return true;
      if (candidateUtr != null && candidateUtr.length >= 8) {
        final existingUtr = existing.utrNumber;
        if (existingUtr != null &&
            existingUtr == candidateUtr &&
            existing.isCredit == candidate.isCredit &&
            (existing.amount - candidate.amount).abs() < 0.01) {
          return true;
        }
      }
      // When checking Gmail fallback against SMS transactions:
      // if an SMS with the exact same amount and credit/debit type already arrived within 18 hours,
      // treat it as already received via SMS so we only import *missing* SMS transactions from Gmail.
      if (isCrossChannelEmailFallback) {
        if (existing.isCredit == candidate.isCredit &&
            (existing.amount - candidate.amount).abs() < 0.01 &&
            existing.dateTime.difference(candidate.dateTime).inHours.abs() <= 18) {
          return true;
        }
      }
    }
    return false;
  }

  // ==================== CREDIT CARD BILLS & SMART SMS PERSISTENCE ====================

  Future<void> _loadPersistedBillsAndSmartSms() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final billsJson = prefs.getStringList(_prefCreditCardBills) ?? [];
      _creditCardBills = billsJson
          .map((s) {
            try {
              return CreditCardBillModel.fromJson(s);
            } catch (_) {
              return null;
            }
          })
          .whereType<CreditCardBillModel>()
          .toList();
      _creditCardBills.sort((a, b) => a.dueDate.compareTo(b.dueDate));

      final smartJson = prefs.getStringList(_prefSmartSmsCache) ?? [];
      _allSmartSms = smartJson
          .map((s) {
            try {
              return SmartSmsModel.fromJson(s);
            } catch (_) {
              return null;
            }
          })
          .whereType<SmartSmsModel>()
          .toList();
      _allSmartSms.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    } catch (_) {}
  }

  Future<void> _saveCreditCardBills() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefCreditCardBills,
        _creditCardBills.map((b) => b.toJson()).toList(),
      );
    } catch (_) {}
  }

  Future<void> _saveSmartSmsCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final loanEnquiries = _allSmartSms.where((s) => s.isLoanEnquiry).toList();
      final others = _allSmartSms.where((s) => !s.isLoanEnquiry).toList();
      final cappedOthers = others.length > 600 ? others.sublist(0, 600) : others;
      final combined = [...loanEnquiries, ...cappedOthers]
        ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
      await prefs.setStringList(
        _prefSmartSmsCache,
        combined.map((s) => s.toJson()).toList(),
      );
    } catch (_) {}
  }

  void _mergeSmartSms(List<SmartSmsModel> incoming) {
    bool changed = false;
    for (final item in incoming) {
      final exists = _allSmartSms.any((existing) =>
          existing.body == item.body &&
          existing.dateTime.difference(item.dateTime).inMinutes.abs() < 10);
      if (!exists) {
        _allSmartSms.add(item);
        changed = true;
      }
    }
    // Also inspect existing transactions' rawSms for any loan/EMI/mandate insights
    for (final tx in _allTransactions) {
      final classified = SmartSmsModel.classifyMessage(
        sender: tx.bankName,
        body: tx.rawSms,
        dateTime: tx.dateTime,
      );
      if (classified != null) {
        final exists = _allSmartSms.any((existing) => existing.body == classified.body);
        if (!exists) {
          _allSmartSms.add(classified);
          changed = true;
        }
      }
    }
    if (changed) {
      _allSmartSms.sort((a, b) => b.dateTime.compareTo(a.dateTime));
      _saveSmartSmsCache();
    }
  }

  Future<bool> _registerDetectedCreditCardBill(
    CreditCardBillModel bill, {
    bool notifyIfDueSoon = false,
  }) async {
    final idx = _creditCardBills.indexWhere((b) =>
        b.id == bill.id ||
        (b.bankName.toLowerCase() == bill.bankName.toLowerCase() &&
            b.cardLast4 == bill.cardLast4 &&
            b.dueDate.year == bill.dueDate.year &&
            b.dueDate.month == bill.dueDate.month));

    if (idx == -1) {
      _creditCardBills.add(bill);
      _creditCardBills.sort((a, b) => a.dueDate.compareTo(b.dueDate));
      await _saveCreditCardBills();
      if (notifyIfDueSoon && (bill.isDueSoon || bill.isOverdue)) {
        await _notificationService.showCreditCardReminder(bill);
      }
      return true;
    } else {
      final existing = _creditCardBills[idx];
      if ((existing.totalAmountDue - bill.totalAmountDue).abs() > 0.01) {
        _creditCardBills[idx] = bill.copyWith(isPaid: existing.isPaid);
        await _saveCreditCardBills();
        return true;
      }
    }
    return false;
  }

  Future<void> markCreditCardBillPaid(String id, {bool isPaid = true}) async {
    final idx = _creditCardBills.indexWhere((b) => b.id == id);
    if (idx != -1) {
      _creditCardBills[idx] = _creditCardBills[idx].copyWith(isPaid: isPaid);
      await _saveCreditCardBills();
      notifyListeners();
    }
  }

  Future<void> addCustomCreditCardReminder(CreditCardBillModel bill) async {
    await _registerDetectedCreditCardBill(bill, notifyIfDueSoon: true);
    notifyListeners();
  }

  Future<void> removeCreditCardBill(String id) async {
    _creditCardBills.removeWhere((b) => b.id == id);
    await _saveCreditCardBills();
    notifyListeners();
  }

  Future<void> _checkAndNotifyCreditCardReminders() async {
    for (final bill in upcomingCreditCardBills) {
      if (bill.isDueSoon || bill.isOverdue) {
        await _notificationService.showCreditCardReminder(bill);
      }
    }
  }

  // Initialize and load transactions
  Future<void> initialize() async {
    await _loadPersistedBillsAndSmartSms();
    await loadTransactions();
    _startSmsListener();
    await syncFromSMS(limit: 120);
    await syncFromGmailAndRcs();
  }

  void _startSmsListener() {
    _smsService.listenForNewSMS().listen((sms) async {
      try {
        if (sms['isOtp'] == true && sms['otp'] != null) {
          final otp = sms['otp'] as OtpModel;
          if (!_allOtps.any((o) => o.code == otp.code && o.dateTime == otp.dateTime)) {
            _allOtps.insert(0, otp);
            notifyListeners();
          }
          return;
        }
        if (sms['smartSms'] != null && sms['smartSms'] is SmartSmsModel) {
          _mergeSmartSms([sms['smartSms'] as SmartSmsModel]);
          notifyListeners();
        }
        final body = sms['body'] as String? ?? '';
        final sender = sms['sender'] as String? ?? '';
        final date = sms['date'] as DateTime? ?? DateTime.now();
        if (body.isEmpty) return;

        // Check if it's a Credit Card bill reminder
        final bill = _parserService.parseCreditCardBill(
          text: body,
          sender: sender,
          receivedDate: date,
          source: sender.toLowerCase().contains('rbm.goog') ? 'RCS' : 'SMS',
        );
        if (bill != null) {
          await _registerDetectedCreditCardBill(bill, notifyIfDueSoon: true);
          notifyListeners();
        }

        final exists = await _repository.transactionExists(body);
        if (!exists) {
          TransactionModel? transaction;
          try {
            final aiResult = await _smsService.parseSmsWithAi(body)
                .timeout(const Duration(seconds: 8), onTimeout: () => null);
            if (aiResult != null && aiResult['isTransaction'] != false) {
              transaction = _parserService.createTransactionFromAiResult(
                aiResult: aiResult,
                smsBody: body,
                sender: sender,
                receivedDate: date,
              );
            }
          } catch (_) {}
          if (transaction == null) {
            transaction = _parserService.parseSMS(
              smsBody: body,
              sender: sender,
              receivedDate: date,
            );
          }
          if (transaction != null && !_isDuplicateTransaction(transaction, _allTransactions)) {
            await _repository.addTransaction(transaction);
            await _notificationService.showTransactionNotification(transaction);
            await loadTransactions();
          }
        }
      } catch (e) {
        /* SMS listener error ignored */
      }
    });
  }

  Future<void> loadTransactions() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _allTransactions = await _repository.getAllTransactions();
      _allTransactions.sort((a, b) => b.dateTime.compareTo(a.dateTime));
      _updateBankBalancesFromTransactions();
      _allOtps = List<OtpModel>.from(_smsService.cachedOtps);
      _mergeSmartSms(_smsService.cachedSmartSms);
      _applyFilters();
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> syncFromSMS({int? limit}) async {
    if (_isSyncing) return;
    _isSyncing = true;
    _error = null;
    _syncProcessedCount = 0;
    _syncTotalCount = 0;
    notifyListeners();

    try {
      final smsList = await _smsService.readExistingSMS(limit: limit);
      _allOtps = List<OtpModel>.from(_smsService.cachedOtps);
      _mergeSmartSms(_smsService.cachedSmartSms);

      // Scan all fetched messages for Credit Card Bills & Due Dates
      for (final sms in smsList) {
        final body = sms['body'] as String? ?? '';
        final sender = sms['sender'] as String? ?? '';
        final date = sms['date'] as DateTime? ?? DateTime.now();
        final source = sms['source'] as String? ?? 'SMS';
        final bill = _parserService.parseCreditCardBill(
          text: body,
          sender: sender,
          receivedDate: date,
          source: source,
        );
        if (bill != null) {
          await _registerDetectedCreditCardBill(bill);
        }
      }

      // Filter out SMS messages that already exist in DB
      final pendingSms = <Map<String, dynamic>>[];
      for (final sms in smsList) {
        final body = sms['body'] as String? ?? '';
        if (body.isEmpty) continue;
        final exists = await _repository.transactionExists(body);
        if (!exists) {
          pendingSms.add(sms);
        }
      }

      _syncTotalCount = pendingSms.length;
      notifyListeners();

      final newTransactions = <TransactionModel>[];
      const int batchSize = 10;

      for (int i = 0; i < pendingSms.length; i += batchSize) {
        final end = (i + batchSize < pendingSms.length) ? i + batchSize : pendingSms.length;
        final chunk = pendingSms.sublist(i, end);
        final bodies = chunk.map((s) => s['body'] as String).toList();

        List<Map<String, dynamic>?> aiResults = [];
        try {
          aiResults = await _smsService.parseSmsBatchWithAi(bodies)
              .timeout(const Duration(seconds: 18), onTimeout: () => List.filled(chunk.length, null));
        } catch (_) {
          aiResults = List.filled(chunk.length, null);
        }

        for (int j = 0; j < chunk.length; j++) {
          final sms = chunk[j];
          final body = sms['body'] as String;
          final sender = sms['sender'] as String;
          final date = sms['date'] as DateTime;
          final aiRes = (j < aiResults.length) ? aiResults[j] : null;

          TransactionModel? transaction;

          // 1. If AI successfully processed the SMS
          if (aiRes != null) {
            if (aiRes['isTransaction'] == true) {
              transaction = _parserService.createTransactionFromAiResult(
                aiResult: aiRes,
                smsBody: body,
                sender: sender,
                receivedDate: date,
              );
            }
          }

          // 2. Always run regex parser as fallback (especially important for RCS formatted credit alerts)
          if (transaction == null) {
            transaction = _parserService.parseSMS(
              smsBody: body,
              sender: sender,
              receivedDate: date,
            );
          }

          if (transaction != null &&
              !_isDuplicateTransaction(transaction, _allTransactions) &&
              !_isDuplicateTransaction(transaction, newTransactions)) {
            newTransactions.add(transaction);
          }

          // Detect bank balance in SMS
          final detectedBal = ParserService.extractAvailableBalance(body);
          if (detectedBal != null && _latestDetectedBankBalance == null) {
            _latestDetectedBankBalance = detectedBal;
            _latestDetectedBank = transaction?.bankName ?? _parserService.detectBank(sender.isNotEmpty ? sender : body);
          }
        }

        _syncProcessedCount = end;
        notifyListeners();
      }

      if (newTransactions.isNotEmpty) {
        await _repository.addTransactions(newTransactions);
        await loadTransactions();
      }

      await _checkAndNotifyCreditCardReminders();
      _isSyncing = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Syncs live RCS notifications, MMS rich cards, and Gmail messages (fallback for missing SMS transactions + Credit Card reminders + Loan Enquiries)
  Future<Map<String, int>> syncFromGmailAndRcs({bool manualTrigger = false}) async {
    if (_isEmailSyncing) {
      return {'transactions': 0, 'bills': 0, 'smartSms': 0};
    }
    _isEmailSyncing = true;
    notifyListeners();

    int importedTxCount = 0;
    int importedBillsCount = 0;
    int importedSmartCount = 0;

    try {
      final combinedPayloads = <Map<String, dynamic>>[];

      // 1. Drain live captured RCS & Gmail notifications
      final capturedNotifs = await EmailSyncService.drainCapturedNotifications(clear: true);
      combinedPayloads.addAll(capturedNotifs);

      // 2. Read RCS MMS messages from device
      final rcsMessages = await EmailSyncService.readRcsMessages(limit: 120);
      combinedPayloads.addAll(rcsMessages);

      // 3. Fetch Gmail financial emails if configured & enabled
      final gmailSettings = await EmailSyncService.getGmailSettings();
      if (gmailSettings['isConfigured'] == true &&
          (manualTrigger || gmailSettings['autoSync'] == true)) {
        final emails = await EmailSyncService.fetchRecentFinancialEmails(
          daysBack: 30,
          maxEmails: 45,
        );
        combinedPayloads.addAll(emails);
      }

      final newTransactions = <TransactionModel>[];
      final newSmartSms = <SmartSmsModel>[];

      for (final item in combinedPayloads) {
        final sender = (item['sender'] ?? 'Alert').toString();
        final body = (item['body'] ?? '').toString();
        final date = (item['date'] is DateTime)
            ? (item['date'] as DateTime)
            : DateTime.now();
        final source = (item['source'] ?? 'RCS').toString();

        if (body.isEmpty) continue;

        // A. Check for Credit Card Bill / Due Date Reminder
        final bill = _parserService.parseCreditCardBill(
          text: body,
          sender: sender,
          receivedDate: date,
          source: source,
        );
        if (bill != null) {
          final added = await _registerDetectedCreditCardBill(
            bill,
            notifyIfDueSoon: true,
          );
          if (added) importedBillsCount++;
        }

        // B. Check for Loan Enquiry or Useful Categorized SMS
        final smart = SmartSmsModel.classifyMessage(
          sender: sender,
          body: body,
          dateTime: date,
          source: source,
        );
        if (smart != null) {
          newSmartSms.add(smart);
          importedSmartCount++;
        }

        // C. Check for Transaction (Fallback if SMS was NOT received)
        final alreadyInDb = await _repository.transactionExists(body);
        if (!alreadyInDb) {
          final tx = _parserService.parseSMS(
            smsBody: body,
            sender: sender,
            receivedDate: date,
          );
          if (tx != null) {
            final isCrossChannel = source == 'Gmail';
            if (!_isDuplicateTransaction(
                  tx,
                  _allTransactions,
                  isCrossChannelEmailFallback: isCrossChannel,
                ) &&
                !_isDuplicateTransaction(
                  tx,
                  newTransactions,
                  isCrossChannelEmailFallback: isCrossChannel,
                )) {
              newTransactions.add(tx);
              importedTxCount++;
            }
          }
        }
      }

      if (newSmartSms.isNotEmpty) {
        _mergeSmartSms(newSmartSms);
      }

      if (newTransactions.isNotEmpty) {
        await _repository.addTransactions(newTransactions);
        await loadTransactions();
      }

      _lastEmailImportedCount = importedTxCount;
    } catch (e) {
      print('Error in syncFromGmailAndRcs: $e');
    } finally {
      _isEmailSyncing = false;
      notifyListeners();
    }

    return {
      'transactions': importedTxCount,
      'bills': importedBillsCount,
      'smartSms': importedSmartCount,
    };
  }

  Future<void> addManualTransaction(TransactionModel transaction) async {
    await addTransaction(transaction);
  }

  Future<void> checkBudgetAndNotify(double? budget) async {
    if (budget == null || budget <= 0) return;
    final monthSpends = currentMonthExpense;

    if (monthSpends >= budget * 0.8) {
      await _notificationService.showBudgetAlert(
        spent: monthSpends,
        budget: budget,
      );
    }
  }

  Future<void> addTransaction(TransactionModel transaction) async {
    try {
      await _repository.addTransaction(transaction);
      await loadTransactions();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> updateTransaction(TransactionModel transaction) async {
    try {
      await _repository.updateTransaction(transaction);
      await loadTransactions();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  /// Batch-updates the category for all transactions matching a merchant/description
  Future<int> batchUpdateCategoryForMerchant(String description, String newCategory) async {
    try {
      final target = description.trim().toLowerCase();
      if (target.isEmpty) return 0;

      int updatedCount = 0;
      for (final t in _allTransactions) {
        if (t.description.trim().toLowerCase() == target && t.category != newCategory) {
          await _repository.updateTransaction(t.copyWith(category: newCategory));
          updatedCount++;
        }
      }
      if (updatedCount > 0) {
        await loadTransactions();
      }
      return updatedCount;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return 0;
    }
  }

  Future<void> deleteTransaction(String id) async {
    try {
      await _repository.deleteTransaction(id);
      await loadTransactions();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  void setDateRange(DateRangeType type, {DateTime? start, DateTime? end}) {
    _dateRangeType = type;
    if (type == DateRangeType.custom) {
      _customStartDate = start;
      _customEndDate = end;
    }
    _applyFilters();
    notifyListeners();
  }

  void setCategoryFilter(String? category) {
    _selectedCategory = category;
    if (category != null) {
      _ensureResultsOrExpandDateRange();
    } else {
      _applyFilters();
    }
    notifyListeners();
  }

  void setBankFilter(String? bankName) {
    _selectedBank = bankName;
    if (bankName != null) {
      _ensureResultsOrExpandDateRange();
    } else {
      _applyFilters();
    }
    notifyListeners();
  }

  void setAppFilter(String? app) {
    _selectedApp = app;
    if (app != null) {
      _ensureResultsOrExpandDateRange();
    } else {
      _applyFilters();
    }
    notifyListeners();
  }

  void setPayeeFilter(String? payee) {
    _selectedPayee = payee;
    if (payee != null) {
      _ensureResultsOrExpandDateRange();
    } else {
      _applyFilters();
    }
    notifyListeners();
  }

  void setPaymentModeFilter(String? mode) {
    _selectedPaymentMode = mode;
    if (mode != null) {
      _ensureResultsOrExpandDateRange();
    } else {
      _applyFilters();
    }
    notifyListeners();
  }

  void setYearFilter(int? year) {
    _selectedYear = year;
    _applyFilters();
    notifyListeners();
  }

  void setOnlyWastedFilter(bool value) {
    _onlyWastedSpends = value;
    _applyFilters();
    notifyListeners();
  }

  void setTypeFilter(bool? isCredit) {
    _selectedType = isCredit;
    _applyFilters();
    notifyListeners();
  }

  void setOtpServiceFilter(String? service) {
    _selectedOtpService = service;
    notifyListeners();
  }

  void setOtpSenderFilter(String? sender) {
    _selectedOtpSender = sender;
    notifyListeners();
  }

  void clearOtpFilters() {
    _selectedOtpService = null;
    _selectedOtpSender = null;
    notifyListeners();
  }

  void _clearSubFiltersOnly() {
    _selectedCategory = null;
    _selectedBank = null;
    _selectedApp = null;
    _selectedPayee = null;
    _selectedPaymentMode = null;
    _selectedYear = null;
    _selectedType = null;
    _onlyWastedSpends = false;
  }

  void _ensureResultsOrExpandDateRange({double? expectedTotal}) {
    _applyFilters();
    final currentSum = filteredTotalAmount;
    final sumMismatch = expectedTotal != null &&
        expectedTotal > 0 &&
        (currentSum - expectedTotal).abs() > 1.0;

    if ((_filteredTransactions.isEmpty || sumMismatch) &&
        _dateRangeType != DateRangeType.all) {
      _dateRangeType = DateRangeType.all;
      _applyFilters();
    }
  }

  void drillDownAll() {
    _clearSubFiltersOnly();
    _applyFilters();
    notifyListeners();
  }

  void drillDownByType(bool? isCredit, {double? expectedTotal}) {
    _clearSubFiltersOnly();
    _selectedType = isCredit;
    _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    notifyListeners();
  }

  void drillDownByBank(String bankName, {double? expectedTotal}) {
    _clearSubFiltersOnly();
    _selectedBank = bankName;
    _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    notifyListeners();
  }

  void drillDownByApp(String appName, {double? expectedTotal}) {
    _clearSubFiltersOnly();
    _selectedApp = appName;
    _selectedType = false;
    _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    if (_filteredTransactions.isEmpty) {
      _selectedType = null;
      _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    }
    notifyListeners();
  }

  void drillDownByPayee(String payeeName, {double? expectedTotal}) {
    _clearSubFiltersOnly();
    _selectedPayee = payeeName;
    _selectedType = false;
    _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    if (_filteredTransactions.isEmpty) {
      _selectedType = null;
      _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    }
    notifyListeners();
  }

  void drillDownByCategory(String category, {double? expectedTotal}) {
    _clearSubFiltersOnly();
    _selectedCategory = category;
    final lowerCat = category.trim().toLowerCase();
    final isIncomeOrTransferCat = lowerCat == 'salary' ||
        lowerCat == 'refund' ||
        lowerCat == 'self transfer';
    final isUnifiedCreditCat =
        lowerCat == AppConstants.categoryCreditAutoPay.toLowerCase() ||
        lowerCat == 'credit, autopay & subscriptions';

    if (!isIncomeOrTransferCat && !isUnifiedCreditCat) {
      _selectedType = false;
    }
    _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    if (_filteredTransactions.isEmpty && _selectedType != null) {
      _selectedType = null;
      _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    }
    notifyListeners();
  }

  void drillDownByPaymentMode(String mode, {double? expectedTotal}) {
    _clearSubFiltersOnly();
    _selectedPaymentMode = mode;
    _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    notifyListeners();
  }

  void drillDownByWaste({double? expectedTotal}) {
    _clearSubFiltersOnly();
    _onlyWastedSpends = true;
    _selectedType = false;
    _ensureResultsOrExpandDateRange(expectedTotal: expectedTotal);
    notifyListeners();
  }

  void clearFilters() {
    _dateRangeType = DateRangeType.all;
    _clearSubFiltersOnly();
    _customStartDate = null;
    _customEndDate = null;
    _applyFilters();
    notifyListeners();
  }

  void _applyFilters() {
    var filtered = List<TransactionModel>.from(_allTransactions);

    DateTime? startDate;
    DateTime? endDate;

    switch (_dateRangeType) {
      case DateRangeType.today:
        startDate = app_date_utils.DateUtils.startOfToday;
        endDate = app_date_utils.DateUtils.endOfToday;
        break;
      case DateRangeType.week:
        startDate = app_date_utils.DateUtils.startOfWeek;
        endDate = app_date_utils.DateUtils.endOfWeek;
        break;
      case DateRangeType.month:
        startDate = app_date_utils.DateUtils.startOfMonth;
        endDate = app_date_utils.DateUtils.endOfMonth;
        break;
      case DateRangeType.sixMonths:
        final now = DateTime.now();
        startDate = DateTime(now.year, now.month - 5, 1);
        endDate = app_date_utils.DateUtils.endOfToday;
        break;
      case DateRangeType.year:
        final now = DateTime.now();
        startDate = DateTime(now.year - 1, now.month, 1);
        endDate = app_date_utils.DateUtils.endOfToday;
        break;
      case DateRangeType.all:
        break;
      case DateRangeType.custom:
        startDate = _customStartDate;
        endDate = _customEndDate;
        break;
    }

    if (startDate != null && endDate != null) {
      filtered = filtered.where((t) {
        return app_date_utils.DateUtils.isDateInRange(t.dateTime, startDate!, endDate!);
      }).toList();
    }

    if (_selectedYear != null) {
      filtered = filtered.where((t) => t.dateTime.year == _selectedYear).toList();
    }

    if (_selectedCategory != null) {
      final targetCat = _selectedCategory!.trim().toLowerCase();
      final isUnifiedCreditAutoPaySub =
          targetCat == AppConstants.categoryCreditAutoPay.toLowerCase() ||
          targetCat == 'credit, autopay & subscriptions';

      if (isUnifiedCreditAutoPaySub) {
        filtered = filtered.where((t) {
          return t.isCreditAutoPayOrSubscription() ||
              t.category.trim().toLowerCase() == targetCat;
        }).toList();
      } else {
        final normalizedTarget = CategorizationService().normalizeCategory(_selectedCategory!).trim().toLowerCase();
        filtered = filtered.where((t) {
          if (targetCat != 'self transfer' && t.category == 'Self Transfer') {
            return false;
          }
          final rawCat = t.category.trim().toLowerCase();
          final normCat = CategorizationService().normalizeCategory(t.category).trim().toLowerCase();
          if (rawCat == targetCat || normCat == targetCat || rawCat == normalizedTarget) {
            return true;
          }
          final corpApp = _identifyCorporateApp(t.description)?.toLowerCase();
          final cleanApp = AnalyticsService.cleanAppName(t.description).toLowerCase();
          final cleanPayee = _cleanPayeeName(t.description).toLowerCase();
          if (corpApp == targetCat || cleanApp == targetCat || cleanPayee == targetCat) {
            return true;
          }
          return false;
        }).toList();
      }
    }

    if (_selectedBank != null) {
      final targetBank = _selectedBank!.trim().toLowerCase();
      filtered = filtered.where((t) {
        if (t.category == 'Self Transfer') return false;
        final rawBank = t.bankName.trim();
        final normalizedBank = (rawBank.isNotEmpty && rawBank != 'Unknown') ? rawBank : 'Other Bank';
        final fallbackBank = (rawBank.isNotEmpty && rawBank != 'Unknown') ? rawBank : 'Bank';
        final last4 = ParserService.extractAccountLast4(t.rawSms);
        final keyWithLast4 = last4 != null ? '$fallbackBank (..$last4)' : fallbackBank;

        if (rawBank.toLowerCase() == targetBank) return true;
        if (normalizedBank.toLowerCase() == targetBank) return true;
        if (fallbackBank.toLowerCase() == targetBank) return true;
        if (keyWithLast4.toLowerCase() == targetBank) return true;
        if (targetBank.startsWith('${normalizedBank.toLowerCase()} (')) return true;
        if (targetBank.startsWith('${fallbackBank.toLowerCase()} (')) return true;
        return false;
      }).toList();
    }

    if (_selectedPaymentMode != null) {
      filtered = filtered.where((t) => t.paymentMode == _selectedPaymentMode).toList();
    }

    if (_selectedApp != null) {
      final targetApp = _selectedApp!.trim().toLowerCase();
      filtered = filtered.where((t) {
        if (t.category == 'Self Transfer') return false;
        final corpApp = _identifyCorporateApp(t.description)?.toLowerCase();
        final cleanApp = AnalyticsService.cleanAppName(t.description).toLowerCase();
        final cleanPayee = _cleanPayeeName(t.description).toLowerCase();
        final rawDesc = t.description.toLowerCase();
        return corpApp == targetApp ||
            cleanApp == targetApp ||
            cleanPayee == targetApp ||
            (targetApp.isNotEmpty && rawDesc.contains(targetApp));
      }).toList();
    }

    if (_selectedPayee != null) {
      final targetPayee = _selectedPayee!.trim().toLowerCase();
      filtered = filtered.where((t) {
        if (t.category == 'Self Transfer') return false;
        final cleanPayee = _cleanPayeeName(t.description).toLowerCase();
        final cleanApp = AnalyticsService.cleanAppName(t.description).toLowerCase();
        final corpApp = _identifyCorporateApp(t.description)?.toLowerCase();
        final rawDesc = t.description.toLowerCase();
        return cleanPayee == targetPayee ||
            cleanApp == targetPayee ||
            corpApp == targetPayee ||
            (targetPayee.isNotEmpty && rawDesc.contains(targetPayee));
      }).toList();
    }

    if (_onlyWastedSpends) {
      filtered = filtered.where((t) => !t.isCredit && t.isUselessSpend()).toList();
    }

    if (_selectedType != null) {
      filtered = filtered.where((t) => t.isCredit == _selectedType).toList();
    }

    filtered.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    _filteredTransactions = filtered;
  }

  Map<String, DateTime?> getCurrentDateRange() {
    switch (_dateRangeType) {
      case DateRangeType.today:
        return {
          'start': app_date_utils.DateUtils.startOfToday,
          'end': app_date_utils.DateUtils.endOfToday,
        };
      case DateRangeType.week:
        return {
          'start': app_date_utils.DateUtils.startOfWeek,
          'end': app_date_utils.DateUtils.endOfWeek,
        };
      case DateRangeType.month:
        return {
          'start': app_date_utils.DateUtils.startOfMonth,
          'end': app_date_utils.DateUtils.endOfMonth,
        };
      case DateRangeType.sixMonths:
        final now = DateTime.now();
        return {
          'start': DateTime(now.year, now.month - 5, 1),
          'end': app_date_utils.DateUtils.endOfToday,
        };
      case DateRangeType.year:
        final now = DateTime.now();
        return {
          'start': DateTime(now.year - 1, now.month, 1),
          'end': app_date_utils.DateUtils.endOfToday,
        };
      case DateRangeType.all:
        return {
          'start': null,
          'end': null,
        };
      case DateRangeType.custom:
        return {
          'start': _customStartDate,
          'end': _customEndDate,
        };
    }
  }

  // Filter ONLY legitimate consumer apps and merchants
  static String? _identifyCorporateApp(String raw) {
    final lower = raw.toLowerCase().trim();
    if (lower.contains('swiggy')) return 'Swiggy';
    if (lower.contains('zomato')) return 'Zomato';
    if (lower.contains('amazon')) return 'Amazon';
    if (lower.contains('flipkart')) return 'Flipkart';
    if (lower.contains('blinkit')) return 'Blinkit';
    if (lower.contains('zepto')) return 'Zepto';
    if (lower.contains('instamart')) return 'Instamart';
    if (lower.contains('uber')) return 'Uber';
    if (lower.contains('ola')) return 'Ola';
    if (lower.contains('rapido')) return 'Rapido';
    if (lower.contains('myntra')) return 'Myntra';
    if (lower.contains('ajio')) return 'Ajio';
    if (lower.contains('meesho')) return 'Meesho';
    if (lower.contains('netflix')) return 'Netflix';
    if (lower.contains('spotify')) return 'Spotify';
    if (lower.contains('prime video') || lower.contains('amazon prime')) return 'Prime Video';
    if (lower.contains('hotstar')) return 'Hotstar';
    if (lower.contains('bigbasket')) return 'BigBasket';
    if (lower.contains('dmart')) return 'DMart';
    if (lower.contains('paytm')) return 'Paytm';
    if (lower.contains('phonepe')) return 'PhonePe';
    if (lower.contains('google pay') || lower.contains('gpay')) return 'Google Pay';
    if (lower.contains('cred')) return 'Cred';
    if (lower.contains('irctc')) return 'IRCTC';
    if (lower.contains('makemytrip')) return 'MakeMyTrip';
    if (lower.contains('bookmyshow')) return 'BookMyShow';
    if (lower.contains('dominos') || lower.contains('domino\'s')) return 'Dominos';
    if (lower.contains('mcdonald')) return 'McDonalds';
    if (lower.contains('starbucks')) return 'Starbucks';
    if (lower.contains('kfc')) return 'KFC';
    if (lower.contains('pizza hut')) return 'Pizza Hut';
    if (lower.contains('apollo')) return 'Apollo Pharmacy';
    if (lower.contains('pharmeasy')) return 'PharmEasy';
    if (lower.contains('netmeds')) return 'Netmeds';
    if (lower.contains('1mg')) return 'Tata 1mg';
    if (lower.contains('zerodha')) return 'Zerodha';
    if (lower.contains('groww')) return 'Groww';
    if (lower.contains('upstox')) return 'Upstox';
    if (lower.contains('airtel')) return 'Airtel';
    if (lower.contains('jio')) return 'Jio';
    if (lower.contains('vodafone') || lower.contains('vi ')) return 'Vodafone';
    return null;
  }

  // Extract clean Payee / Receiver name (strips raw UPI addresses like user@okaxis)
  static String _cleanPayeeName(String raw) {
    final app = _identifyCorporateApp(raw);
    if (app != null) return app;

    var text = raw.trim();
    if (text.contains('@')) {
      final handle = text.split('@').first;
      text = handle.split('.').first;
    }

    text = text.replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ').trim();
    text = text.replaceAll(RegExp(r'\s+'), ' ');

    final bankingTerms = {
      'upi', 'vpa', 'imps', 'neft', 'rtgs', 'txn', 'transfer', 'ac', 'a c',
      'ref', 'reference', 'bank', 'payment', 'inr', 'rs', 'debited', 'credited',
      'sent', 'paid', 'account', 'card', 'pos', 'atm', 'nach', 'ecs'
    };

    final words = text.split(' ').where((w) => !bankingTerms.contains(w.toLowerCase()) && w.length > 1).toList();
    if (words.isEmpty) return 'Other Payee';

    return words.take(2).map((w) {
      if (w.isEmpty) return '';
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    }).join(' ');
  }

  @override
  void dispose() {
    _smsService.dispose();
    super.dispose();
  }
}
