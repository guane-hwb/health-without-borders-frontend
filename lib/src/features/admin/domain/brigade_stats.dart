// lib/src/features/admin/domain/brigade_stats.dart
//
// Small counts: the backend does not show a count from 1 to
// `small_cell_threshold` - 1 (5), so it cannot point to a patient. Such a
// count arrives as `null` and is kept as `null` here; the screen shows it as
// «menos de 5». A key missing from the payload still reads as 0.

/// A count, `null` when the backend suppressed it. A missing key reads as 0,
/// as before the suppression existed.
int? _count(Map<String, dynamic> j, String key) {
  if (!j.containsKey(key)) return 0;
  return (j[key] as num?)?.toInt();
}

class StatsScope {
  const StatsScope({this.organizationId, this.organizationName});

  final String? organizationId;
  final String? organizationName;

  factory StatsScope.fromJson(Map<String, dynamic> j) => StatsScope(
    organizationId: j['organization_id'] as String?,
    organizationName: j['organization_name'] as String?,
  );
}

class StatsWindow {
  const StatsWindow({this.dateFrom, this.dateTo});

  final DateTime? dateFrom;
  final DateTime? dateTo;

  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;

  factory StatsWindow.fromJson(Map<String, dynamic> j) =>
      StatsWindow(dateFrom: _date(j['date_from']), dateTo: _date(j['date_to']));
}

class StatsTotals {
  const StatsTotals({
    required this.patients,
    required this.patientsWithBirthDate,
    required this.minors,
    required this.minorsPct,
    required this.vaccineDoses,
    required this.allergies,
    required this.encounters,
  });

  // `null` = suppressed (from 1 to the threshold - 1).
  final int? patients;
  final int? patientsWithBirthDate;
  final int? minors;
  // `null` when computed from a suppressed count.
  final double? minorsPct;
  final int? vaccineDoses;
  final int? allergies;
  final int? encounters;

  bool get hasSuppressed =>
      patients == null ||
      patientsWithBirthDate == null ||
      minors == null ||
      vaccineDoses == null ||
      allergies == null ||
      encounters == null;

  factory StatsTotals.fromJson(Map<String, dynamic> j) => StatsTotals(
    patients: _count(j, 'patients'),
    patientsWithBirthDate: _count(j, 'patients_with_birth_date'),
    minors: _count(j, 'minors'),
    minorsPct: j.containsKey('minors_pct')
        ? (j['minors_pct'] as num?)?.toDouble()
        : 0.0,
    vaccineDoses: _count(j, 'vaccine_doses'),
    allergies: _count(j, 'allergies'),
    encounters: _count(j, 'encounters'),
  );
}

class TrendMetric {
  const TrendMetric({
    required this.current,
    required this.previous,
    this.deltaPct,
  });

  // `null` = suppressed.
  final int? current;
  final int? previous;
  final double? deltaPct;

  bool get hasNoBaseline => deltaPct == null;

  /// The change is hidden because a count it uses is suppressed.
  bool get isSuppressed => current == null || previous == null;

  factory TrendMetric.fromJson(Map<String, dynamic> j) => TrendMetric(
    current: _count(j, 'current'),
    previous: _count(j, 'previous'),
    deltaPct: (j['delta_pct'] as num?)?.toDouble(),
  );
}

class StatsTrend {
  const StatsTrend({
    required this.period,
    required this.patients,
    required this.vaccineDoses,
    required this.encounters,
  });

  final String period;
  final TrendMetric patients;
  final TrendMetric vaccineDoses;
  final TrendMetric encounters;

  bool get isMonthly => period == 'month';

  static TrendMetric _metric(Object? v) => v is Map<String, dynamic>
      ? TrendMetric.fromJson(v)
      : const TrendMetric(current: 0, previous: 0);

  factory StatsTrend.fromJson(Map<String, dynamic> j) => StatsTrend(
    period: (j['period'] as String?) ?? 'month',
    patients: _metric(j['patients']),
    vaccineDoses: _metric(j['vaccine_doses']),
    encounters: _metric(j['encounters']),
  );
}

class VaccineStat {
  const VaccineStat({
    required this.code,
    required this.name,
    required this.count,
  });

  final String code;
  final String name;
  final int count;

  static const String uncoded = 'UNCODED';

