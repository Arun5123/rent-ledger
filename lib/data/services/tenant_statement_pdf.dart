import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../domain/models/ledger_transaction.dart';
import '../../domain/models/property.dart';
import '../../domain/models/tenant.dart';
import 'pdf_document_theme.dart';

/// Builds a tenant statement PDF showing all transactions for a tenant.
class TenantStatementPdfBuilder {
  const TenantStatementPdfBuilder();

  /// Band color for table headers (matches PdfFontSet._band).
  static const PdfColor _bandColor = PdfColor.fromInt(0xFFF3F4F6);

  Future<Uint8List> build({
    required Property property,
    required Tenant tenant,
    required List<LedgerTransaction> transactions,
  }) async {
    final fonts = await PdfFontSet.resolve();
    final document = pw.Document(
      title: 'Tenant Statement — ${tenant.name}',
      author: 'RentLedger',
    );

    final sortedTxns = List<LedgerTransaction>.from(transactions)
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

    final incomeTotal = sortedTxns
        .where((t) => t.isIncome)
        .fold<double>(0, (sum, t) => sum + t.amount);
    final expenseTotal = sortedTxns
        .where((t) => t.isExpense)
        .fold<double>(0, (sum, t) => sum + t.amount);

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 22),
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        footer: (context) => PdfBlocks.footer(
          fonts: fonts,
          note: 'Computer generated statement • RentLedger',
          context: context,
        ),
        build: (context) => <pw.Widget>[
          PdfBlocks.header(
            fonts: fonts,
            title: 'Tenant Statement',
            subtitle: '${property.propertyName} • ${property.city}',
            trailing: 'Dated ${Formatters.date(DateTime.now())}',
          ),
          PdfBlocks.detailPanel(
            fonts: fonts,
            title: 'Tenant Information',
            rows: <(String, String)>[
              ('Tenant', tenant.name),
              if (tenant.phone.isNotEmpty) ('Phone', tenant.phone),
              if (tenant.email != null) ('Email', tenant.email!),
              ('Property', property.propertyName),
              ('Lease start', Formatters.date(tenant.leaseStartDate)),
              if (tenant.leaseEndDate != null)
                ('Lease end', Formatters.date(tenant.leaseEndDate!)),
              ('Status', tenant.status.label),
              ('Security deposit', fonts.money(tenant.advanceDepositAmount)),
            ],
          ),
          pw.SizedBox(height: 18),
          if (sortedTxns.isEmpty) ...[
            pw.Text('No transactions recorded for this tenant.', style: fonts.bodyMuted),
          ] else ...[
            pw.Text('Transaction Summary', style: fonts.heading),
            pw.SizedBox(height: 6),
            PdfBlocks.lineItemTable(
              fonts: fonts,
              items: <(String, String)>[
                ('Total income received', fonts.money(incomeTotal)),
                ('Total expenses recorded', fonts.money(expenseTotal)),
                ('Net balance', incomeTotal - expenseTotal == 0
                    ? fonts.money(0)
                    : (incomeTotal - expenseTotal > 0
                        ? fonts.moneyShort(incomeTotal - expenseTotal)
                        : fonts.moneyShort(-(incomeTotal - expenseTotal)))),
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Text('Transaction Ledger', style: fonts.heading),
            pw.SizedBox(height: 6),
            _transactionTable(fonts, sortedTxns),
          ],
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfFontSet.band,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Generated on ${Formatters.dateTime(DateTime.now())}',
                  style: fonts.bodyMuted,
                ),
                pw.Text(
                  'RentLedger • ${AppConstants.appName}',
                  style: fonts.bodyMuted,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return document.save();
  }

  pw.Widget _transactionTable(PdfFontSet fonts, List<LedgerTransaction> txns) {
    if (txns.isEmpty) {
      return pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 24),
        alignment: pw.Alignment.center,
        child: pw.Text('No transactions recorded.', style: fonts.bodyMuted),
      );
    }

    return pw.TableHelper.fromTextArray(
      headers: const <String>[
        'Date',
        'Type',
        'Period',
        'Method',
        'Amount',
      ],
      data: txns.map((txn) => <String>[
            Formatters.dateTime(txn.recordedAt),
            txn.type.label,
            txn.billingPeriod,
            txn.paymentMethod.label,
            '${txn.isExpense ? '-' : ''}${fonts.moneyShort(txn.amount)}',
          ]).toList(growable: false),
      headerStyle: fonts.label,
      headerDecoration: const pw.BoxDecoration(color: _bandColor),
      cellStyle: fonts.body,
      cellAlignments: const <int, pw.Alignment>{
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerLeft,
        3: pw.Alignment.centerLeft,
        4: pw.Alignment.centerRight,
      },
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: PdfFontSet.line, width: 0.5),
        bottom: pw.BorderSide(color: PdfFontSet.line, width: 0.5),
      ),
      headerPadding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(1.5),
        1: pw.FlexColumnWidth(1.5),
        2: pw.FlexColumnWidth(1.3),
        3: pw.FlexColumnWidth(1.3),
        4: pw.FlexColumnWidth(1.5),
      },
    );
  }
}
