import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/sms_patterns.dart';

class EmailSyncService {
  static const MethodChannel _bridgeChannel =
      MethodChannel('com.expensify.rcs_email/bridge');

  static const String _prefGmailEmail = 'gmail_sync_email';
  static const String _prefGmailAppPassword = 'gmail_sync_app_password';
  static const String _prefGmailAutoSync = 'gmail_sync_auto_enabled';
  static const String _prefLastGmailSync = 'gmail_sync_last_time';

  // ==================== CREDENTIAL & SETTINGS STORAGE ====================

  static Future<Map<String, dynamic>> getGmailSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(_prefGmailEmail) ?? '';
    final appPassword = prefs.getString(_prefGmailAppPassword) ?? '';
    final autoSync = prefs.getBool(_prefGmailAutoSync) ?? true;
    final lastSyncStr = prefs.getString(_prefLastGmailSync);
    return {
      'email': email,
      'appPassword': appPassword,
      'autoSync': autoSync,
      'isConfigured': email.isNotEmpty && appPassword.isNotEmpty,
      'lastSync': lastSyncStr != null ? DateTime.tryParse(lastSyncStr) : null,
    };
  }

  static Future<void> saveGmailCredentials({
    required String email,
    required String appPassword,
    bool autoSync = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefGmailEmail, email.trim());
    // Strip spaces from 16-character Google App Password
    await prefs.setString(
      _prefGmailAppPassword,
      appPassword.replaceAll(RegExp(r'\s+'), '').trim(),
    );
    await prefs.setBool(_prefGmailAutoSync, autoSync);
  }

  static Future<void> setAutoSync(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefGmailAutoSync, enabled);
  }

  static Future<void> disconnectGmail() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefGmailEmail);
    await prefs.remove(_prefGmailAppPassword);
    await prefs.setBool(_prefGmailAutoSync, false);
  }

  static Future<void> _recordLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefLastGmailSync, DateTime.now().toIso8601String());
  }

  // ==================== NATIVE RCS & NOTIFICATION BRIDGE ====================

  /// Reads stored RCS / MMS rich text messages from `content://mms` & `content://mms/part`
  static Future<List<Map<String, dynamic>>> readRcsMessages({int limit = 150}) async {
    if (!Platform.isAndroid) return [];
    try {
      final rawList = await _bridgeChannel.invokeMethod<List<dynamic>>(
        'readRcsMmsMessages',
        {'limit': limit},
      );
      if (rawList == null) return [];

      final results = <Map<String, dynamic>>[];
      for (final item in rawList) {
        if (item is Map) {
          final sender = (item['sender'] ?? 'RCS').toString();
          final body = (item['body'] ?? '').toString();
          final dateMs = (item['date'] is num)
              ? (item['date'] as num).toInt()
              : DateTime.now().millisecondsSinceEpoch;
          if (body.isNotEmpty && SmsPatterns.isBankSender(sender, body)) {
            results.add({
              'sender': sender,
              'body': body,
              'date': DateTime.fromMillisecondsSinceEpoch(dateMs),
              'source': 'RCS',
            });
          }
        }
      }
      return results;
    } catch (e) {
      print('Error reading RCS MMS messages: $e');
      return [];
    }
  }

  /// Drains live RCS & Gmail notifications captured by `FinTrackerNotificationListener`
  static Future<List<Map<String, dynamic>>> drainCapturedNotifications({
    bool clear = true,
  }) async {
    if (!Platform.isAndroid) return [];
    try {
      final rawList = await _bridgeChannel.invokeMethod<List<dynamic>>(
        'drainCapturedNotifications',
        {'clear': clear},
      );
      if (rawList == null) return [];

      final results = <Map<String, dynamic>>[];
      for (final item in rawList) {
        if (item is Map) {
          final sender = (item['sender'] ?? 'RCS/Gmail').toString();
          final body = (item['body'] ?? '').toString();
          final source = (item['source'] ?? 'RCS').toString();
          final dateMs = (item['date'] is num)
              ? (item['date'] as num).toInt()
              : DateTime.now().millisecondsSinceEpoch;
          if (body.isNotEmpty) {
            results.add({
              'sender': sender,
              'body': body,
              'date': DateTime.fromMillisecondsSinceEpoch(dateMs),
              'source': source,
            });
          }
        }
      }
      return results;
    } catch (e) {
      print('Error draining captured notifications: $e');
      return [];
    }
  }

  static Future<bool> isNotificationListenerEnabled() async {
    if (!Platform.isAndroid) return false;
    try {
      final enabled = await _bridgeChannel
          .invokeMethod<bool>('isNotificationListenerEnabled');
      return enabled ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openNotificationListenerSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _bridgeChannel.invokeMethod('openNotificationListenerSettings');
    } catch (_) {}
  }

  // ==================== GMAIL IMAP OVER TLS CLIENT ====================

  /// Tests Gmail connection using IMAP over SSL (`imap.gmail.com:993`)
  static Future<Map<String, dynamic>> testGmailConnection({
    required String email,
    required String appPassword,
  }) async {
    final cleanEmail = email.trim();
    final cleanPass = appPassword.replaceAll(RegExp(r'\s+'), '').trim();
    if (cleanEmail.isEmpty || cleanPass.isEmpty) {
      return {
        'success': false,
        'message': 'Please enter both your Gmail address and App Password.',
      };
    }

     _ImapSession? session;
    try {
      session = await _ImapSession.connect('imap.gmail.com', 993);
      final loginResp = await session.sendCommand(
        'LOGIN "${_escapeImap(cleanEmail)}" "${_escapeImap(cleanPass)}"',
      );
      if (!loginResp.contains('OK')) {
        await session.close();
        return {
          'success': false,
          'message':
              'Authentication failed. Please use a 16-character Google App Password (from Google Account -> Security -> 2-Step Verification -> App passwords).',
        };
      }
      await session.sendCommand('LOGOUT');
      await session.close();
      return {
        'success': true,
        'message': 'Connected to Gmail ($cleanEmail) successfully!',
      };
    } catch (e) {
      await session?.close();
      return {
        'success': false,
        'message': 'Connection error: $e',
      };
    }
  }

  /// Fetches recent banking, UPI, and Credit Card statement emails from Gmail via IMAP
  static Future<List<Map<String, dynamic>>> fetchRecentFinancialEmails({
    int daysBack = 30,
    int maxEmails = 45,
  }) async {
    final settings = await getGmailSettings();
    if (settings['isConfigured'] != true) return [];

    final email = settings['email'] as String;
    final appPassword = settings['appPassword'] as String;

    _ImapSession? session;
    final fetchedMessages = <Map<String, dynamic>>[];

    try {
      session = await _ImapSession.connect('imap.gmail.com', 993);
      final loginResp = await session.sendCommand(
        'LOGIN "${_escapeImap(email)}" "${_escapeImap(appPassword)}"',
      );
      if (!loginResp.contains('OK')) {
        await session.close();
        return [];
      }

      final selectResp = await session.sendCommand('SELECT INBOX');
      if (!selectResp.contains('OK')) {
        await session.close();
        return [];
      }

      final sinceDate = _formatImapDate(
        DateTime.now().subtract(Duration(days: daysBack)),
      );

      // Use Gmail X-GM-RAW search for fast server-side filtering of transactions & credit card bills
      var searchResp = await session.sendCommand(
        'SEARCH X-GM-RAW "newer_than:${daysBack}d (debited OR credited OR \\"credit card\\" OR \\"total amount due\\" OR \\"statement\\" OR \\"UPI\\" OR \\"transaction alert\\" OR \\"payment received\\")"',
      );

      var msgIds = _parseSearchIds(searchResp);
      if (msgIds.isEmpty) {
        // Fallback to standard IMAP SINCE search
        searchResp = await session.sendCommand('SEARCH SINCE $sinceDate');
        msgIds = _parseSearchIds(searchResp);
      }

      if (msgIds.isNotEmpty) {
        // Take the most recent N message IDs
        final recentIds = msgIds.length > maxEmails
            ? msgIds.sublist(msgIds.length - maxEmails)
            : msgIds;

        for (final id in recentIds.reversed) {
          final rawMsg = await session.sendCommand(
            'FETCH $id (BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE)] BODY.PEEK[TEXT]<0.6144>)',
          );

          final parsed = _parseFetchedImapEmail(rawMsg);
          if (parsed != null) {
            final sender = parsed['sender'] as String;
            final subject = parsed['subject'] as String;
            final body = parsed['body'] as String;
            final fullText = '$subject\n$body'.trim();

            if (_isFinancialEmail(sender, subject, fullText)) {
              fetchedMessages.add({
                'sender': sender,
                'subject': subject,
                'body': fullText,
                'date': parsed['date'] as DateTime,
                'source': 'Gmail',
              });
            }
          }
        }
      }

      await _recordLastSyncTime();
      await session.sendCommand('LOGOUT');
      await session.close();
    } catch (e) {
      print('Error fetching Gmail messages: $e');
      await session?.close();
    }

    return fetchedMessages;
  }

  static bool _isFinancialEmail(String sender, String subject, String fullText) {
    final lower = '$sender $subject $fullText'.toLowerCase();
    // Skip OTP or login emails
    if (lower.contains('one time password') ||
        lower.contains('verification code') ||
        lower.contains('login alert')) {
      return false;
    }

    final hasFinancialKeywords = lower.contains('credited') ||
        lower.contains('debited') ||
        lower.contains('credit card') ||
        lower.contains('total amount due') ||
        lower.contains('minimum amount due') ||
        lower.contains('statement') ||
        lower.contains('transaction') ||
        lower.contains('upi') ||
        lower.contains('payment received') ||
        lower.contains('money received');

    final hasCurrency = lower.contains('rs') ||
        lower.contains('inr') ||
        lower.contains('₹') ||
        lower.contains('rupees');

    return hasFinancialKeywords && hasCurrency;
  }

  static List<int> _parseSearchIds(String searchResp) {
    final ids = <int>[];
    for (final line in searchResp.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('* SEARCH')) {
        final parts = trimmed.substring('* SEARCH'.length).trim().split(RegExp(r'\s+'));
        for (final p in parts) {
          final id = int.tryParse(p);
          if (id != null) ids.add(id);
        }
      }
    }
    return ids;
  }

  static Map<String, dynamic>? _parseFetchedImapEmail(String raw) {
    if (raw.isEmpty) return null;

    String sender = 'Bank Email';
    String subject = '';
    DateTime date = DateTime.now();

    final fromMatch = RegExp(r'^From:\s*(.+)$', multiLine: true, caseSensitive: false)
        .firstMatch(raw);
    if (fromMatch != null) {
      sender = _decodeMimeHeader(fromMatch.group(1)!.trim());
    }

    final subjMatch = RegExp(r'^Subject:\s*(.+)$', multiLine: true, caseSensitive: false)
        .firstMatch(raw);
    if (subjMatch != null) {
      subject = _decodeMimeHeader(subjMatch.group(1)!.trim());
    }

    final dateMatch = RegExp(r'^Date:\s*(.+)$', multiLine: true, caseSensitive: false)
        .firstMatch(raw);
    if (dateMatch != null) {
      final parsedDate = _parseEmailDate(dateMatch.group(1)!.trim());
      if (parsedDate != null) date = parsedDate;
    }

    // Extract body portion after headers
    var bodySection = raw;
    final bodyMarkerIdx = raw.indexOf('BODY[TEXT]');
    if (bodyMarkerIdx != -1) {
      final afterMarker = raw.indexOf('\n', bodyMarkerIdx);
      if (afterMarker != -1) {
        bodySection = raw.substring(afterMarker + 1);
      }
    }

    // Decode Quoted-Printable soft line breaks and hex bytes
    bodySection = _decodeQuotedPrintable(bodySection);

    // Strip MIME boundary lines & IMAP trailing tags
    final cleanLines = <String>[];
    for (final line in bodySection.split('\n')) {
      final t = line.trim();
      if (t.startsWith('--') ||
          t.startsWith('Content-Type:') ||
          t.startsWith('Content-Transfer-Encoding:') ||
          RegExp(r'^A\d+\s+OK').hasMatch(t)) {
        continue;
      }
      cleanLines.add(line);
    }

    final cleanedBody = SmsPatterns.cleanRichFormatting(cleanLines.join('\n'));
    if (cleanedBody.isEmpty && subject.isEmpty) return null;

    return {
      'sender': sender,
      'subject': subject,
      'body': cleanedBody,
      'date': date,
    };
  }

  static String _decodeMimeHeader(String input) {
    // Decode RFC 2047 =?UTF-8?B?...?= or =?UTF-8?Q?...?=
    return input.replaceAllMapped(
      RegExp(r'=\?([^?]+)\?([BbQq])\?([^?]+)\?='),
      (m) {
        final encoding = (m.group(2) ?? 'Q').toUpperCase();
        final payload = m.group(3) ?? '';
        try {
          if (encoding == 'B') {
            return utf8.decode(base64.decode(payload), allowMalformed: true);
          } else {
            return _decodeQuotedPrintable(payload.replaceAll('_', ' '));
          }
        } catch (_) {
          return payload;
        }
      },
    );
  }

  static String _decodeQuotedPrintable(String input) {
    // Remove soft line breaks (=\r\n or =\n)
    var s = input.replaceAll(RegExp(r'=\r?\n'), '');
    // Decode =XX hex sequences
    s = s.replaceAllMapped(RegExp(r'=([0-9A-Fa-f]{2})'), (m) {
      final hex = int.tryParse(m.group(1)!, radix: 16);
      return hex != null ? String.fromCharCode(hex) : m.group(0)!;
    });
    return s;
  }

  static DateTime? _parseEmailDate(String dateHeader) {
    try {
      // Example: "Mon, 03 Nov 2026 08:15:30 +0530"
      final m = RegExp(
        r'(\d{1,2})\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(\d{4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?',
        caseSensitive: false,
      ).firstMatch(dateHeader);
      if (m != null) {
        const months = {
          'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
          'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
        };
        final day = int.parse(m.group(1)!);
        final month = months[m.group(2)!.toLowerCase()] ?? 1;
        final year = int.parse(m.group(3)!);
        final hour = m.group(4) != null ? int.parse(m.group(4)!) : 0;
        final min = m.group(5) != null ? int.parse(m.group(5)!) : 0;
        final sec = m.group(6) != null ? int.parse(m.group(6)!) : 0;
        return DateTime(year, month, day, hour, min, sec);
      }
    } catch (_) {}
    return null;
  }

  static String _formatImapDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final d = dt.day.toString().padLeft(2, '0');
    final m = months[dt.month - 1];
    return '$d-$m-${dt.year}';
  }

  static String _escapeImap(String s) {
    return s.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
  }
}

