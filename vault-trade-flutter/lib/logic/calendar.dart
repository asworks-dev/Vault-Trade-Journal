// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'defaults.dart';
import 'format.dart';

class CalendarCell {
  const CalendarCell({required this.date, required this.inMonth, required this.isToday});

  final DateTime date;
  final bool inMonth;
  final bool isToday;

  String get key => dateKey(date);
}

/// Sunday-first weeks covering [year]-[month] (1-based month), including the
/// adjacent-month days that share the first and last week rows.
List<List<CalendarCell>> monthWeeks(int year, int month, {DateTime? today}) {
  final now = today ?? DateTime.now();
  final todayKeyValue = dateKey(now);
  final first = DateTime(year, month, 1);
  final offset = first.weekday % 7; // Sunday = 0
  final daysInMonth = DateTime(year, month + 1, 0).day;
  final weekCount = ((offset + daysInMonth) / 7).ceil();
  final weeks = <List<CalendarCell>>[];
  for (var w = 0; w < weekCount; w++) {
    final row = <CalendarCell>[];
    for (var d = 0; d < 7; d++) {
      final date = DateTime(year, month, 1 - offset + w * 7 + d);
      row.add(CalendarCell(
        date: date,
        inMonth: date.month == month && date.year == year,
        isToday: dateKey(date) == todayKeyValue,
      ));
    }
    weeks.add(row);
  }
  return weeks;
}

/// One Sunday–Saturday row of a month calendar with its desktop-style week
/// rollup label. [startKey] and [endKey] cover only the days inside the month.
class MonthWeek {
  const MonthWeek({required this.index, required this.cells, required this.startKey, required this.endKey});
  final int index;
  final List<CalendarCell> cells;
  final String startKey;
  final String endKey;

  String get range => '${shortDate(startKey)} – ${shortDate(endKey)}';
}

List<MonthWeek> monthWeekRollups(int year, int month, {DateTime? today}) {
  final out = <MonthWeek>[];
  for (final row in monthWeeks(year, month, today: today)) {
    final inMonth = row.where((cell) => cell.inMonth).toList();
    if (inMonth.isEmpty) continue;
    out.add(MonthWeek(index: out.length + 1, cells: row, startKey: inMonth.first.key, endKey: inMonth.last.key));
  }
  return out;
}

/// The Sunday that starts the week containing [date].
DateTime weekStartOf(DateTime date) => DateTime(date.year, date.month, date.day - (date.weekday % 7));

/// The Saturday that ends the week containing [date].
DateTime weekEndOf(DateTime date) {
  final start = weekStartOf(date);
  return DateTime(start.year, start.month, start.day + 6);
}

String weekRangeLabel(DateTime anyDay) {
  final start = weekStartOf(anyDay);
  final end = weekEndOf(anyDay);
  return '${shortDate(dateKey(start))} – ${shortDate(dateKey(end))}';
}

/// 1-based index of the Sunday–Saturday week row that holds [date] inside the
/// month grid for [year]-[month]. Mirrors the desktop "Week 1", "Week 2"
/// rollup labels, which count the rows of the shown month.
int monthWeekIndex(DateTime date, int year, int month) {
  final offset = DateTime(year, month, 1).weekday % 7;
  final gridStart = DateTime(year, month, 1 - offset);
  return weekStartOf(date).difference(gridStart).inDays ~/ 7 + 1;
}

/// ISO 8601 week number (weeks start on Monday, week 1 holds the first Thursday).
int isoWeekNumber(DateTime date) {
  final day = DateTime.utc(date.year, date.month, date.day);
  final thursday = day.add(Duration(days: 4 - day.weekday));
  final yearStart = DateTime.utc(thursday.year, 1, 1);
  return thursday.difference(yearStart).inDays ~/ 7 + 1;
}

bool isLeapYear(int year) => (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;

int daysInYear(int year) => isLeapYear(year) ? 366 : 365;
