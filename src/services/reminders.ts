/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/*
 * Watchlist reminders. A reminder is a local date + time on this computer; it
 * fires while the app is running, inside a short grace window, and is marked
 * fired for that slot so it never repeats. NOTE (mobile): the mobile app must
 * schedule the same watchlist fields as device notifications too; see
 * docs/reminders.md.
 */
import type { WatchItem } from '../../shared/watchlist';

/** How late a reminder may still fire (timer jitter, minimised window). */
export const REMINDER_GRACE_MS = 5 * 60_000;
/** How often the running app checks for due reminders. */
export const REMINDER_TICK_MS = 10_000;

export interface ReminderSlot {
  date: string;
  time: string;
  /** `YYYY-MM-DDTHH:MM`, stored in reminderFiredFor after firing. */
  key: string;
  /** Local time the reminder is due. */
  at: Date;
}

const DATE_RE = /^(\d{4})-(\d{2})-(\d{2})$/;
const TIME_RE = /^([01]\d|2[0-3]):([0-5]\d)$/;

/** Parses a reminder date + time as local time; null when empty or invalid. */
export function parseReminderSlot(date: string, time: string): ReminderSlot | null {
  const dateParts = DATE_RE.exec(date.trim());
  const timeParts = TIME_RE.exec(time.trim());
  if (!dateParts || !timeParts) return null;
  const year = Number(dateParts[1]);
  const month = Number(dateParts[2]);
  const day = Number(dateParts[3]);
  const hour = Number(timeParts[1]);
  const minute = Number(timeParts[2]);
  if (year < 2000 || year > 2100) return null;
  const at = new Date(year, month - 1, day, hour, minute, 0, 0);
  // Rejects dates such as 2026-02-31 that Date would silently roll over.
  if (at.getFullYear() !== year || at.getMonth() !== month - 1 || at.getDate() !== day) return null;
  return {
    date: `${dateParts[1]}-${dateParts[2]}-${dateParts[3]}`,
    time: `${timeParts[1]}:${timeParts[2]}`,
    key: `${dateParts[1]}-${dateParts[2]}-${dateParts[3]}T${timeParts[1]}:${timeParts[2]}`,
    at,
  };
}

/** Reminders that are due now: on, valid, not yet fired for this slot, within the grace window. */
export function dueReminders(items: WatchItem[], now: Date): Array<{ item: WatchItem; slot: ReminderSlot }> {
  const due: Array<{ item: WatchItem; slot: ReminderSlot }> = [];
  for (const item of items) {
    if (!item.reminderOn) continue;
    const slot = parseReminderSlot(item.reminderDate, item.reminderTime);
    if (!slot || item.reminderFiredFor === slot.key) continue;
    const elapsed = now.getTime() - slot.at.getTime();
    if (elapsed < 0 || elapsed > REMINDER_GRACE_MS) continue;
    due.push({ item, slot });
  }
  return due;
}

/** Local slot label, e.g. "Sat, Dec 20, 2026 at 08:00". */
export function formatReminderSlot(slot: ReminderSlot): string {
  const weekday = slot.at.toLocaleDateString('en-US', { weekday: 'short' });
  const date = slot.at.toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' });
  return `${weekday}, ${date} at ${slot.time}`;
}

export function reminderTitle(item: WatchItem): string {
  return `Reminder: ${item.symbol}`;
}

/** Short reminder text: status, levels and the note (or the next trigger / thesis). */
export function reminderMessage(item: WatchItem): string {
  const parts: string[] = [];
  const first: string[] = [item.status, item.bias];
  if (item.catalyst !== 'None') first.push(item.catalyst);
  parts.push(first.join(' · '));

  const levels: string[] = [];
  if (item.entry.trim()) levels.push(`Entry ${item.entry.trim()}`);
  if (item.stop.trim()) levels.push(`Stop ${item.stop.trim()}`);
  if (item.target.trim()) levels.push(`Target ${item.target.trim()}`);
  if (levels.length) parts.push(levels.join(' · '));

  const note = item.reminderNote.trim();
  if (note) {
    parts.push(note);
  } else {
    const trigger = item.triggers.find((entry) => !entry.d) ?? item.triggers[0];
    if (trigger) parts.push(`Waiting for: ${trigger.t}`);
    else if (item.thesis.trim()) {
      const thesis = item.thesis.trim();
      parts.push(thesis.length > 160 ? `${thesis.slice(0, 157)}...` : thesis);
    }
  }
  return parts.join('\n');
}
