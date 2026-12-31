import '../../core/utils/json_utils.dart';
import 'enums.dart';

/// Recurring transaction template for automatic rent/maintenance generation.
///
/// Templates define the recurring pattern (frequency, start/next run dates)
/// and can be used to auto-generate [LedgerTransaction] entries when the
/// next run date arrives.
class RecurringTransactionTemplate {
  const RecurringTransactionTemplate({
    required this.id,
    required this.ownerId,
    this.propertyId,
    this.tenantId,
    required this.type,
    required this.category,
    required this.amount,
    this.frequency = TransactionFrequency.MONTHLY,
    required this.startDate,
    this.nextRunDate,
    this.active = true,
  });

  /// Unique identifier for the template.
  final String id;

  /// Denormalised owner uid — enables collection-group filtering.
  final String ownerId;

  /// Optional property association (null = property-agnostic / global template).
  final String? propertyId;

  /// Optional tenant association (null = not tenant-specific).
  final String? tenantId;

  /// Type of recurring transaction (rent, maintenance, EB bill, etc.).
  final TransactionType type;

  /// Category (INCOME or EXPENSE).
  final TransactionCategory category;

  /// Transaction amount (rounded to 2 decimal places).
  final double amount;

  /// How often the transaction recurs.
  final TransactionFrequency frequency;

  /// First date this template should generate a transaction.
  final DateTime startDate;

  /// Next date a transaction should be generated (null until first generation).
  final DateTime? nextRunDate;

  /// Whether this template is active (inactive templates are skipped).
  final bool active;

  /// Factory from Firestore [Map].
  factory RecurringTransactionTemplate.fromJson(Map<String, dynamic> json) => RecurringTransactionTemplate(
        id: JsonUtils.toStr(json['id']),
        ownerId: JsonUtils.toStr(json['ownerId']),
        propertyId: JsonUtils.toNullableStr(json['propertyId']),
        tenantId: JsonUtils.toNullableStr(json['tenantId']),
        type: enumFromName(
          TransactionType.values,
          json['type'],
          TransactionType.RENT_PAYMENT,
        ),
        category: enumFromName(
          TransactionCategory.values,
          json['category'],
          TransactionCategory.INCOME,
        ),
        amount: JsonUtils.toDouble(json['amount']),
        frequency: enumFromName(
          TransactionFrequency.values,
          json['frequency'],
          TransactionFrequency.MONTHLY,
        ),
        startDate: JsonUtils.toDateTimeOr(json['startDate'], DateTime.now()),
        nextRunDate: json['nextRunDate'] == null
            ? null
            : JsonUtils.toDateTime(json['nextRunDate']),
        active: JsonUtils.toBool(json['active'], true),
      );

  /// Convert to Firestore [Map].
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'ownerId': ownerId,
        'propertyId': propertyId,
        'tenantId': tenantId,
        'type': type.name,
        'category': category.name,
        'amount': JsonUtils.money(amount),
        'frequency': frequency.name,
        'startDate': JsonUtils.fromDateTime(startDate),
        'nextRunDate': nextRunDate != null ? JsonUtils.fromDateTime(nextRunDate) : null,
        'active': active,
      };

  /// Create a copy with updated fields.
  RecurringTransactionTemplate copyWith({
    String? id,
    String? ownerId,
    String? propertyId,
    String? tenantId,
    TransactionType? type,
    TransactionCategory? category,
    double? amount,
    TransactionFrequency? frequency,
    DateTime? startDate,
    DateTime? nextRunDate,
    bool? active,
  }) =>
      RecurringTransactionTemplate(
        id: id ?? this.id,
        ownerId: ownerId ?? this.ownerId,
        propertyId: propertyId ?? this.propertyId,
        tenantId: tenantId ?? this.tenantId,
        type: type ?? this.type,
        category: category ?? this.category,
        amount: amount ?? this.amount,
        frequency: frequency ?? this.frequency,
        startDate: startDate ?? this.startDate,
        nextRunDate: nextRunDate ?? this.nextRunDate,
        active: active ?? this.active,
      );

  @override
  bool operator ==(Object other) =>
      other is RecurringTransactionTemplate &&
      other.id == id &&
      other.ownerId == ownerId &&
      other.propertyId == propertyId &&
      other.tenantId == tenantId &&
      other.type == type &&
      other.category == category &&
      other.amount == amount &&
      other.frequency == frequency &&
      other.startDate == startDate &&
      other.nextRunDate == nextRunDate &&
      other.active == active;

  @override
  int get hashCode =>
      Object.hash(
        id,
        ownerId,
        propertyId,
        tenantId,
        type,
        category,
        amount,
        frequency,
        startDate,
        nextRunDate,
        active,
      );

  @override
  String toString() =>
      'RecurringTransactionTemplate($id, ${type.name}, \$${amount.toStringAsFixed(2)})';
}
