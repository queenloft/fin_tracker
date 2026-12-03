import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/currency_formatter.dart';
import '../data/models/transaction_model.dart';
import '../providers/transaction_provider.dart';
import '../providers/settings_provider.dart';
import 'gemini_service.dart';
import 'notification_service.dart';

class VoiceAssistantResponse {
  final String spokenText;
  final String? displayDetails;
  final TransactionModel? addedTransaction;
  final String? navigationAction; // e.g. 'dashboard', 'analytics', 'activity', 'waste', 'settings', 'sync', 'filter_...'
  final bool success;

  VoiceAssistantResponse({
    required this.spokenText,
    this.displayDetails,
    this.addedTransaction,
    this.navigationAction,
    this.success = true,
  });
}

class VoiceAssistantService {
  static final VoiceAssistantService instance = VoiceAssistantService._internal();
  factory VoiceAssistantService() => instance;
  VoiceAssistantService._internal();

  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _flutterTts = FlutterTts();

  bool _isSpeechInitialized = false;
  bool _isListening = false;
  bool _isSpeaking = false;

  // Voice Language: 'en_IN' (English - India) or 'ta_IN' (Tamil - India)
  String _currentLocale = 'ta_IN'; // Default to Tamil supported
  String get currentLocale => _currentLocale;

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;

  void setLocale(String locale) {
    _currentLocale = locale;
    _flutterTts.setLanguage(locale == 'ta_IN' ? 'ta-IN' : 'en-IN');
  }

  Future<bool> initSpeech() async {
    if (_isSpeechInitialized) return true;
    try {
      _isSpeechInitialized = await _speech.initialize(
        onError: (val) => debugPrint('STT Error: $val'),
        onStatus: (val) => debugPrint('STT Status: $val'),
      );
      await _flutterTts.setLanguage(_currentLocale == 'ta_IN' ? 'ta-IN' : 'en-IN');
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setSpeechRate(0.5);
      _flutterTts.setCompletionHandler(() {
        _isSpeaking = false;
      });
      return _isSpeechInitialized;
    } catch (e) {
      debugPrint('Voice init failed: $e');
      return false;
    }
  }

  Future<void> startListening({
    required Function(String text) onResult,
    required VoidCallback onListeningComplete,
  }) async {
    final ready = await initSpeech();
    if (!ready) return;

    _isListening = true;
    final options = stt.SpeechListenOptions(
      listenMode: stt.ListenMode.confirmation,
      cancelOnError: true,
      partialResults: true,
      onDevice: false,
    );

    await _speech.listen(
      onResult: (result) {
        onResult(result.recognizedWords);
        if (result.finalResult) {
          _isListening = false;
          onListeningComplete();
        }
      },
      localeId: _currentLocale,
      listenOptions: options,
    );
  }

  Future<void> stopListening() async {
    if (_isListening) {
      await _speech.stop();
      _isListening = false;
    }
  }

  Future<void> speak(String text) async {
    if (text.isEmpty) return;
    try {
      await _flutterTts.stop();
      _isSpeaking = true;
      await _flutterTts.speak(text);
    } catch (e) {
      debugPrint('TTS speak error: $e');
      _isSpeaking = false;
    }
  }

  Future<void> stopSpeaking() async {
    if (_isSpeaking) {
      await _flutterTts.stop();
      _isSpeaking = false;
    }
  }

  bool _containsTamilScript(String text) {
    return RegExp(r'[\u0B80-\u0BFF]').hasMatch(text);
  }