  bool get isUncoded => code == uncoded;

  factory VaccineStat.fromJson(Map<String, dynamic> j) => VaccineStat(
    code: (j['code'] as String?) ?? uncoded,
    name: (j['name'] as String?) ?? '',
    count: (j['count'] as num?)?.toInt() ?? 0,
  );
}

class AllergyStat {
  const AllergyStat({
    required this.allergen,
    required this.category,
    required this.count,
  });

  final String allergen;
  final String category;
  final int count;

  factory AllergyStat.fromJson(Map<String, dynamic> j) => AllergyStat(
    allergen: (j['allergen'] as String?) ?? '',
    category: (j['category'] as String?) ?? '06',
    count: (j['count'] as num?)?.toInt() ?? 0,
  );
}

class NationalityStat {
  const NationalityStat({required this.code, required this.count});

  final String code;
  final int count;

  static const String unknown = 'UNK';

  bool get isUnknown => code == unknown;

  factory NationalityStat.fromJson(Map<String, dynamic> j) => NationalityStat(
    code: (j['code'] as String?) ?? unknown,
    count: (j['count'] as num?)?.toInt() ?? 0,
  );
}

class BrigadeStats {
  const BrigadeStats({
    required this.scope,
    required this.generatedAt,
    required this.window,
    required this.totals,
    required this.trend,
    required this.vaccines,
    required this.allergies,
    required this.allergiesOthers,
    required this.nationalities,
    required this.nationalitiesOthers,
    this.vaccinesOthers = 0,
    this.smallCellThreshold = defaultSmallCellThreshold,
  });

  /// What the backend uses (2026-12-11); a payload without the field reads so.
  static const int defaultSmallCellThreshold = 5;

  final StatsScope scope;
  final DateTime? generatedAt;
  final StatsWindow window;
  final StatsTotals totals;
  final StatsTrend trend;
  final List<VaccineStat> vaccines;
  final List<AllergyStat> allergies;
  // Entries left out of each list, because they are small or the list is
  // full. `null` = suppressed; 0 = none.
  final int? vaccinesOthers;
  final int? allergiesOthers;
  final List<NationalityStat> nationalities;
  final int? nationalitiesOthers;

  /// Counts from 1 to this value minus 1 arrive as `null`.
  final int smallCellThreshold;

  /// Some figure on screen is shown as «menos de 5».
  bool get hasSuppressed =>
      totals.hasSuppressed ||
      vaccinesOthers == null ||
      allergiesOthers == null ||
      nationalitiesOthers == null;

  bool get isEmpty =>
      totals.patients == 0 &&
      totals.vaccineDoses == 0 &&
      totals.encounters == 0 &&
      totals.allergies == 0;

  int get maxVaccineCount =>
      vaccines.fold<int>(0, (m, v) => v.count > m ? v.count : m);

  int get allergyCategoryCount =>
      allergies.map((a) => a.category).toSet().length;

  static List<T> _list<T>(
    Object? raw,
    T Function(Map<String, dynamic>) parse,
  ) => raw is List
      ? raw.whereType<Map<String, dynamic>>().map(parse).toList()
      : <T>[];

  static Map<String, dynamic> _map(Object? raw) =>
      raw is Map<String, dynamic> ? raw : const <String, dynamic>{};

  factory BrigadeStats.fromJson(Map<String, dynamic> j) => BrigadeStats(
    scope: StatsScope.fromJson(_map(j['scope'])),
    generatedAt: j['generated_at'] is String
        ? DateTime.tryParse(j['generated_at'] as String)
        : null,
    window: StatsWindow.fromJson(_map(j['window'])),
    totals: StatsTotals.fromJson(_map(j['totals'])),
    trend: StatsTrend.fromJson(_map(j['trend'])),
    vaccines: _list(j['vaccines'], VaccineStat.fromJson),
    allergies: _list(j['allergies'], AllergyStat.fromJson),
    allergiesOthers: _count(j, 'allergies_others'),
    nationalities: _list(j['nationalities'], NationalityStat.fromJson),
    nationalitiesOthers: _count(j, 'nationalities_others'),
    vaccinesOthers: _count(j, 'vaccines_others'),
    smallCellThreshold:
        (j['small_cell_threshold'] as num?)?.toInt() ??
        defaultSmallCellThreshold,
  );
}
