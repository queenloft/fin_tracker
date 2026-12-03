import 'dart:async';
import 'package:permission_handler/permission_handler.dart';
import 'package:another_telephony/telephony.dart';
import '../core/constants/sms_patterns.dart';
import 'gemini_service.dart';
import 'email_sync_service.dart';
import '../data/models/otp_model.dart';
import '../data/models/smart_sms_model.dart';

class SmsService {
  final Telephony telephony = Telephony.instance;
  final GeminiService _geminiService = GeminiService();
  StreamController<Map<String, dynamic>>? _smsStreamController;
  
  // Debug statistics
  int _totalSmsRead = 0;
  int _bankSenderFiltered = 0;
  int _transactionFiltered = 0;
  int _otpFiltered = 0;
  int _finalBankSms = 0;
  final List<Map<String, String>> _filteredOutSamples = [];
  final List<String> _debugLogs = [];
  final List<OtpModel> _cachedOtps = [];
  final List<SmartSmsModel> _cachedSmartSms = [];

  List<OtpModel> get cachedOtps => List.unmodifiable(_cachedOtps);
  List<SmartSmsModel> get cachedSmartSms => List.unmodifiable(_cachedSmartSms);

  // Debug getters
  int get totalSmsRead => _totalSmsRead;
  int get bankSenderFiltered => _bankSenderFiltered;
  int get transactionFiltered => _transactionFiltered;
  int get otpFiltered => _otpFiltered;
  int get finalBankSms => _finalBankSms;
  List<Map<String, String>> get filteredOutSamples => _filteredOutSamples;
  List<String> get debugLogs => _debugLogs;
  
  // Reset debug statistics
  void resetDebugStats() {
    _totalSmsRead = 0;
    _bankSenderFiltered = 0;
    _transactionFiltered = 0;
    _otpFiltered = 0;
    _finalBankSms = 0;
    _filteredOutSamples.clear();
    _debugLogs.clear();
    _cachedOtps.clear();
    _cachedSmartSms.clear();
  }
  
  void _addDebugLog(String message) {
    _debugLogs.add('[${DateTime.now().toIso8601String()}] $message');
    print('SMS_DEBUG: $message');
  }

  // Parse batch of SMS using AI
  Future<List<Map<String, dynamic>?>> parseSmsBatchWithAi(List<String> bodies) async {
    return await _geminiService.parseSmsBatch(bodies);
  }

  // Parse SMS using AI
  Future<Map<String, dynamic>?> parseSmsWithAi(String body) async {
    return await _geminiService.parseSms(body);
  }

  // Request SMS permissions
  Future<bool> requestPermissions() async {
    final status = await Permission.sms.request();
    return status.isGranted;
  }

  // Check if SMS permissions are granted
  Future<bool> hasPermissions() async {
    final status = await Permission.sms.status;
    return status.isGranted;
  }

