import 'dart:convert';

class CreditCardBillModel {
  final String id;
  final String bankName;
  final String cardLast4;
  final double totalAmountDue;
  final double? minAmountDue;
  final DateTime dueDate;
  final DateTime detectedAt;
  final bool isPaid;
  final String source; // 'SMS', 'RCS', 'Gmail', 'Manual'
  final String rawText;

  const CreditCardBillModel({
    required this.id,
    required this.bankName,
    required this.cardLast4,
    required this.totalAmountDue,
    this.minAmountDue,
    required this.dueDate,
    required this.detectedAt,
    this.isPaid = false,
    this.source = 'SMS',
    this.rawText = '',
  });

  /// Number of calendar days remaining until the due date (negative if overdue)
  int get daysUntilDue {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.difference(today).inDays;
  }

  bool get isOverdue => !isPaid && daysUntilDue < 0;

  bool get isDueSoon => !isPaid && daysUntilDue >= 0 && daysUntilDue <= 7;

  CreditCardBillModel copyWith({
    String? id,
    String? bankName,
    String? cardLast4,
    double? totalAmountDue,
    double? minAmountDue,
    DateTime? dueDate,
    DateTime? detectedAt,
    bool? isPaid,
    String? source,
    String? rawText,
  }) {
    return CreditCardBillModel(
      id: id ?? this.id,
      bankName: bankName ?? this.bankName,
      cardLast4: cardLast4 ?? this.cardLast4,
      totalAmountDue: totalAmountDue ?? this.totalAmountDue,
      minAmountDue: minAmountDue ?? this.minAmountDue,
      dueDate: dueDate ?? this.dueDate,
      detectedAt: detectedAt ?? this.detectedAt,
      isPaid: isPaid ?? this.isPaid,
      source: source ?? this.source,
      rawText: rawText ?? this.rawText,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'bankName': bankName,
      'cardLast4': cardLast4,
      'totalAmountDue': totalAmountDue,
      'minAmountDue': minAmountDue,
      'dueDate': dueDate.toIso8601String(),
      'detectedAt': detectedAt.toIso8601String(),
      'isPaid': isPaid,
      'source': source,
      'rawText': rawText,
    };
  }

  factory CreditCardBillModel.fromMap(Map<String, dynamic> map) {
    return CreditCardBillModel(
      id: map['id']?.toString() ?? '',
      bankName: map['bankName']?.toString() ?? 'Credit Card',
      cardLast4: map['cardLast4']?.toString() ?? 'XXXX',
      totalAmountDue: (map['totalAmountDue'] is num)
          ? (map['totalAmountDue'] as num).toDouble()
          : double.tryParse(map['totalAmountDue']?.toString() ?? '0') ?? 0.0,
      minAmountDue: map['minAmountDue'] != null
          ? ((map['minAmountDue'] is num)
              ? (map['minAmountDue'] as num).toDouble()
              : double.tryParse(map['minAmountDue'].toString()))
          : null,
      dueDate: DateTime.tryParse(map['dueDate']?.toString() ?? '') ??
          DateTime.now().add(const Duration(days: 5)),
      detectedAt: DateTime.tryParse(map['detectedAt']?.toString() ?? '') ??
          DateTime.now(),
      isPaid: map['isPaid'] == true,
      source: map['source']?.toString() ?? 'SMS',
      rawText: map['rawText']?.toString() ?? '',
    );
  }

  String toJson() => jsonEncode(toMap());

  factory CreditCardBillModel.fromJson(String source) =>
      CreditCardBillModel.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
