/// Pure Dart local-calendar date helpers.
///
/// All habit logs and journal entries use `YYYY-MM-DD` keys in the user's local
/// calendar date and are never shifted through UTC.
class LocalDate {
  LocalDate._();

  /// Returns the local calendar date string `YYYY-MM-DD` for [date].
  static String format(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Strips time components and returns a local midnight [DateTime].
  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Today's local midnight date.
  static DateTime today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  /// Today's `YYYY-MM-DD` key.
  static String todayKey() => format(today());

  /// Parses a `YYYY-MM-DD` string into a local midnight [DateTime].
  static DateTime? tryParse(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(trimmed);
    if (isoMatch != null) {
      final y = int.parse(isoMatch.group(1)!);
      final m = int.parse(isoMatch.group(2)!);
      final d = int.parse(isoMatch.group(3)!);
      return _safeDate(y, m, d);
    }
    return null;
  }

  /// Parses `YYYY-MM-DD` strictly, throwing [FormatException] on invalid input.
  static DateTime parse(String value) {
    final parsed = tryParse(value);
    if (parsed == null) {
      throw FormatException('Invalid local date key: $value');
    }
    return parsed;
  }

  /// Parses flexible date strings found in Excel headers:
  /// Excel serial numbers, `yyyy-mm-dd`, `dd/mm/yyyy`, `dd-mm-yyyy`,
  /// `mm/dd/yyyy` (when unambiguous), or day-of-month integers with [hintYear]/[hintMonth].
  static DateTime? tryParseFlexible(
    String raw, {
    int? hintYear,
    int? hintMonth,
  }) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    // 1. ISO yyyy-mm-dd or yyyy/mm/dd
    final iso = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:[T\s].*)?$')
        .firstMatch(s);
    if (iso != null) {
      return _safeDate(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
      );
    }

    // 2. dd/mm/yyyy or dd-mm-yyyy (or unambiguous mm/dd/yyyy)
    final dmy = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$').firstMatch(s);
    if (dmy != null) {
      final a = int.parse(dmy.group(1)!);
      final b = int.parse(dmy.group(2)!);
      final y = int.parse(dmy.group(3)!);
      if (a > 12 && b <= 12) return _safeDate(y, b, a);
      if (b > 12 && a <= 12) return _safeDate(y, a, b);
      // Default to dd/mm/yyyy per spec.
      return _safeDate(y, b, a);
    }

    // 3. Excel serial number (days since 1899-12-30)
    final asNum = double.tryParse(s);
    if (asNum != null) {
      if (asNum >= 20000 && asNum <= 80000) {
        final days = asNum.floor();
        final base = DateTime(1899, 12, 30);
        return dateOnly(DateTime(base.year, base.month, base.day + days));
      }
      // 4. Day-of-month integer 1..31 combined with tab name hint
      final asInt = asNum.toInt();
      if (asNum == asInt && asInt >= 1 && asInt <= 31 && hintYear != null && hintMonth != null) {
        return _safeDate(hintYear, hintMonth, asInt);
      }
    }

    // 5. Short label like "Mon 12" or "12 Mon" with hint year/month
    if (hintYear != null && hintMonth != null) {
      final dayOnly = RegExp(r'^(?:[A-Za-z]{2,3}\s+)?(\d{1,2})(?:\s+[A-Za-z]{2,3})?$')
          .firstMatch(s);
      if (dayOnly != null) {
        final d = int.parse(dayOnly.group(1)!);
        if (d >= 1 && d <= 31) return _safeDate(hintYear, hintMonth, d);
      }
    }