  /// Process natural voice command supporting:
  /// 1. Instant offline cash expense logging (e.g. "Tea 20 cash", "spent 150 on coffee", "₹200 petrol")
  /// 2. Weekly comparative summary ("How was my spending this week?")
  /// 3. Spendable balance recall ("What's my balance?")
  /// 4. Monthly budget status & utilization ("How much have I spent this month?")
  /// 5. In-app navigation actions (analytics, activity, waste, settings, sync)
  /// 6. Deep conversational reasoning via Gemini AI
  Future<VoiceAssistantResponse> processVoiceCommand({
    required String query,
    required TransactionProvider transactionProvider,
    required SettingsProvider settingsProvider,
  }) async {
    final rawLower = query.toLowerCase().trim();
    if (rawLower.isEmpty) {
      return VoiceAssistantResponse(
        spokenText: "I didn't catch that. Please speak again.",
        displayDetails: "Empty voice query",
        success: false,
      );
    }

    final allTx = transactionProvider.allTransactions;
    final now = DateTime.now();
    final isTamilQuery = _containsTamilScript(query) ||
        rawLower.contains('selavu') ||
        rawLower.contains('varavu') ||
        rawLower.contains('kaasu') ||
        rawLower.contains('panam') ||
        rawLower.contains('meethi') ||
        rawLower.contains('evvalavu');

    // ==========================================
    // 1. APP OPERATOR COMMANDS (App Navigation & Controls)
    // ==========================================
    if (rawLower.contains('sync') || rawLower.contains('refresh') || rawLower.contains('புதுப்பி') || rawLower.contains('அப்டேட்')) {
      await transactionProvider.syncFromSMS(limit: 200);
      final reply = isTamilQuery
          ? "வங்கி குறுஞ்செய்திகள் (SMS) அனைத்தும் வெற்றிகரமாக புதுப்பிக்கப்பட்டன."
          : "SMS sync complete. Your transactions have been refreshed.";
      return VoiceAssistantResponse(
        spokenText: reply,
        displayDetails: "SMS Re-synced",
        navigationAction: 'sync',
      );
    }

    if (rawLower.contains('analytics') || rawLower.contains('graph') || rawLower.contains('chart') || rawLower.contains('வரைபடம்') || rawLower.contains('அனலிடிக்ஸ்')) {
      final reply = isTamilQuery ? "அனலிடிக்ஸ் வரைபட பக்கத்திற்கு செல்கிறேன்." : "Opening Analytics screen.";
      return VoiceAssistantResponse(spokenText: reply, displayDetails: "Opened Analytics", navigationAction: 'navigate_analytics');
    }

    if (rawLower.contains('activity') || rawLower.contains('transactions') || rawLower.contains('history') || rawLower.contains('பரிவர்த்தனை') || rawLower.contains('பட்டியல்')) {
      final reply = isTamilQuery ? "பரிவர்த்தனை விவரங்கள் பக்கத்திற்கு செல்கிறேன்." : "Navigating to Activity screen.";
      return VoiceAssistantResponse(spokenText: reply, displayDetails: "Opened Activity", navigationAction: 'navigate_activity');
    }

    if (rawLower.contains('waste') || rawLower.contains('useless') || rawLower.contains('தேவையற்ற') || rawLower.contains('வீண்')) {
      final reply = isTamilQuery ? "வீண் செலவு ஆய்வு பக்கத்திற்கு செல்கிறேன்." : "Navigating to AI Waste Analysis.";
      return VoiceAssistantResponse(spokenText: reply, displayDetails: "Opened Waste Analysis", navigationAction: 'navigate_waste');
    }

    if (rawLower.contains('settings') || rawLower.contains('அமைப்பு')) {
      final reply = isTamilQuery ? "அமைப்புகள் பக்கத்திற்கு செல்கிறேன்." : "Opening Settings screen.";
      return VoiceAssistantResponse(spokenText: reply, displayDetails: "Opened Settings", navigationAction: 'navigate_settings');
    }

    if (rawLower.contains('show income') || rawLower.contains('only income') || rawLower.contains('வருமானம் மட்டும்')) {
      transactionProvider.setTypeFilter(true);
      final reply = isTamilQuery ? "வருமான பரிவர்த்தனைகள் மட்டும் காட்டப்படுகிறது." : "Filtering by income transactions.";
      return VoiceAssistantResponse(spokenText: reply, displayDetails: "Filter: Income Only", navigationAction: 'navigate_activity');
    }

    if (rawLower.contains('show expense') || rawLower.contains('only expense') || rawLower.contains('செலவு மட்டும்')) {
      transactionProvider.setTypeFilter(false);
      final reply = isTamilQuery ? "செலவுகள் மட்டும் காட்டப்படுகிறது." : "Filtering by expense transactions.";
      return VoiceAssistantResponse(spokenText: reply, displayDetails: "Filter: Expenses Only", navigationAction: 'navigate_activity');
    }

    // ==========================================
    // 2. MANUAL CASH EXPENSE LOGGING (Instant Offline Fast-Path)
    // ==========================================
    final amtMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(rawLower);
    final isSpendIntent = rawLower.contains('spent') ||
        rawLower.contains('paid') ||
        rawLower.contains('spend') ||
        rawLower.contains('selavu') ||
        rawLower.contains('செலவு') ||
        rawLower.contains('koduthen') ||
        rawLower.contains('கொடுத்தேன்') ||
        rawLower.contains('cash') ||
        rawLower.contains('petrol') ||
        rawLower.contains('tea') ||
        rawLower.contains('coffee') ||
        rawLower.contains('lunch') ||
        rawLower.contains('dinner') ||
        rawLower.contains('auto') ||
        rawLower.contains('uber') ||
        rawLower.contains('ola');

    if (amtMatch != null && isSpendIntent) {
      final amt = double.tryParse(amtMatch.group(1) ?? '0') ?? 0.0;
      if (amt > 0) {
        String note = rawLower
            .replaceAll(amtMatch.group(1)!, '')
            .replaceAll(RegExp(r'\b(spent|paid|spend|cash|for|on|at|in|rupees|rs|inr|roobai|rupaai|selavu|செலவு|ரூபாய்|கு|ku)\b', caseSensitive: false), ' ')
            .trim();
        if (note.isEmpty) note = 'Cash Expense';

        final cat = _guessCategory(note);
        final tx = TransactionModel(
          id: const Uuid().v4(),
          dateTime: DateTime.now(),
          amount: amt,
          isCredit: false,
          category: cat,
          description: 'Cash: $note',
          bankName: 'Cash Wallet',
          rawSms: 'Voice Logged: Spent $amt on $note',
        );

        await transactionProvider.addManualTransaction(tx);

        if (settingsProvider.manualCurrentBalance != null) {
          final updated = settingsProvider.manualCurrentBalance! - amt;
          await settingsProvider.setManualCurrentBalance(updated);
        }

        // Proactive waste prevention nudge
        _checkFoodWasteAlert(allTx, tx);

        final spoken = isTamilQuery
            ? "$note க்காக ${CurrencyFormatter.format(amt)} செலவு வெற்றிகரமாக பதியப்பட்டது."
            : "Recorded cash expense of ${CurrencyFormatter.format(amt)} for $note. Spendable balance adjusted.";

        return VoiceAssistantResponse(
          spokenText: spoken,
          displayDetails: "₹$amt ($cat) Logged",
          addedTransaction: tx,
          success: true,
        );
      }
    }

    // ==========================================
    // 3. BALANCE RECALL (English & Tamil)
    // ==========================================
    if (rawLower.contains('balance') ||
        rawLower.contains('balance evvalavu') ||
        rawLower.contains('இருப்பு') ||
        rawLower.contains('meethi panam') ||
        rawLower.contains('எவ்வளவு பணம்')) {
      final bal = settingsProvider.manualCurrentBalance ?? transactionProvider.filteredNetBalance;
      final spoken = isTamilQuery
          ? "உங்கள் தற்போதைய வங்கி இருப்புத்தொகை ${CurrencyFormatter.format(bal)}."
          : "Your current spendable balance is ${CurrencyFormatter.format(bal)}.";
      return VoiceAssistantResponse(
        spokenText: spoken,
        displayDetails: "Spendable Balance: ${CurrencyFormatter.format(bal)}",
      );
    }

    // ==========================================
    // 4. WEEKLY COMPARATIVE CONVERSATIONAL SUMMARY
    // ==========================================
    if (rawLower.contains('this week') ||
        rawLower.contains('spending this week') ||
        rawLower.contains('weekly spend') ||
        rawLower.contains('weekly summary') ||
        rawLower.contains('இந்த வாரம்') ||
        rawLower.contains('வாரம் செலவு')) {
      final currentWeekStart = now.subtract(Duration(days: now.weekday - 1));
      final currentWeekMidnight = DateTime(currentWeekStart.year, currentWeekStart.month, currentWeekStart.day);
      final lastWeekStart = currentWeekMidnight.subtract(const Duration(days: 7));

      final thisWeekExpenses = allTx.where((t) =>
          !t.isCredit &&
          !t.category.toLowerCase().contains('transfer') &&
          t.dateTime.isAfter(currentWeekMidnight)).toList();

      final lastWeekExpenses = allTx.where((t) =>
          !t.isCredit &&
          !t.category.toLowerCase().contains('transfer') &&
          t.dateTime.isAfter(lastWeekStart) &&
          t.dateTime.isBefore(currentWeekMidnight)).toList();

      final thisWeekTotal = thisWeekExpenses.fold<double>(0.0, (sum, t) => sum + t.amount);
      final lastWeekTotal = lastWeekExpenses.fold<double>(0.0, (sum, t) => sum + t.amount);

      String topExpenseDesc = '';
      double topExpenseAmt = 0.0;
      for (final t in thisWeekExpenses) {
        if (t.amount > topExpenseAmt) {
          topExpenseAmt = t.amount;
          topExpenseDesc = t.description.isNotEmpty ? t.description : t.category;
        }
      }

      String comparisonStr = '';
      if (lastWeekTotal > 0) {
        final diff = ((thisWeekTotal - lastWeekTotal) / lastWeekTotal) * 100;
        if (diff > 0) {
          comparisonStr = '${diff.abs().toStringAsFixed(0)}% higher than last week';
        } else {
          comparisonStr = '${diff.abs().toStringAsFixed(0)}% lower than last week';
        }
      } else {
        comparisonStr = 'first tracked week';
      }

      final spoken = isTamilQuery
          ? "இந்த வாரம் நீங்கள் ${CurrencyFormatter.format(thisWeekTotal)} செலவு செய்துள்ளீர்கள். ${topExpenseAmt > 0 ? 'அதிகபட்சமாக $topExpenseDesc க்கு ${CurrencyFormatter.format(topExpenseAmt)}.' : ''}"
          : "You spent ${CurrencyFormatter.format(thisWeekTotal)}, which is $comparisonStr. ${topExpenseAmt > 0 ? 'Your top expense was $topExpenseDesc at ${CurrencyFormatter.format(topExpenseAmt)}.' : ''}";

      return VoiceAssistantResponse(
        spokenText: spoken,
        displayDetails: "Week: ${CurrencyFormatter.format(thisWeekTotal)} ($comparisonStr)",
      );
    }

    // ==========================================
    // 5. MONTHLY BUDGET / SPENT (English & Tamil)
    // ==========================================
    if (rawLower.contains('budget') ||
        rawLower.contains('monthly limit') ||
        rawLower.contains('இந்த மாதம் செலவு') ||
        rawLower.contains('spent this month')) {
      final budget = settingsProvider.monthlyBudget;
      final thisMonthStart = DateTime(now.year, now.month, 1);
      final monthSpends = allTx
          .where((t) => !t.isCredit && t.dateTime.isAfter(thisMonthStart))
          .fold<double>(0.0, (sum, t) => sum + t.amount);

      if (budget == null || budget <= 0) {
        final spoken = isTamilQuery
            ? "இந்த மாதம் நீங்கள் ${CurrencyFormatter.format(monthSpends)} செலவு செய்துள்ளீர்கள். மாத வரம்பு எதுவும் அமைக்கப்படவில்லை."
            : "You've spent ${CurrencyFormatter.format(monthSpends)} this month with no limit set.";
        return VoiceAssistantResponse(
          spokenText: spoken,
          displayDetails: "This Month Spends: ${CurrencyFormatter.format(monthSpends)}",
        );
      }

      final remaining = budget - monthSpends;
      final pct = (monthSpends / budget) * 100;
      String spoken;
      if (monthSpends >= budget) {
        spoken = isTamilQuery
            ? "எச்சரிக்கை! உங்கள் மாதாந்திர வரம்பான ${CurrencyFormatter.format(budget)} ஐ தாண்டிவிட்டீர்கள். மொத்த செலவு ${CurrencyFormatter.format(monthSpends)}."
            : "Alert! You have exceeded your monthly limit of ${CurrencyFormatter.format(budget)}. Total spent is ${CurrencyFormatter.format(monthSpends)}.";
      } else {
        spoken = isTamilQuery
            ? "இந்த மாதம் நீங்கள் ${CurrencyFormatter.format(monthSpends)} செலவு செய்துள்ளீர்கள் (${pct.toStringAsFixed(0)}%). மீதம் ${CurrencyFormatter.format(remaining)} உள்ளது."
            : "You've spent ${CurrencyFormatter.format(monthSpends)} out of your ${CurrencyFormatter.format(budget)} limit (${pct.toStringAsFixed(0)}% used). You have ${CurrencyFormatter.format(remaining)} left.";
      }
      return VoiceAssistantResponse(
        spokenText: spoken,
        displayDetails: "Budget: ${pct.toStringAsFixed(0)}% utilized",
      );
    }

    // ==========================================
    // 6. GEMINI AI WITH MULTILINGUAL TAMIL/ENGLISH INTELLIGENCE
    // ==========================================
    try {
      final apiKey = settingsProvider.geminiApiKey;
      if (apiKey.isNotEmpty) {
        final recentSample = allTx.take(40).map((t) => {
          'date': DateFormat('yyyy-MM-dd').format(t.dateTime),
          'amount': t.amount,
          'type': t.isCredit ? 'credit' : 'debit',
          'category': t.category,
          'desc': t.description,
          'bank': t.bankName,
        }).toList();

        final prompt = '''
You are the Voice Assistant for the FinTracker app supporting both English and Tamil languages.
Current date: ${DateFormat('yyyy-MM-dd').format(now)}.
User prompt: "$query"

Transactions data:
${jsonEncode(recentSample)}

Instructions:
1. Answer in the same language as the user (If Tamil or Tanglish, reply in clear spoken Tamil script; otherwise English).
2. Answer concisely in 1-2 spoken sentences suited for speech synthesis.
3. If user wants to log spend, return:
{"action": "add_spend", "amount": 100, "category": "Food & Dining", "description": "Coffee", "spoken": "Recorded 100 for Coffee."}
4. If user wants to open/navigate to an app section, return:
{"action": "navigate", "target": "analytics|activity|waste|settings", "spoken": "Opening Analytics."}
5. Otherwise:
{"action": "answer", "spoken": "Your answer text", "details": "Short summary"}
Respond strictly with valid JSON.
''';

        for (final modelName in GeminiService.candidateModels) {
          try {
            final model = GenerativeModel(model: modelName, apiKey: apiKey);
            final resp = await model.generateContent([Content.text(prompt)]);
            final text = resp.text;
            if (text != null && text.isNotEmpty) {
              final clean = text.replaceAll('```json', '').replaceAll('```', '').trim();
              final decoded = jsonDecode(clean) as Map<String, dynamic>;

              if (decoded['action'] == 'add_spend') {
                final amt = (decoded['amount'] as num?)?.toDouble() ?? 0.0;
                final cat = decoded['category'] as String? ?? 'Others';
                final desc = decoded['description'] as String? ?? 'Cash Expense';
                final spoken = decoded['spoken'] as String? ?? 'Recorded expense.';

                if (amt > 0) {
                  final tx = TransactionModel(
                    id: const Uuid().v4(),
                    dateTime: DateTime.now(),
                    amount: amt,
                    isCredit: false,
                    category: cat,
                    description: 'Cash: $desc',
                    bankName: 'Cash Wallet',
                    rawSms: 'Voice Logged: Spent $amt on $desc',
                  );
                  await transactionProvider.addManualTransaction(tx);
                  if (settingsProvider.manualCurrentBalance != null) {
                    final updated = settingsProvider.manualCurrentBalance! - amt;
                    await settingsProvider.setManualCurrentBalance(updated);
                  }
                  return VoiceAssistantResponse(
                    spokenText: spoken,
                    displayDetails: "₹$amt on $desc logged",
                    addedTransaction: tx,
                    success: true,
                  );
                }
              }

              if (decoded['action'] == 'navigate') {
                final target = decoded['target'] as String? ?? 'activity';
                final spoken = decoded['spoken'] as String? ?? 'Opening screen.';
                return VoiceAssistantResponse(
                  spokenText: spoken,
                  displayDetails: "Navigating to $target",
                  navigationAction: 'navigate_$target',
                );
              }

              final spoken = decoded['spoken'] as String? ?? "I found your transaction details.";
              final details = decoded['details'] as String?;
              return VoiceAssistantResponse(spokenText: spoken, displayDetails: details);
            }
          } catch (_) {
            continue;
          }
        }
      }
    } catch (e) {
      debugPrint('AI Voice Query Error: $e');
    }

    final fallback = isTamilQuery
        ? "மன்னிக்கவும், அந்த தகவலை கண்டுபிடிக்க முடியவில்லை. உங்கள் இருப்பு, மாதாந்திர செலவு அல்லது பணப் பரிவர்த்தனையை நீங்கள் கேட்கலாம்."
        : "I couldn't find matching transactions. You can ask for your spendable balance, weekly summary, or log cash expenses.";

    return VoiceAssistantResponse(
      spokenText: fallback,
      displayDetails: "No matching records found",
    );
  }

