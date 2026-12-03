import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xls;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../data/models/transaction_model.dart';
import '../core/utils/currency_formatter.dart';

class ExportService {
  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy, hh:mm a');
  static final DateFormat _dateOnlyFormat = DateFormat('yyyy-MM-dd');

  /// Converts ₹ to Rs. for standard PDF font compatibility while preserving Indian Lakh/Crore grouping
  static String _pdfCurrency(double amount) {
    return CurrencyFormatter.format(amount).replaceAll('₹', 'Rs. ');
  }

  /// Helper to infer payment mode for table display
  static String inferPaymentMode(TransactionModel t) {
    final text = '${t.description} ${t.rawSms} ${t.bankName}'.toLowerCase();
    if (text.contains('autopay') ||
        text.contains('e-mandate') ||
        text.contains('emandate') ||
        text.contains('nach') ||
        text.contains('ecs') ||
        text.contains('standing instruction')) {
      return 'AutoPay / Mandate';
    }
    if (text.contains('cred ') ||
        text.contains('credit card') ||
        text.contains('cc ') ||
        text.contains('card ending')) {
      return 'Credit Card';
    }
    if (text.contains('upi') ||
        text.contains('vpa') ||
        text.contains('@') ||
        text.contains('gpay') ||
        text.contains('phonepe') ||
        text.contains('paytm')) {
      return 'UPI';
    }
    if (text.contains('imps') || text.contains('neft') || text.contains('rtgs')) {
      return 'Bank Transfer';
    }
    if (text.contains('atm') || text.contains('pos') || text.contains('debit card')) {
      return 'Debit Card / ATM';
    }
    if (t.paymentMode.isNotEmpty && t.paymentMode != 'Other') {
      return t.paymentMode;
    }
    return 'Bank / SMS';
  }

  /// Helper to extract UTR / Reference number from transaction or raw SMS
  static String extractUtrOrRef(TransactionModel t) {
    if (t.utrNumber != null && t.utrNumber!.trim().isNotEmpty) {
      return t.utrNumber!.trim();
    }
    final match = RegExp(
      r'(?:utr|ref(?:erence)?(?:\s*no\.?)?|txn(?:\s*id)?|rrn|upi\s*ref)[:\s#-]*([A-Za-z0-9]{6,22})',
      caseSensitive: false,
    ).firstMatch(t.rawSms);
    if (match != null) {
      return match.group(1) ?? '-';
    }
    return '-';
  }