    return null;
  }

  /// Extracts a `(year, month)` hint from worksheet tab names like
  /// `Jan 2025`, `2025-01`, `January_2026`, `2025_03`, `2025`.
  static ({int? year, int? month}) inferYearMonthFromTab(
    String tabName, {
    int? fallbackYear,
  }) {
    final lower = tabName.toLowerCase().trim();
    const months = <String, int>{
      'january': 1, 'jan': 1,
      'february': 2, 'feb': 2,
      'march': 3, 'mar': 3,
      'april': 4, 'apr': 4,
      'may': 5,
      'june': 6, 'jun': 6,
      'july': 7, 'jul': 7,
      'august': 8, 'aug': 8,
      'september': 9, 'sep': 9, 'sept': 9,
      'october': 10, 'oct': 10,
      'november': 11, 'nov': 11,
      'december': 12, 'dec': 12,
    };

    final ymMatch = RegExp(r'(20\d{2})[-_\s/](\d{1,2})').firstMatch(lower);
    if (ymMatch != null) {
      final y = int.parse(ymMatch.group(1)!);
      final m = int.parse(ymMatch.group(2)!);
      if (m >= 1 && m <= 12) return (year: y, month: m);
    }

    final myMatch = RegExp(r'(\d{1,2})[-_\s/](20\d{2})').firstMatch(lower);
    if (myMatch != null) {
      final m = int.parse(myMatch.group(1)!);
      final y = int.parse(myMatch.group(2)!);
      if (m >= 1 && m <= 12) return (year: y, month: m);
    }

    final yearMatch = RegExp(r'(20\d{2})').firstMatch(lower);
    final year = yearMatch != null ? int.parse(yearMatch.group(1)!) : fallbackYear;

    int? month;
    for (final entry in months.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(lower)) {
        month = entry.value;
        break;
      }
    }
    return (year: year, month: month);
  }

  /// Adds [days] calendar days safely across DST transitions.
  static DateTime addDays(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  /// Returns the Monday (ISO weekday 1) of the week containing [date].
  static DateTime startOfIsoWeek(DateTime date) {
    final d = dateOnly(date);
    return addDays(d, -(d.weekday - DateTime.monday));
  }

  /// Returns the ISO week key (`YYYY-Www`) for [date].
  static String isoWeekKey(DateTime date) {
    final monday = startOfIsoWeek(date);
    final thursday = addDays(monday, 3);
    final jan4 = DateTime(thursday.year, 1, 4);
    final week1Monday = startOfIsoWeek(jan4);
    final diffDays = thursday.difference(week1Monday).inDays;
    final weekNum = (diffDays ~/ 7) + 1;
    return '${thursday.year}-W${weekNum.toString().padLeft(2, '0')}';
  }

  /// Returns number of days in the given calendar month.
  static int daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  /// Generates inclusive list of local calendar dates from [start] to [end].
  static List<DateTime> range(DateTime start, DateTime end) {
    final s = dateOnly(start);
    final e = dateOnly(end);
    if (e.isBefore(s)) return const [];
    final out = <DateTime>[];
    var cursor = s;
    while (!cursor.isAfter(e)) {
      out.add(cursor);
      cursor = addDays(cursor, 1);
    }
    return out;
  }

  /// Short weekday name (Mon..Sun).
  static String shortWeekday(int isoWeekday) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[(isoWeekday - 1).clamp(0, 6)];
  }

  /// Short month name (Jan..Dec).
  static String shortMonth(int month) {
    const names = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return names[(month - 1).clamp(0, 11)];
  }

  /// Full month name (January..December).
  static String fullMonth(int month) {
    const names = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return names[(month - 1).clamp(0, 11)];
  }

  static String humanDate(DateTime date) =>
      '${shortWeekday(date.weekday)}, ${shortMonth(date.month)} ${date.day}, ${date.year}';

  static String nowUtcIso() => DateTime.now().toUtc().toIso8601String();

  static DateTime? _safeDate(int year, int month, int day) {
    if (year < 1900 || year > 2150 || month < 1 || month > 12 || day < 1) {
      return null;
    }
    final d = DateTime(year, month, day);
    if (d.year != year || d.month != month || d.day != day) return null;
    return d;
  }
}
