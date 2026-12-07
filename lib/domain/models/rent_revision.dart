import '../../core/utils/json_utils.dart';

/// A rent revision that changes the rent amount from a specific month onwards.
///
/// Rent revisions are stored in chronological order. When calculating expected
/// amounts for a billing period, the effective rent is the last revision
/// whose [effectiveFrom] month is <= the billing period.
class RentRevision {
  const RentRevision({
    required this.effectiveFrom,
    required this.newRent,
    required this.newMaintenance,
    this.reason,
    required this.createdAt,
  });

  /// The first month (YYYY-MM) to which this revised rent applies.
  /// Past months retain the original rent.
  final DateTime effectiveFrom;

  /// The new monthly rent amount from this revision onward.
  final double newRent;

  /// The new monthly maintenance amount from this revision onward (optional).
  final double newMaintenance;

  /// Optional reason for the revision (e.g., "Annual increase", "Market adjustment").
  final String? reason;

  /// When this revision was recorded.
  final DateTime createdAt;

  factory RentRevision.fromJson(Map<String, dynamic> json) => RentRevision(
        effectiveFrom: JsonUtils.toDateTimeOr(json['effectiveFrom'], DateTime.now()),
        newRent: JsonUtils.toDouble(json['newRent']),
        newMaintenance: JsonUtils.toDouble(json['newMaintenance']),
        reason: JsonUtils.toNullableStr(json['reason']),
        createdAt: JsonUtils.toDateTimeOr(json['createdAt'], DateTime.now()),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'effectiveFrom': JsonUtils.fromDateTime(effectiveFrom),
        'newRent': JsonUtils.money(newRent),
        'newMaintenance': JsonUtils.money(newMaintenance),
        'reason': reason,
        'createdAt': JsonUtils.fromDateTime(createdAt),
      };
}

/// Helper to find the effective rent/maintenance for a given billing period.
class RentRateResolver {
  /// Returns the rent and maintenance applicable for [periodKey] (YYYY-MM).
  ///
  /// Uses the last revision whose effectiveFrom <= periodKey, or falls back
  /// to the base property rates if no revision applies.
  static (double rent, double maintenance) resolveRate({
    required double baseRent,
    required double baseMaintenance,
    required List<RentRevision> revisions,
    required String periodKey,
  }) {
    // Parse the period key to get year and month
    final parts = periodKey.split('-');
    if (parts.length != 2) {
      return (baseRent, baseMaintenance);
    }
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null) {
      return (baseRent, baseMaintenance);
    }
    final periodDate = DateTime(year, month, 1);

    // Find the applicable revision (latest effectiveFrom <= periodDate)
    double rent = baseRent;
    double maintenance = baseMaintenance;

    for (final revision in revisions) {
      if (_isPeriodOnOrAfter(revision.effectiveFrom, periodDate)) {
        rent = revision.newRent;
        maintenance = revision.newMaintenance;
      }
    }

    return (rent, maintenance);
  }

  /// Checks if [periodDate] is on or after the revision's effective month.
  static bool _isPeriodOnOrAfter(DateTime effectiveFrom, DateTime periodDate) {
    if (periodDate.year < effectiveFrom.year) return false;
    if (periodDate.year > effectiveFrom.year) return true;
    return periodDate.month >= effectiveFrom.month;
  }
}
