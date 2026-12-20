// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import '../models/models.dart';
import 'format.dart';

const Duration kReminderGrace = Duration(minutes: 5);

class ReminderSlot {
  const ReminderSlot({required this.date, required this.time, required this.key, required this.at});
  final String date;
  final String time;
  final String key; // YYYY-MM-DDTHH:MM
  final DateTime at; // local time
}

final RegExp _dateRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
final RegExp _timeRe = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

/// Parses a reminder date + time as device local time. Invalid dates such as
/// 2026-02-31 are rejected instead of rolling over.
ReminderSlot? parseReminderSlot(String date, String time) {
  final d = _dateRe.firstMatch(date.trim());
  final t = _timeRe.firstMatch(time.trim());
  if (d == null || t == null) return null;
  final year = int.parse(d.group(1)!);
  final month = int.parse(d.group(2)!);
  final day = int.parse(d.group(3)!);
  final hour = int.parse(t.group(1)!);
  final minute = int.parse(t.group(2)!);
  if (year < 2000 || year > 2100) return null;
  final at = DateTime(year, month, day, hour, minute);
  if (at.year != year || at.month != month || at.day != day || at.hour != hour || at.minute != minute) {
    return null;
  }
  return ReminderSlot(
    date: '${d.group(1)}-${d.group(2)}-${d.group(3)}',
    time: '${t.group(1)}:${t.group(2)}',
    key: '${d.group(1)}-${d.group(2)}-${d.group(3)}T${t.group(1)}:${t.group(2)}',
    at: at,
  );
}

/// Reminders due now: on, valid, not fired for this slot, within the 5-minute
/// grace window. A missed reminder never fires late.
List<({WatchItem item, ReminderSlot slot})> dueReminders(List<WatchItem> items, DateTime now) {
  final out = <({WatchItem item, ReminderSlot slot})>[];
  for (final item in items) {
    if (!item.reminderOn) continue;
    final slot = parseReminderSlot(item.reminderDate, item.reminderTime);
    if (slot == null || item.reminderFiredFor == slot.key) continue;
    final elapsed = now.difference(slot.at);
    if (elapsed.isNegative || elapsed > kReminderGrace) continue;
    out.add((item: item, slot: slot));
  }
  return out;
}

String formatReminderSlot(ReminderSlot slot) {
  final weekday = kWeekdayShort[slot.at.weekday - 1];
  final month = kMonthShort[slot.at.month - 1];
  return '$weekday, $month ${slot.at.day}, ${slot.at.year} at ${slot.time}';
}

String formatReminderSlotForItem(WatchItem item, [ReminderSlot? parsed]) {
  final slot = parsed ?? parseReminderSlot(item.reminderDate, item.reminderTime);
  return slot == null ? 'Not scheduled' : formatReminderSlot(slot);
}

String reminderTitle(WatchItem item) => 'Reminder: ${item.symbol}';

/// Same parts as the desktop app: ticker, status/bias/catalyst, levels, and the
/// note (or next open trigger / thesis).
String reminderMessage(WatchItem item) {
  final parts = <String>[];
  final first = <String>[item.status, item.bias];
  if (item.catalyst != 'None') first.add(item.catalyst);
  parts.add(first.join(' · '));
  final levels = <String>[];
  if (item.entry.trim().isNotEmpty) levels.add('Entry ${item.entry.trim()}');
  if (item.stop.trim().isNotEmpty) levels.add('Stop ${item.stop.trim()}');
  if (item.target.trim().isNotEmpty) levels.add('Target ${item.target.trim()}');
  if (levels.isNotEmpty) parts.add(levels.join(' · '));
  final note = item.reminderNote.trim();
  if (note.isNotEmpty) {
    parts.add(note);
  } else {
    final open = item.triggers.where((t) => !t.d);
    final trigger = open.isNotEmpty ? open.first : (item.triggers.isNotEmpty ? item.triggers.first : null);
    if (trigger != null) {
      parts.add('Waiting for: ${trigger.t}');
    } else if (item.thesis.trim().isNotEmpty) {
      final thesis = item.thesis.trim();
      parts.add(thesis.length > 160 ? '${thesis.substring(0, 157)}...' : thesis);
    }
  }
  return parts.join('\n');
}

/// Reminder is switched on, valid, and has not fired for its slot yet.
bool reminderIsPending(WatchItem item) {
  if (!item.reminderOn) return false;
  final slot = parseReminderSlot(item.reminderDate, item.reminderTime);
  return slot != null && item.reminderFiredFor != slot.key;
}

/// Merges the reminder fields of two copies of the same watched stock (sync
/// and backup imports keep the local row for everything else). Mirrors the
/// desktop mergeReminderFields: the result is the same whichever side is
/// local, so both devices converge.
/// - a pending reminder beats no pending reminder;
/// - two pending reminders keep the earlier slot (ties: the one that fired);
/// - with neither pending, a slot that already fired beats no history.
WatchItem mergeReminderFields(WatchItem local, WatchItem incoming) {
  final same = local.reminderOn == incoming.reminderOn &&
      local.reminderDate == incoming.reminderDate &&
      local.reminderTime == incoming.reminderTime &&
      local.reminderNote == incoming.reminderNote &&
      local.reminderFiredFor == incoming.reminderFiredFor;
  if (same) return local;
  final localPending = reminderIsPending(local);
  final incomingPending = reminderIsPending(incoming);
  var takeIncoming = false;
  if (localPending && incomingPending) {
    final localKey = parseReminderSlot(local.reminderDate, local.reminderTime)!.key;
    final incomingKey = parseReminderSlot(incoming.reminderDate, incoming.reminderTime)!.key;
    if (incomingKey.compareTo(localKey) < 0) {
      takeIncoming = true;
    } else if (incomingKey == localKey && incoming.reminderFiredFor.compareTo(local.reminderFiredFor) > 0) {
      takeIncoming = true;
    }
  } else if (incomingPending) {
    takeIncoming = true;
  } else if (!localPending) {
    if (incoming.reminderFiredFor.compareTo(local.reminderFiredFor) > 0) takeIncoming = true;
  }
  if (!takeIncoming) return local;
  return local.copyWith(
    reminderOn: incoming.reminderOn,
    reminderDate: incoming.reminderDate,
    reminderTime: incoming.reminderTime,
    reminderNote: incoming.reminderNote,
    reminderFiredFor: incoming.reminderFiredFor,
  );
}

/// Status text for the reminder card.
({String text, String tone}) reminderStatus(WatchItem item, DateTime now) {
  final slot = parseReminderSlot(item.reminderDate, item.reminderTime);
  if (!item.reminderOn) {
    return (text: 'Turn on the switch and pick a date and time.', tone: 'muted');
  }
  if (slot == null) {
    return (
      text: item.reminderDate.isNotEmpty || item.reminderTime.isNotEmpty
          ? 'Add both a date and a time.'
          : 'Pick a date and time for this reminder.',
      tone: 'warn',
    );
  }
  if (item.reminderFiredFor == slot.key) {
    return (text: 'Reminder sent for ${formatReminderSlot(slot)}.', tone: 'muted');
  }
  if (slot.at.isBefore(now)) {
    return (text: '${formatReminderSlot(slot)} has passed. Pick a new date or time to re-arm it.', tone: 'warn');
  }
  return (text: 'Scheduled for ${formatReminderSlot(slot)}.', tone: 'good');
}