class _ImapSession {
  final RawSecureSocket _socket;
  final StreamController<String> _lineController = StreamController<String>.broadcast();
  final StringBuffer _buffer = StringBuffer();
  int _tagCounter = 1;

  _ImapSession._(this._socket) {
    _socket.listen(
      (RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final bytes = _socket.read();
          if (bytes != null) {
            _buffer.write(utf8.decode(bytes, allowMalformed: true));
            _flushLines();
          }
        }
      },
      onError: (_) {},
      onDone: () {
        if (!_lineController.isClosed) {
          _lineController.close();
        }
      },
    );
  }

  void _flushLines() {
    final content = _buffer.toString();
    final lines = content.split('\n');
    if (lines.length > 1) {
      _buffer.clear();
      for (var i = 0; i < lines.length - 1; i++) {
        if (!_lineController.isClosed) {
          _lineController.add(lines[i].replaceAll('\r', ''));
        }
      }
      _buffer.write(lines.last);
    }
  }

  static Future<_ImapSession> connect(String host, int port) async {
    final socket = await RawSecureSocket.connect(
      host,
      port,
      timeout: const Duration(seconds: 12),
    );
    final session = _ImapSession._(socket);
    // Wait for initial server greeting "* OK ..."
    await session._lineController.stream
        .firstWhere((line) => line.startsWith('* OK') || line.startsWith('* PREAUTH'))
        .timeout(const Duration(seconds: 8));
    return session;
  }

  Future<String> sendCommand(String command) async {
    final tag = 'A${(_tagCounter++).toString().padLeft(3, '0')}';
    final fullCmd = '$tag $command\r\n';
    final responseBuffer = StringBuffer();
    final completer = Completer<String>();

    late StreamSubscription<String> sub;
    sub = _lineController.stream.listen((line) {
      responseBuffer.writeln(line);
      if (line.startsWith('$tag OK') ||
          line.startsWith('$tag NO') ||
          line.startsWith('$tag BAD')) {
        if (!completer.isCompleted) {
          completer.complete(responseBuffer.toString());
        }
      }
    });

    _socket.write(utf8.encode(fullCmd));

    try {
      return await completer.future.timeout(const Duration(seconds: 12));
    } catch (_) {
      return responseBuffer.toString();
    } finally {
      await sub.cancel();
    }
  }

  Future<void> close() async {
    try {
      await _socket.close();
    } catch (_) {}
    if (!_lineController.isClosed) {
      await _lineController.close();
    }
  }
}
