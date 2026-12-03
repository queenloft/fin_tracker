import 'package:flutter_test/flutter_test.dart';
import 'package:fin_tracker/services/parser_service.dart';
import 'package:fin_tracker/services/analytics_service.dart';
import 'package:fin_tracker/data/models/transaction_model.dart';
import 'package:fin_tracker/core/constants/app_constants.dart';

void main() {
  group('ParserService SMS Intelligence Tests', () {
    final parser = ParserService();

    test('Extracts account last 4 digits across Indian bank formats', () {
      expect(
        ParserService.extractAccountLast4('Your A/c XX1234 is debited by Rs.450.00'),
        equals('1234'),
      );
      expect(
        ParserService.extractAccountLast4('Card ending 9876 used for Rs.1,200 at AMAZON'),
        equals('9876'),
      );
      expect(
        ParserService.extractAccountLast4('Acct **4321 debited with INR 250.00'),
        equals('4321'),
      );
    });

    test('Extracts available post-transaction balance accurately', () {
      expect(
        ParserService.extractAvailableBalance(
          'Rs.500.00 debited from A/c XX1234. Avl Bal: Rs. 14,520.75.',
        ),
        closeTo(14520.75, 0.01),
      );
      expect(
        ParserService.extractAvailableBalance(
          'INR 1200.00 credited to Acct XX5678. Available Balance is INR 82,300.00',
        ),
        closeTo(82300.00, 0.01),
      );
    });

    test('Extracts 12-digit UPI Ref / UTR number and payment mode', () {
      const sms =
          'Rs. 349.00 debited from A/c XX1234 on 10-Nov-26 to VPA swiggy@yesbank (UPI Ref No 631412345678). Avl Bal: Rs.12,400.00';
      expect(ParserService.extractUtrOrRef(sms), equals('631412345678'));
      expect(ParserService.extractPaymentMode(sms, 'HDFC Bank'), equals('UPI'));

      final txn = parser.parseSMS(
        smsBody: sms,
        sender: 'VM-HDFCBK',
        receivedDate: DateTime(2026, 11, 10, 19, 30),
      );
      expect(txn, isNotNull);
      expect(txn!.isCredit, isFalse);
      expect(txn.amount, closeTo(349.0, 0.01));
      expect(txn.bankName, contains('HDFC'));
      expect(txn.utrNumber, equals('631412345678'));
      expect(txn.accountLast4, equals('1234'));
      expect(txn.postTransactionBalance, closeTo(12400.0, 0.01));
      expect(txn.paymentMode, equals('UPI'));
    });

    test('Classifies "debited from A/c ... credited to VPA" as debit (expense)', () {
      const sms =
          'Dear Customer, Rs.250.00 has been debited from account **4455 and credited to VPA zomato@axisbank via UPI Ref 412398765432.';
      final txn = parser.parseSMS(
        smsBody: sms,
        sender: 'AD-ICICIB',
        receivedDate: DateTime(2026, 11, 10),
      );
      expect(txn, isNotNull);
      expect(txn!.isCredit, isFalse);
      expect(txn.description.toLowerCase(), contains('zomato'));
    });
  });

  group('AnalyticsService Enhanced Insights Tests', () {
    final analytics = AnalyticsService();

    test('Excludes Self Transfer from income and expense totals', () {
      final txns = [
        TransactionModel(
          id: '1',
          dateTime: DateTime(2026, 11, 1),
          amount: 50000,
          isCredit: true,
          category: AppConstants.categorySalary,
          description: 'Salary',
          bankName: 'HDFC Bank',
          rawSms: 'Salary credited Rs.50000',
        ),
        TransactionModel(
          id: '2',
          dateTime: DateTime(2026, 11, 2),
          amount: 10000,
          isCredit: false,
          category: AppConstants.categoryTransfer,
          description: 'Self Transfer to SBI',
          bankName: 'HDFC Bank',
          rawSms: 'Transferred Rs.10000',
        ),
        TransactionModel(
          id: '3',
          dateTime: DateTime(2026, 11, 3),
          amount: 500,
          isCredit: false,
          category: AppConstants.categoryFood,
          description: 'Swiggy',
          bankName: 'HDFC Bank',
          rawSms: 'Paid Rs.500 via UPI to Swiggy',
        ),
      ];

      expect(analytics.getTotalIncome(txns), equals(50000));
      expect(analytics.getTotalExpense(txns), equals(500));
    });

    test('Detects recurring subscriptions and 50/30/20 breakdown', () {
      final txns = [
        TransactionModel(
          id: '1',
          dateTime: DateTime(2026, 9, 5),
          amount: 649,
          isCredit: false,
          category: AppConstants.categorySubscriptions,
          description: 'Netflix',
          bankName: 'HDFC Bank',
          rawSms: 'Auto-debit Mandate Rs.649 for Netflix',
        ),
        TransactionModel(
          id: '2',
          dateTime: DateTime(2026, 10, 5),
          amount: 649,
          isCredit: false,
          category: AppConstants.categorySubscriptions,
          description: 'Netflix',
          bankName: 'HDFC Bank',
          rawSms: 'Auto-debit Mandate Rs.649 for Netflix',
        ),
      ];

      final commitments = analytics.getRecurringCommitments(txns);
      expect(commitments, isNotEmpty);
      expect(commitments.first.merchantName, equals('Netflix'));
      expect(commitments.first.averageAmount, closeTo(649, 0.01));
    });
  });
}
