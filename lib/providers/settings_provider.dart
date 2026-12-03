import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/app_constants.dart';
import '../services/gemini_service.dart';

class SettingsProvider with ChangeNotifier {
  bool _notificationsEnabled = true;
  double? _monthlyBudget;
  bool _isFirstLaunch = true;
  String? _geminiApiKey;
  
  // Theme mode: system (automatic), light, dark
  ThemeMode _themeMode = ThemeMode.system;

  // Manual Starting / Current Baseline Balance
  double? _manualCurrentBalance;
  DateTime? _manualBalanceSetAt;
  // Last automatically detected bank balance from incoming SMS
  double? _lastParsedBankBalance;
  String? _lastBankName;
  DateTime? _lastBankBalanceDetectedAt;

  double? get lastParsedBankBalance => _lastParsedBankBalance;
  String? get lastBankName => _lastBankName;
  DateTime? get lastBankBalanceDetectedAt => _lastBankBalanceDetectedAt;


  // Exclusion list for phone numbers, payees, UPI IDs, or loan amounts
  List<String> _excludedKeywords = [
    'sakthipandy96-4@okicici',
    '31900',
    '31870',
  ];

  bool get notificationsEnabled => _notificationsEnabled;
  double? get monthlyBudget => _monthlyBudget;
  bool get isFirstLaunch => _isFirstLaunch;
  String get geminiApiKey => _geminiApiKey ?? AppConstants.geminiApiKey;
  bool get hasCustomGeminiKey => _geminiApiKey != null && _geminiApiKey!.isNotEmpty;
  ThemeMode get themeMode => _themeMode;

  double? get manualCurrentBalance => _manualCurrentBalance;
  DateTime? get manualBalanceSetAt => _manualBalanceSetAt;
  List<String> get excludedKeywords => List.unmodifiable(_excludedKeywords);

  // Initialize settings from shared preferences
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    
    _notificationsEnabled = prefs.getBool(
      AppConstants.prefKeyNotificationsEnabled,
    ) ?? true;
    
    _monthlyBudget = prefs.getDouble(AppConstants.prefKeyMonthlyBudget);
    
    _isFirstLaunch = prefs.getBool(AppConstants.prefKeyFirstLaunch) ?? true;
    
    _geminiApiKey = prefs.getString(AppConstants.prefKeyGeminiApiKey);
    if (_geminiApiKey != null && _geminiApiKey!.isNotEmpty) {
      GeminiService.instance.setApiKey(_geminiApiKey);
    }

    final themeIndex = prefs.getInt('theme_mode_preference') ?? 0;
    if (themeIndex >= 0 && themeIndex < ThemeMode.values.length) {
      _themeMode = ThemeMode.values[themeIndex];
    }

    // Load manual baseline balance
    if (prefs.containsKey('manual_current_balance')) {
      _manualCurrentBalance = prefs.getDouble('manual_current_balance');
      final ms = prefs.getInt('manual_balance_set_at');
      if (ms != null) {
        _manualBalanceSetAt = DateTime.fromMillisecondsSinceEpoch(ms);
      }
    }

        if (prefs.containsKey('last_parsed_bank_balance')) {
      _lastParsedBankBalance = prefs.getDouble('last_parsed_bank_balance');
      _lastBankName = prefs.getString('last_bank_name');
      final ms = prefs.getInt('last_bank_balance_detected_at');
      if (ms != null) {
        _lastBankBalanceDetectedAt = DateTime.fromMillisecondsSinceEpoch(ms);
      }
    }

    // Load exclusions
    final savedExclusions = prefs.getStringList('user_excluded_keywords');
    if (savedExclusions != null && savedExclusions.isNotEmpty) {
      _excludedKeywords = savedExclusions;
    }
    
