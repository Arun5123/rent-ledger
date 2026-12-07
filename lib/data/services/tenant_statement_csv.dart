import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';

import '../../core/utils/formatters.dart';
import '../../domain/models/ledger_transaction.dart';

/// Builds a CSV export of a tenant's transaction history.
class TenantStatementCsvExporter {
  const TenantStatementCsvExporter();

  Uint8List build(List<LedgerTransaction> transactions) {
    final sortedTxns = List<LedgerTransaction>.from(transactions)
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

    final rows = <List<Object?>>[
      <Object?>[
        'Date',
        'Type',
        'Category',
        'Period',
        'Method',
        'Amount',
        'Notes',
      ],
      ...sortedTxns.map((txn) => <Object?>[
            txn.recordedAt.toIso8601String(),
            txn.type.label,
            txn.category.label,
            txn.billingPeriod,
            txn.paymentMethod.label,
            txn.isExpense ? -txn.amount : txn.amount,
            txn.notes ?? '',
          ]),
    ];

    const converter = ListToCsvConverter();
    return Uint8List.fromList(utf8.encode(converter.convert(rows)));
  }

  String fileNameFor(String tenantName) {
    final safeName = tenantName.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    return '${safeName}_statement_${Formatters.dateTime(DateTime.now()).replaceAll(' ', '_')}.csv';
  }
}
