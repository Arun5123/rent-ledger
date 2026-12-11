import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/breadcrumb.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../domain/models/enums.dart';
import '../../../domain/models/ledger_transaction.dart';
import '../../../domain/models/property.dart';
import '../../../domain/models/tenant.dart';
import '../../../presentation/screens/transactions/transaction_entry_sheet.dart';
import '../../../providers/app_providers.dart';
import '../../../providers/property_providers.dart';
import '../../../providers/tenant_providers.dart';
import '../../../providers/transaction_providers.dart';

/// Shows every payment, adjustment, refund and pending amount for a tenant
/// in date order (newest first).
class TenantRentHistoryScreen extends ConsumerStatefulWidget {
  const TenantRentHistoryScreen({super.key, required this.tenantId});

  final String tenantId;

  @override
  ConsumerState<TenantRentHistoryScreen> createState() => _TenantRentHistoryScreenState();
}

class _TenantRentHistoryScreenState extends ConsumerState<TenantRentHistoryScreen> {
  ExportFormat? _exporting;

  Future<void> _exportTenantStatement(ExportFormat format) async {
    
    if (!mounted) return;
    setState(() => _exporting = format);
    
    try {
      final allTenantsAsync = ref.watch(allTenantsProvider);
      final allTenants = allTenantsAsync.valueOrNull ?? const <Tenant>[];
      final tenant = allTenants.firstWhere(
        (t) => t.tenantId == widget.tenantId,
        orElse: () => throw Exception('Tenant not found'),
      );
      
      final property = ref.watch(propertyProvider(tenant.propertyId));
      
      if (property == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Property not found. Cannot export.')),
        );
        return;
      }
      
      final transactions = ref.watch(tenantTransactionsProvider(widget.tenantId));
      
      Uint8List bytes;
      
      if (format == ExportFormat.PDF) {
        final builder = ref.read(tenantStatementPdfBuilderProvider);
        bytes = await builder.build(
          property: property,
          tenant: tenant,
          transactions: transactions,
        );
      } else if (format == ExportFormat.CSV) {
        final exporter = ref.read(tenantStatementCsvExporterProvider);
        bytes = exporter.build(transactions);
      } else {
        if (!mounted) return;
        setState(() => _exporting = null);
        return;
      }
      
      final saver = ref.read(exportFileSaverProvider);
      final now = DateTime.now();
      final sanitizedName = tenant.name.replaceAll(RegExp('[^A-Za-z0-9]+'), '_');
      final fileName = format == ExportFormat.PDF
          ? 'Tenant_Statement_${Formatters.monthLabel(Formatters.periodKey(now))}.pdf'
          : '${sanitizedName}_transactions.csv';
      
      final path = await saver.save(
        fileName: fileName,
        bytes: bytes,
      );
      
      if (!mounted) return;
      await saver.share(
        filePath: path,
        subject: 'Tenant Statement - ${tenant.name}',
        text: 'Transaction history for ${tenant.name} at ${property.propertyName}',
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export: ${error.toString()}')),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final allTenantsAsync = ref.watch(allTenantsProvider);
    final allTenants = allTenantsAsync.valueOrNull ?? const <Tenant>[];

    Tenant tenant;
    Property? property;
    try {
      tenant = allTenants.firstWhere(
        (t) => t.tenantId == widget.tenantId,
        orElse: () => throw Exception('Tenant not found'),
      );
      if (tenant.propertyId.isNotEmpty) {
        property = ref.watch(propertyProvider(tenant.propertyId));
      }
    } catch (_) {
      tenant = Tenant(
        tenantId: widget.tenantId,
        propertyId: '',
        ownerId: '',
        name: 'Unknown',
        phone: '',
        leaseStartDate: DateTime.now(),
        status: TenantStatus.ACTIVE,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
    }

    final transactions = ref.watch(tenantTransactionsProvider(widget.tenantId));
    
    // Calculate totals
    double totalIncome = 0;
    double totalExpense = 0;
    for (final txn in transactions) {
      if (txn.isIncome) {
        totalIncome += txn.amount;
      } else {
        totalExpense += txn.amount;
      }
    }

    final breadcrumbs = [
      BreadcrumbItem(
        label: 'Properties',
        onTap: () => context.go(AppRoutes.properties),
      ),
      if (property != null) ...[
        BreadcrumbItem(
          label: property!.propertyName,
          onTap: () => context.go(AppRoutes.property(property!.propertyId)),
        ),
        BreadcrumbItem(label: tenant.name, isCurrent: true),
      ] else ...[
        BreadcrumbItem(label: 'Properties', onTap: () => context.go(AppRoutes.properties)),
        BreadcrumbItem(label: tenant.name, isCurrent: true),
      ],
    ];

    return Scaffold(
      appBar: BreadcrumbsAppBar(
        breadcrumbs: breadcrumbs,
        title: Text(tenant.name.isNotEmpty ? '${tenant.name} · History' : 'History'),
        onBack: () => context.go(AppRoutes.properties),
        actions: [
          if (tenant.propertyId.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.arrow_forward),
              tooltip: 'Back to property',
              onPressed: () => context.go(AppRoutes.property(tenant.propertyId)),
            ),
          _exportButton(ExportFormat.PDF),
          _exportButton(ExportFormat.CSV),
        ],
      ),
      body: Column(
        children: [
          if (transactions.isNotEmpty) ...[
            _SummaryCard(
              totalIncome: totalIncome,
              totalExpense: totalExpense,
              transactionCount: transactions.length,
            ),
            const SizedBox(height: 12),
          ],
          if (transactions.isEmpty)
            const Expanded(
              child: EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No transactions yet',
                message: 'No payments or adjustments recorded for this tenant.',
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                itemCount: transactions.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final txn = transactions[index];
                  return _TransactionTile(txn: txn);
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _exportButton(ExportFormat format) {
    final busy = _exporting == format;
    return IconButton(
      tooltip: 'Export as ${format.label}',
      icon: busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(_iconFor(format), size: 22),
      onPressed: () => _exportTenantStatement(format),
    );
  }

  IconData _iconFor(ExportFormat format) => switch (format) {
    ExportFormat.PDF => Icons.picture_as_pdf_outlined,
    ExportFormat.CSV => Icons.description_outlined,
    ExportFormat.EXCEL => Icons.grid_on_outlined,
  };
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.totalIncome,
    required this.totalExpense,
    required this.transactionCount,
  });

  final double totalIncome;
  final double totalExpense;
  final int transactionCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(title: 'Summary'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SummaryItem(
                    label: 'Total Income',
                    value: totalIncome,
                    color: context.ledgerColors.income,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _SummaryItem(
                    label: 'Total Expense',
                    value: totalExpense,
                    color: context.ledgerColors.expense,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SummaryItem(
                    label: 'Transactions',
                    value: transactionCount.toDouble(),
                    color: color.primary,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _SummaryItem(
                    label: 'Net',
                    value: totalIncome - totalExpense,
                    color: (totalIncome - totalExpense) >= 0
                        ? context.ledgerColors.income
                        : context.ledgerColors.expense,
                    emphasize: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem({
    required this.label,
    required this.value,
    required this.color,
    this.emphasize = false,
  });

  final String label;
  final double value;
  final Color color;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          Formatters.currencyShort(value),
          style: TextStyle(
            fontSize: 16,
            fontWeight: emphasize ? FontWeight.w700 : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _TransactionTile extends ConsumerWidget {
  const _TransactionTile({required this.txn});

  final LedgerTransaction txn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isIncome = txn.isIncome;
    final color = isIncome
        ? context.ledgerColors.income
        : context.ledgerColors.expense;

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            _typeIcon(txn.type),
            size: 22,
            color: color,
          ),
        ),
        title: Text(
          '${txn.type.label} · ${Formatters.date(txn.recordedAt)}',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${txn.paymentMethod.label}'
              '${txn.billingPeriod.isNotEmpty ? ' · Period: ${txn.billingPeriod}' : ''}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        trailing: Text(
          '${isIncome ? '+' : '-'}${Formatters.currencyShort(txn.amount)}',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        onTap: () => showTransactionEntrySheet(
          context,
          propertyId: txn.propertyId,
          existing: txn,
        ),
      ),
    );
  }

  IconData _typeIcon(TransactionType type) {
    return switch (type) {
      TransactionType.RENT_PAYMENT => Icons.payments,
      TransactionType.MAINTENANCE_FEE => Icons.build,
      TransactionType.EB_BILL => Icons.electric_meter,
      TransactionType.WATER_BILL => Icons.water,
      TransactionType.ADVANCE_RECEIVED => Icons.account_balance_wallet,
      TransactionType.ADVANCE_REFUND => Icons.account_balance,
      TransactionType.PROPERTY_EXPENSE => Icons.description,
      TransactionType.WAIVER => Icons.cancel_outlined,
      TransactionType.OTHER => Icons.receipt_long_outlined,
    };
  }
}