  // Read existing SMS & RCS messages from inbox + MMS/RCS provider
  Future<List<Map<String, dynamic>>> readExistingSMS({
    int? limit,
    DateTime? since,
  }) async {
    try {
      resetDebugStats();
      _addDebugLog('Starting SMS & RCS read...');
      
      final hasPermission = await hasPermissions();
      if (!hasPermission) {
        _addDebugLog('ERROR: SMS permission not granted');
        throw Exception('SMS permission not granted');
      }
      
      _addDebugLog('SMS permission granted, reading messages...');

      // Try reading SMS with different approaches
      List<SmsMessage> messages = [];
      
      try {
        _addDebugLog('Attempting to read from INBOX...');
        messages = await telephony.getInboxSms(
          columns: [SmsColumn.ADDRESS, SmsColumn.BODY, SmsColumn.DATE],
          sortOrder: [OrderBy(SmsColumn.DATE, sort: Sort.DESC)],
        );
        _addDebugLog('Inbox SMS count: ${messages.length}');
      } catch (e) {
        _addDebugLog('ERROR reading Inbox: $e');
      }
      
      // If inbox is empty, try without specifying columns
      if (messages.isEmpty) {
        try {
          _addDebugLog('Inbox empty, trying without column filter...');
          messages = await telephony.getInboxSms();
          _addDebugLog('Unfiltered Inbox SMS count: ${messages.length}');
        } catch (e) {
          _addDebugLog('ERROR reading unfiltered Inbox: $e');
        }
      }
      
      // Try Sent folder as last resort
      if (messages.isEmpty) {
        try {
          _addDebugLog('Still empty, trying SENT folder...');
          final sentMessages = await telephony.getSentSms(
            columns: [SmsColumn.ADDRESS, SmsColumn.BODY, SmsColumn.DATE],
            sortOrder: [OrderBy(SmsColumn.DATE, sort: Sort.DESC)],
          );
          _addDebugLog('Sent SMS count: ${sentMessages.length}');
        } catch (e) {
          _addDebugLog('ERROR reading Sent SMS: $e');
        }
      }

      // Also read stored RCS / MMS rich messages from content://mms
      final rcsMessages = await EmailSyncService.readRcsMessages(limit: limit ?? 150);
      _addDebugLog('RCS/MMS messages read from provider: ${rcsMessages.length}');
      
      _totalSmsRead = messages.length + rcsMessages.length;
      _addDebugLog('Total SMS+RCS read from device: $_totalSmsRead');

      final bankSms = <Map<String, dynamic>>[];
      int dateFiltered = 0;

      for (final message in messages) {
        final sender = message.address ?? '';
        final body = message.body ?? '';
        final msgDate = DateTime.fromMillisecondsSinceEpoch(message.date ?? 0);
        
        if (bankSms.isEmpty && _totalSmsRead > 0 && _totalSmsRead <= 3) {
          _addDebugLog('Sample SMS - Sender: $sender, Body: ${body.substring(0, body.length > 50 ? 50 : body.length)}...');
        }

        // Check if it's an OTP first
        if (_isOTP(body)) {
          _otpFiltered++;
          final otpModel = extractOtpDetails(sender, body, msgDate);
          if (otpModel != null && !_cachedOtps.any((o) => o.code == otpModel.code && o.dateTime == otpModel.dateTime)) {
            _cachedOtps.add(otpModel);
          }
          continue;
        }

        // Classify Loan Enquiries (unlimited) & Other Useful Categorized SMS (up to 800 messages)
        final smartSms = SmartSmsModel.classifyMessage(
          sender: sender,
          body: body,
          dateTime: msgDate,
          source: sender.toLowerCase().contains('rbm.goog') ? 'RCS' : 'SMS',
        );
        if (smartSms != null &&
            (smartSms.isLoanEnquiry || _cachedSmartSms.length < 800) &&
            !_cachedSmartSms.any((s) =>
                s.body == smartSms.body &&
                (s.dateTime.difference(smartSms.dateTime).inMinutes.abs() < 5))) {
          _cachedSmartSms.add(smartSms);
        }

        // If we already reached the transaction batch limit, continue scanning older SMS
        // in memory for Loan Enquiries & Useful SMS without adding more to bankSms.
        if (limit != null && bankSms.length >= limit) {
          continue;
        }

        // Filter by date if specified
        if (since != null && msgDate.isBefore(since)) {
          dateFiltered++;
          continue;
        }

        // Check bank/RCS sender (passes body so RCS formatted bank alerts with display names pass)
        if (!SmsPatterns.isBankSender(sender, body)) {
          _bankSenderFiltered++;
          continue;
        }
        
        final lowerBody = body.toLowerCase();
        final isCreditCardBillMsg = (lowerBody.contains('credit card') ||
                lowerBody.contains('statement')) &&
            (lowerBody.contains('total amount due') ||
                lowerBody.contains('total due') ||
                lowerBody.contains('minimum due') ||
                lowerBody.contains('due date'));

        // Check if it's a transaction SMS or a Credit Card Bill reminder
        if (!SmsPatterns.isTransactionSMS(body) && !isCreditCardBillMsg) {
          _transactionFiltered++;
          if (_filteredOutSamples.length < 10) {
            _filteredOutSamples.add({
              'sender': sender,
              'body': body.substring(0, body.length > 100 ? 100 : body.length),
              'reason': 'No transaction keywords or amount found',
            });
          }
          continue;
        }

        // Valid bank transaction or credit card bill SMS/RCS
        _finalBankSms++;
        bankSms.add({
          'sender': sender,
          'body': body,
          'date': msgDate,
          'source': sender.toLowerCase().contains('rbm.goog') ? 'RCS' : 'SMS',
        });
      }

      // Append RCS messages from content://mms
      for (final rcs in rcsMessages) {
        final sender = (rcs['sender'] ?? 'RCS').toString();
        final body = (rcs['body'] ?? '').toString();
        final date = rcs['date'] as DateTime;
        if (_isOTP(body)) continue;

        final smartRcs = SmartSmsModel.classifyMessage(
          sender: sender,
          body: body,
          dateTime: date,
          source: 'RCS',
        );
        if (smartRcs != null &&
            !_cachedSmartSms.any((s) => s.body == smartRcs.body)) {
          _cachedSmartSms.add(smartRcs);
        }

        if (since != null && date.isBefore(since)) continue;
        if (SmsPatterns.isTransactionSMS(body) ||
            body.toLowerCase().contains('total amount due') ||
            body.toLowerCase().contains('credit card')) {
          _finalBankSms++;
          bankSms.add({
            'sender': sender,
            'body': body,
            'date': date,
            'source': 'RCS',
          });
        }
      }
      
      _addDebugLog('Filtering complete:');
      _addDebugLog('  - Date filtered: $dateFiltered');
      _addDebugLog('  - Non-bank sender: $_bankSenderFiltered');
      _addDebugLog('  - No transaction keywords: $_transactionFiltered');
      _addDebugLog('  - OTP filtered: $_otpFiltered');
      _addDebugLog('  - Final bank SMS/RCS: $_finalBankSms');
      _addDebugLog('  - Smart Categorized SMS & Loan Enquiries: ${_cachedSmartSms.length}');

      return bankSms;
    } catch (e) {
      _addDebugLog('ERROR: Failed to read SMS: $e');
      throw Exception('Failed to read SMS: $e');
    }
  }

