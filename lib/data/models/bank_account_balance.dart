class BankAccountBalance {
  final String bankName;
  final double balance;
  final DateTime lastUpdated;
  final String? accountLast4;

  const BankAccountBalance({
    required this.bankName,
    required this.balance,
    required this.lastUpdated,
    this.accountLast4,
  });

  Map<String, dynamic> toMap() {
    return {
      'bankName': bankName,
      'balance': balance,
      'lastUpdated': lastUpdated.millisecondsSinceEpoch,
      'accountLast4': accountLast4,
    };
  }

  factory BankAccountBalance.fromMap(Map<String, dynamic> map) {
    return BankAccountBalance(
      bankName: map['bankName'] as String,
      balance: (map['balance'] as num).toDouble(),
      lastUpdated: DateTime.fromMillisecondsSinceEpoch(map['lastUpdated'] as int),
      accountLast4: map['accountLast4'] as String?,
    );
  }
}