  /// Generate and share a comprehensive all-details PDF statement in table format
  static Future<void> exportToPdf({
    required List<TransactionModel> transactions,
    required double totalIncome,
    required double totalExpense,
    required double netBalance,
    String? title,
    String? filterLabel,
    double? filteredSum,
  }) async {
    final pdf = pw.Document();
    final statementTitle = title ?? 'Detailed Transaction Statement';
    final generatedOn = _dateFormat.format(DateTime.now());
    final totalFilteredSum =
        filteredSum ?? transactions.fold<double>(0.0, (sum, t) => sum + t.amount);

    final tableData = <List<String>>[];
    for (int i = 0; i < transactions.length; i++) {
      final t = transactions[i];
      final isCredit = t.isCredit;
      final isTransfer = t.category.toLowerCase().contains('transfer');
      final typeLabel = isTransfer ? 'TRANSFER' : (isCredit ? 'CREDIT' : 'DEBIT');
      final sign = isTransfer ? '' : (isCredit ? '+ ' : '- ');
      final amountStr = '$sign${_pdfCurrency(t.amount)}';
      final acctSuffix = (t.accountLast4 != null && t.accountLast4!.isNotEmpty)
          ? ' (..${t.accountLast4})'
          : '';
      final bankAndAccount =
          '${t.bankName.isNotEmpty ? t.bankName : "Bank"}$acctSuffix';

      tableData.add([
        '${i + 1}',
        _dateFormat.format(t.dateTime),
        t.description.isNotEmpty ? t.description : t.category,
        t.category,
        inferPaymentMode(t),
        bankAndAccount,
        extractUtrOrRef(t),
        typeLabel,
        amountStr,
      ]);
    }

    // Add Grand Total row at the bottom of the table
    if (transactions.isNotEmpty) {
      tableData.add([
        '',
        'GRAND TOTAL (${transactions.length} Txns)',
        filterLabel != null && filterLabel.isNotEmpty ? filterLabel : 'All Filtered Transactions',
        '-',
        '-',
        '-',
        '-',
        'TOTAL',
        _pdfCurrency(totalFilteredSum),
      ]);
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(20),
        header: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'FINTRACKER - DETAILED STATEMENT',
                        style: pw.TextStyle(
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blueGrey900,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        statementTitle,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.indigo800,
                        ),
                      ),
                      if (filterLabel != null && filterLabel.isNotEmpty) ...[
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Active Filter: $filterLabel',
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'Generated: $generatedOn',
                        style: const pw.TextStyle(
                          fontSize: 9,
                          color: PdfColors.grey600,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Total Transactions: ${transactions.length}',
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blueGrey800,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 1, color: PdfColors.grey300),
              pw.SizedBox(height: 8),
            ],
          );
        },
        footer: (pw.Context context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(top: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'FinTracker Automated Statement • Total Sum: ${_pdfCurrency(totalFilteredSum)}',
                  style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                ),
                pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                ),
              ],
            ),
          );
        },
        build: (pw.Context context) {
          return [
            // Summary Financial Cards
            pw.Row(
              children: [
                _buildPdfSummaryCard(
                  title: filterLabel != null && filterLabel.isNotEmpty
                      ? 'Filtered Sum ($filterLabel)'
                      : 'Total Filtered Volume',
                  amount: _pdfCurrency(totalFilteredSum),
                  color: PdfColors.indigo800,
                  bgColor: PdfColors.indigo50,
                ),
                pw.SizedBox(width: 10),
                _buildPdfSummaryCard(
                  title: 'Total Expense (Debit)',
                  amount: _pdfCurrency(totalExpense),
                  color: PdfColors.red700,
                  bgColor: PdfColors.red50,
                ),
                pw.SizedBox(width: 10),
                _buildPdfSummaryCard(
                  title: 'Total Income (Credit)',
                  amount: _pdfCurrency(totalIncome),
                  color: PdfColors.green700,
                  bgColor: PdfColors.green50,
                ),
                pw.SizedBox(width: 10),
                _buildPdfSummaryCard(
                  title: 'Transaction Count',
                  amount: '${transactions.length} Records',
                  color: PdfColors.blueGrey800,
                  bgColor: PdfColors.blueGrey50,
                ),
              ],
            ),
            pw.SizedBox(height: 14),

            // Transactions Full Details Table
            pw.Text(
              'All Transaction Details (Table Format)',
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blueGrey900,
              ),
            ),
            pw.SizedBox(height: 6),

            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey900),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
              columnWidths: {
                0: const pw.FixedColumnWidth(26), // #
                1: const pw.FixedColumnWidth(88), // Date & Time
                2: const pw.FlexColumnWidth(2.4), // Merchant / Payee / Desc
                3: const pw.FlexColumnWidth(1.5), // Category
                4: const pw.FixedColumnWidth(68), // Mode
                5: const pw.FlexColumnWidth(1.4), // Bank & A/c
                6: const pw.FixedColumnWidth(76), // UTR / Ref No
                7: const pw.FixedColumnWidth(48), // Type
                8: const pw.FixedColumnWidth(82), // Amount
              },
              cellAlignments: {
                0: pw.Alignment.center,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerLeft,
                3: pw.Alignment.centerLeft,
                4: pw.Alignment.centerLeft,
                5: pw.Alignment.centerLeft,
                6: pw.Alignment.centerLeft,
                7: pw.Alignment.center,
                8: pw.Alignment.centerRight,
              },
              headers: [
                '#',
                'Date & Time',
                'Merchant / Payee',
                'Category',
                'Payment Mode',
                'Bank & A/c',
                'UTR / Ref No.',
                'Type',
                'Amount (Rs.)',
              ],
              data: tableData,
            ),
          ];
        },
      ),
    );

    final sanitizedTitle = (filterLabel ?? title ?? 'Statement')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');

    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: 'FinTracker_${sanitizedTitle}_${_dateOnlyFormat.format(DateTime.now())}.pdf',
    );
  }

  static pw.Widget _buildPdfSummaryCard({
    required String title,
    required String amount,
    required PdfColor color,
    required PdfColor bgColor,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: pw.BoxDecoration(
          color: bgColor,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: color, width: 0.6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              title,
              maxLines: 1,
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              amount,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Generate Excel (.xlsx) file and share/save with full details
  static Future<File?> exportToExcel({
    required List<TransactionModel> transactions,
  }) async {
    final excel = xls.Excel.createExcel();
    const sheetName = 'Transactions';
    excel.rename(excel.getDefaultSheet() ?? 'Sheet1', sheetName);
    final sheet = excel[sheetName];

    final headers = [
      'S.No',
      'Date & Time',
      'Type',
      'Category',
      'Merchant / Payee',
      'Payment Mode',
      'Bank / Account',
      'Account Last 4',
      'UTR / Reference No.',
      'Amount (INR)',
      'Raw SMS / Details',
    ];

    sheet.appendRow(headers.map((h) => xls.TextCellValue(h)).toList());

    double grandTotal = 0.0;
    for (int i = 0; i < transactions.length; i++) {
      final t = transactions[i];
      grandTotal += t.amount;
      final isCredit = t.isCredit;
      final typeStr = t.category.toLowerCase().contains('transfer')
          ? 'Transfer'
          : (isCredit ? 'Credit (Income)' : 'Debit (Expense)');

      sheet.appendRow([
        xls.IntCellValue(i + 1),
        xls.TextCellValue(_dateFormat.format(t.dateTime)),
        xls.TextCellValue(typeStr),
        xls.TextCellValue(t.category),
        xls.TextCellValue(t.description),
        xls.TextCellValue(inferPaymentMode(t)),
        xls.TextCellValue(t.bankName),
        xls.TextCellValue(t.accountLast4 ?? '-'),
        xls.TextCellValue(extractUtrOrRef(t)),
        xls.DoubleCellValue(t.amount),
        xls.TextCellValue(t.rawSms),
      ]);
    }

    if (transactions.isNotEmpty) {
      sheet.appendRow([
        xls.TextCellValue(''),
        xls.TextCellValue('GRAND TOTAL'),
        xls.TextCellValue('${transactions.length} Transactions'),
        xls.TextCellValue(''),
        xls.TextCellValue(''),
        xls.TextCellValue(''),
        xls.TextCellValue(''),
        xls.TextCellValue(''),
        xls.TextCellValue(''),
        xls.DoubleCellValue(grandTotal),
        xls.TextCellValue(''),
      ]);
    }

    final fileBytes = excel.encode();
    if (fileBytes == null) return null;

    final tempDir = await getTemporaryDirectory();
    final fileName = 'FinTracker_${_dateOnlyFormat.format(DateTime.now())}.xlsx';
    final file = File('${tempDir.path}/$fileName');
    await file.writeAsBytes(fileBytes);

    await Printing.sharePdf(
      bytes: Uint8List.fromList(fileBytes),
      filename: fileName,
    );

    return file;
  }
}