  // Listen for new incoming SMS
  Stream<Map<String, dynamic>> listenForNewSMS() {
    _smsStreamController = StreamController<Map<String, dynamic>>.broadcast();

    telephony.listenIncomingSms(
      onNewMessage: (SmsMessage message) {
        final sender = message.address ?? '';
        final body = message.body ?? '';
        final date = DateTime.fromMillisecondsSinceEpoch(message.date ?? 0);

        if (_isOTP(body)) {
          final otpModel = extractOtpDetails(sender, body, date);
          if (otpModel != null) {
            _smsStreamController?.add({
              'isOtp': true,
              'otp': otpModel,
              'sender': sender,
              'body': body,
              'date': date,
            });
          }
          return;
        }

        final smartSms = SmartSmsModel.classifyMessage(
          sender: sender,
          body: body,
          dateTime: date,
          source: sender.toLowerCase().contains('rbm.goog') ? 'RCS' : 'SMS',
        );
        if (smartSms != null) {
          _cachedSmartSms.insert(0, smartSms);
        }

        if (_isBankSMS(sender, body) || smartSms != null) {
          _smsStreamController?.add({
            'isOtp': false,
            'smartSms': smartSms,
            'sender': sender,
            'body': body,
            'date': date,
          });
        }
      },
      listenInBackground: false,
    );

    return _smsStreamController!.stream;
  }

  // Stop listening for SMS
  void stopListening() {
    _smsStreamController?.close();
    _smsStreamController = null;
  }

  // Extract OTP details from SMS
  OtpModel? extractOtpDetails(String sender, String body, DateTime date) {
    final lower = body.toLowerCase();
    
    final patterns = [
      RegExp(r'(?:otp|code|verification code|is|password)[\s:]*([0-9]{4,8})\b', caseSensitive: false),
      RegExp(r'\b([0-9]{4,8})[\s]*(?:is your|as your|for your|otp|code)', caseSensitive: false),
      RegExp(r'\b([0-9]{4,6})\b'),
    ];

    String? code;
    for (final p in patterns) {
      final match = p.firstMatch(body);
      if (match != null) {
        code = match.group(1);
        if (code != null && code.length >= 4 && code.length <= 8) break;
      }
    }

    if (code == null) return null;

    String service = 'Verification';
    if (lower.contains('amazon')) service = 'Amazon';
    else if (lower.contains('swiggy')) service = 'Swiggy';
    else if (lower.contains('zomato')) service = 'Zomato';
    else if (lower.contains('flipkart')) service = 'Flipkart';
    else if (lower.contains('google')) service = 'Google';
    else if (lower.contains('whatsapp')) service = 'WhatsApp';
    else if (lower.contains('paytm')) service = 'Paytm';
    else if (lower.contains('phonepe')) service = 'PhonePe';
    else if (lower.contains('hdfc')) service = 'HDFC Bank';
    else if (lower.contains('sbi')) service = 'SBI Bank';
    else if (lower.contains('icici')) service = 'ICICI Bank';
    else if (lower.contains('axis')) service = 'Axis Bank';
    else if (lower.contains('kotak')) service = 'Kotak Bank';
    else if (lower.contains('uber')) service = 'Uber';
    else if (lower.contains('ola')) service = 'Ola';
    else if (lower.contains('irctc')) service = 'IRCTC';
    else if (lower.contains('blinkit')) service = 'Blinkit';
    else if (lower.contains('zepto')) service = 'Zepto';
    else if (sender.isNotEmpty) {
      service = sender.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    }

    return OtpModel(
      id: '${date.millisecondsSinceEpoch}_$code',
      sender: sender,
      code: code,
      body: body,
      dateTime: date,
      serviceName: service,
    );
  }

  // Filter bank/transactional SMS & RCS
  bool _isBankSMS(String sender, String body) {
    if (!SmsPatterns.isBankSender(sender, body)) {
      return false;
    }

    if (!SmsPatterns.isTransactionSMS(body)) {
      return false;
    }

    if (_isOTP(body)) {
      return false;
    }

    return true;
  }

  // Check if SMS is an OTP
  bool _isOTP(String body) {
    final lowerBody = body.toLowerCase();
    
    const otpKeywords = [
      'otp',
      'one time password',
      'verification code',
      'authentication code',
    ];
    
    bool hasOtpKeyword = false;
    for (final keyword in otpKeywords) {
      if (lowerBody.contains(keyword)) {
        hasOtpKeyword = true;
        break;
      }
    }
    
    if (hasOtpKeyword) {
      return true;
    }
    
    if (lowerBody.contains('verify')) {
      final otpPattern = RegExp(r'\b\d{4,6}\b');
      final matches = otpPattern.allMatches(body);
      if (matches.length == 1 && body.length < 100) {
        return true;
      }
    }
    
    return false;
  }

  // Get SMS count
  Future<int> getSmsCount() async {
    try {
      final messages = await readExistingSMS();
      return messages.length;
    } catch (e) {
      return 0;
    }
  }

  // Dispose resources
  void dispose() {
    stopListening();
  }
}
