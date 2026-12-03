import 'dart:convert';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../core/constants/app_constants.dart';

class GeminiService {
  static final GeminiService instance = GeminiService._internal();
  factory GeminiService() => instance;
  GeminiService._internal();

  static const List<String> candidateModels = [
    'gemini-3.5-flash',
    'gemini-3.8-flash',
    'gemini-flash-latest',
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-flash-lite-latest',
    'gemini-2.5-flash',
    'gemini-1.5-flash',
    'gemini-pro',
  ];

  String? _workingModel;
  String? _customApiKey;

  void setApiKey(String? key) {
    _customApiKey = key?.trim();
    _workingModel = null;
  }

  String get activeApiKey {
    if (_customApiKey != null && _customApiKey!.isNotEmpty) {
      return _customApiKey!;
    }
    return AppConstants.geminiApiKey;
  }

  String? get currentWorkingModel => _workingModel;

  // Parse a batch of SMS messages in one single AI API call
  Future<List<Map<String, dynamic>?>> parseSmsBatch(List<String> smsBodies) async {
    final apiKey = activeApiKey;
    if (apiKey.isEmpty || smsBodies.isEmpty) {
      return List.filled(smsBodies.length, null);
    }

    final buffer = StringBuffer();
    for (int i = 0; i < smsBodies.length; i++) {
      buffer.writeln('--- SMS #$i ---');
      buffer.writeln(smsBodies[i]);
    }

    final prompt = '''
You are an expert financial AI assistant for an Indian expense tracker app.
Analyze each of the following ${smsBodies.length} bank or financial SMS messages:

${buffer.toString()}

For EACH message #i:
Determine if it is an actual financial debit (expense/payment) or credit (income/deposit/refund/salary) transaction.
If it is an OTP, promotional deal, reward points notice, or non-transaction alert, set "isTransaction": false.

If it IS a valid transaction, accurately extract:
- "index": (integer) matching the SMS #
- "isTransaction": true
- "amount": (number) exact amount debited or credited. NEVER use account balance ("Avl Bal", "Bal") as amount.
- "type": "debit" (for spent, paid, debited, withdrawn, sent to) OR "credit" (for received, credited, salary, deposited, refund, cashback).
- "category": Pick best category from ONLY:
  ["Food Delivery", "Groceries", "Transport", "Online Shopping", "Bills & Utilities", "EMI", "Rent", "Salary", "Entertainment", "Subscriptions", "Health & Medical", "Education", "Investment", "Refund", "Other"]
- "merchant": Clean merchant or payee/payer name (e.g. Swiggy, Zomato, Uber, Amazon, Ramesh, etc.)
- "paymentMode": "UPI", "Debit Card", "Credit Card", "NetBanking", "ATM", or "Unknown"

Return strictly a valid JSON array of objects with NO markdown formatting:
[
  {"index": 0, "isTransaction": true, "amount": 250.0, "type": "debit", "category": "Food Delivery", "merchant": "Swiggy", "paymentMode": "UPI"},
  {"index": 1, "isTransaction": false}
]
''';

    final modelsToTry = _workingModel != null
        ? [_workingModel!, ...candidateModels.where((m) => m != _workingModel)]
        : candidateModels;

    for (final modelName in modelsToTry) {
      try {
        final model = GenerativeModel(
          model: modelName,
          apiKey: apiKey,
        );

        final response = await model.generateContent([Content.text(prompt)]);
        final responseText = response.text;
        if (responseText == null || responseText.isEmpty) continue;

        String jsonString = responseText
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();

        if (jsonString.startsWith('[') && jsonString.endsWith(']')) {
          final decoded = jsonDecode(jsonString) as List<dynamic>;
          final results = List<Map<String, dynamic>?>.filled(smsBodies.length, null);

          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final idx = item['index'] as int?;
              if (idx != null && idx >= 0 && idx < smsBodies.length) {
                results[idx] = item;
              }
            }
          }
          _workingModel = modelName;
          return results;
        }
      } catch (e) {
        print('Gemini batch parsing failed on $modelName: $e');
      }
    }

    return List.filled(smsBodies.length, null);
  }

  // Parse SMS using Gemini AI
  Future<Map<String, dynamic>?> parseSms(String smsBody) async {
    final apiKey = activeApiKey;
    if (apiKey.isEmpty) {
      return null;
    }

    final prompt = '''
You are an expert financial AI assistant for an Indian expense tracker app.
Analyze this bank or financial transaction SMS:
"$smsBody"

Task:
Determine if this is an actual financial debit (expense/payment) or credit (income/deposit/refund) transaction.
If this message is an OTP, verification code, promotional deal/discount, reward points notice, general advice, or service notice without a transaction, return:
{"isTransaction": false}

If this IS a valid transaction, extract:
- "isTransaction": true
- "amount": (number) The exact transaction amount debited or credited (e.g. 450.50). NEVER use available account balance ("Avl Bal", "Bal") as the transaction amount.
- "type": "debit" (for spent, paid, debited, withdrawn, transferred to) OR "credit" (for received, credited, salary, deposited, refund, cashback).
- "category": Pick the SINGLE best category from ONLY this list:
  ["Food Delivery", "Groceries", "Transport", "Online Shopping", "Bills & Utilities", "EMI", "Rent", "Salary", "Entertainment", "Subscriptions", "Health & Medical", "Education", "Investment", "Refund", "Other"]
- "merchant": (string) Clean name of merchant or recipient/sender (e.g., "Swiggy", "Zomato", "Uber", "Blinkit", "Amazon", "Airtel", "HDFC Loan", "Ramesh Kumar").
- "paymentMode": (string) "UPI", "Debit Card", "Credit Card", "NetBanking", "ATM", or "Unknown".

Return strictly raw valid JSON with NO markdown backticks or explanation:
{"isTransaction":true,"amount":450.0,"type":"debit","category":"Food Delivery","merchant":"Swiggy","paymentMode":"UPI"}
''';

    // Prioritize working model if already discovered
    final modelsToTry = _workingModel != null
        ? [_workingModel!, ...candidateModels.where((m) => m != _workingModel)]
        : candidateModels;

    for (final modelName in modelsToTry) {
      try {
        final model = GenerativeModel(
          model: modelName,
          apiKey: apiKey,
        );

        final response = await model.generateContent([Content.text(prompt)]);
        final responseText = response.text;

        if (responseText == null || responseText.isEmpty) {
          continue;
        }

        // Clean response if markdown code fences are present
        String jsonString = responseText
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();

        if (jsonString.toLowerCase() == 'null' || jsonString.isEmpty) {
          return null;
        }

        final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
        if (decoded['isTransaction'] == false) {
          return null;
        }

        // Remember the model that worked
        _workingModel = modelName;
        return decoded;
      } catch (e) {
        print('Gemini ($modelName) parsing failed: $e');
        // Continue to next candidate model
      }
    }

    return null;
  }

  // Quick test to verify connectivity with the configured API key
  Future<bool> testConnection({String? apiKey}) async {
    final keyToTest = apiKey?.trim() ?? activeApiKey;
    if (keyToTest.isEmpty) return false;

    for (final modelName in candidateModels) {
      try {
        final model = GenerativeModel(
          model: modelName,
          apiKey: keyToTest,
        );
        final response = await model.generateContent([
          Content.text('Respond with {"status":"ok"} in JSON format')
        ]);
        if (response.text != null && response.text!.isNotEmpty) {
          _workingModel = modelName;
          return true;
        }
      } catch (_) {
        continue;
      }
    }
    return false;
  }
}