  static void _checkFoodWasteAlert(List<TransactionModel> allTx, TransactionModel newTx) {
    if (newTx.category != 'Food & Dining') return;

    final fortyEightHoursAgo = DateTime.now().subtract(const Duration(hours: 48));
    final recentFoodOrders = allTx.where((t) =>
        !t.isCredit &&
        t.category == 'Food & Dining' &&
        t.dateTime.isAfter(fortyEightHoursAgo)).toList();

    final count = recentFoodOrders.length + 1;
    final totalSpent = recentFoodOrders.fold<double>(newTx.amount, (sum, t) => sum + t.amount);

    if (count >= 3) {
      NotificationService.instance.showWastePreventionNudge(
        title: '🍔 Food Delivery Alert',
        message: "You've ordered food $count times in 48 hours (₹${totalSpent.toStringAsFixed(0)}). Consider setting a weekly food cap!",
      );
    }
  }

  static String _guessCategory(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('coffee') || lower.contains('tea') || lower.contains('காபி') || lower.contains('டீ') || lower.contains('உணவு') || lower.contains('food') || lower.contains('lunch') || lower.contains('dinner') || lower.contains('swiggy') || lower.contains('zomato')) {
      return 'Food & Dining';
    }
    if (lower.contains('petrol') || lower.contains('diesel') || lower.contains('பெட்ரோல்') || lower.contains('fuel') || lower.contains('uber') || lower.contains('ola') || lower.contains('auto') || lower.contains('bus')) {
      return 'Travel';
    }
    if (lower.contains('milk') || lower.contains('பால்') || lower.contains('grocery') || lower.contains('மளிகை') || lower.contains('mart')) {
      return 'Groceries';
    }
    if (lower.contains('movie') || lower.contains('திரைப்படம்') || lower.contains('cinema') || lower.contains('game')) {
      return 'Entertainment';
    }
    if (lower.contains('medicine') || lower.contains('மருந்து') || lower.contains('doctor') || lower.contains('hospital')) {
      return 'Healthcare';
    }
    if (lower.contains('recharge') || lower.contains('மின்சாரம்') || lower.contains('bill') || lower.contains('current bill')) {
      return 'Bills & Utilities';
    }
    return 'Others';
  }
}