    notifyListeners();
  }

  // Update Theme Mode (system / light / dark)
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode_preference', mode.index);
  }

  // Set Manual Current Balance
    // Update automatically detected bank balance
  Future<void> updateBankBalance(double balance, String bank) async {
    _lastParsedBankBalance = balance;
    _lastBankName = bank;
    _lastBankBalanceDetectedAt = DateTime.now();
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('last_parsed_bank_balance', balance);
    await prefs.setString('last_bank_name', bank);
    await prefs.setInt('last_bank_balance_detected_at', _lastBankBalanceDetectedAt!.millisecondsSinceEpoch);
  }

  Future<void> setManualCurrentBalance(double? balance) async {
    _manualCurrentBalance = balance;
    _manualBalanceSetAt = balance != null ? DateTime.now() : null;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    if (balance != null) {
      await prefs.setDouble('manual_current_balance', balance);
      await prefs.setInt('manual_balance_set_at', _manualBalanceSetAt!.millisecondsSinceEpoch);
    } else {
      await prefs.remove('manual_current_balance');
      await prefs.remove('manual_balance_set_at');
    }
  }

  // Add an excluded payee, UPI id, phone number, or loan amount
  Future<void> addExclusion(String keyword) async {
    final trimmed = keyword.trim().toLowerCase();
    if (trimmed.isEmpty || _excludedKeywords.any((k) => k.toLowerCase() == trimmed)) return;
    _excludedKeywords.add(trimmed);
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('user_excluded_keywords', _excludedKeywords);
  }

  // Remove an exclusion
  Future<void> removeExclusion(String keyword) async {
    _excludedKeywords.removeWhere((k) => k.toLowerCase() == keyword.trim().toLowerCase());
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('user_excluded_keywords', _excludedKeywords);
  }

  // Check if a transaction or SMS body/merchant should be excluded
  bool isExcluded(String text, double? amount) {
    final lower = text.toLowerCase();
    for (final k in _excludedKeywords) {
      final keyLower = k.toLowerCase().trim();
      if (keyLower.isEmpty) continue;
      // Check numeric amount match (e.g., 31900, 31870)
      if (amount != null && double.tryParse(keyLower) != null) {
        if ((amount - double.parse(keyLower)).abs() < 0.01) {
          return true;
        }
      }
      if (lower.contains(keyLower)) {
        return true;
      }
    }
    return false;
  }

  // Update Gemini API key
  Future<void> setGeminiApiKey(String? key) async {
    final trimmed = key?.trim();
    _geminiApiKey = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    GeminiService.instance.setApiKey(_geminiApiKey);
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    if (_geminiApiKey != null) {
      await prefs.setString(AppConstants.prefKeyGeminiApiKey, _geminiApiKey!);
    } else {
      await prefs.remove(AppConstants.prefKeyGeminiApiKey);
    }
  }

  // Set notifications enabled
  Future<void> setNotificationsEnabled(bool enabled) async {
    _notificationsEnabled = enabled;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefKeyNotificationsEnabled, enabled);
  }

  // Set monthly budget
  Future<void> setMonthlyBudget(double? budget) async {
    _monthlyBudget = budget;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    if (budget != null) {
      await prefs.setDouble(AppConstants.prefKeyMonthlyBudget, budget);
    } else {
      await prefs.remove(AppConstants.prefKeyMonthlyBudget);
    }
  }

  // Mark first launch as complete
  Future<void> completeFirstLaunch() async {
    _isFirstLaunch = false;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefKeyFirstLaunch, false);
  }

  // Clear all settings
  Future<void> clearAllSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    
    _notificationsEnabled = true;
    _monthlyBudget = null;
    _isFirstLaunch = true;
    _geminiApiKey = null;
    _themeMode = ThemeMode.system;
    _manualCurrentBalance = null;
    _manualBalanceSetAt = null;
    _excludedKeywords = [
      'sakthipandy96-4@okicici',
      '31900',
      '31870',
    ];
    GeminiService.instance.setApiKey(null);
    
    notifyListeners();
  }
}
