/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
/*
 * Watchlist reminders. A reminder is a local date + time on the device where
 * it fires. The Electron main process checks the clock (so reminders fire even
 * when the window is closed to the tray) and the browser preview checks it
 * while the tab is open. NOTE (mobile): the mobile app schedules the same
 * watchlist fields as device notifications; see docs/reminders.md.
 */
import type { WatchItem } from './watchlist';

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

/** What the main process sends the window after a reminder fired. */
export interface ReminderFiredEvent {
  /** `<itemId>|<slotKey>`; the same slot never fires twice. */
  id: string;
  itemId: string;
  symbol: string;
  title: string;
  body: string;
  slotKey: string;
  slotLabel: string;
  /** ISO time the reminder was due. */
  slotAt: string;
  /** The saved watchlist after reminderFiredFor was written. */
  items: WatchItem[];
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

function reminderFieldsDiffer(a: WatchItem, b: WatchItem): boolean {
  return (
    a.reminderOn !== b.reminderOn ||
    a.reminderDate !== b.reminderDate ||
    a.reminderTime !== b.reminderTime ||
    a.reminderNote !== b.reminderNote ||
    a.reminderFiredFor !== b.reminderFiredFor
  );
}

/** Reminder is switched on, valid, and has not fired for its slot yet. */
export function reminderIsPending(item: WatchItem): boolean {
  if (!item.reminderOn) return false;
  const slot = parseReminderSlot(item.reminderDate, item.reminderTime);
  return Boolean(slot) && item.reminderFiredFor !== slot!.key;
}

/**
 * Merges the reminder fields of two copies of the same watchlist stock (for
 * sync and backup imports, which otherwise keep the local copy). The result
 * does not depend on which side is local, so both devices converge:
 * - a pending reminder beats no pending reminder;
 * - two pending reminders keep the earlier slot (ties: the one that fired);
 * - with neither pending, a slot that already fired beats no history.
 * Every other field of `local` is kept untouched.
 */
export function mergeReminderFields(local: WatchItem, incoming: WatchItem): WatchItem {
  if (!reminderFieldsDiffer(local, incoming)) return local;
  const localPending = reminderIsPending(local);
  const incomingPending = reminderIsPending(incoming);
  let takeIncoming = false;
  if (localPending && incomingPending) {
    const localKey = parseReminderSlot(local.reminderDate, local.reminderTime)!.key;
    const incomingKey = parseReminderSlot(incoming.reminderDate, incoming.reminderTime)!.key;
    if (incomingKey < localKey) takeIncoming = true;
    else if (incomingKey === localKey && incoming.reminderFiredFor > local.reminderFiredFor) takeIncoming = true;
  } else if (incomingPending) {
    takeIncoming = true;
  } else if (!localPending) {
    if (incoming.reminderFiredFor > local.reminderFiredFor) takeIncoming = true;
  }
  if (!takeIncoming) return local;
  return {
    ...local,
    reminderOn: incoming.reminderOn,
    reminderDate: incoming.reminderDate,
    reminderTime: incoming.reminderTime,
    reminderNote: incoming.reminderNote,
    reminderFiredFor: incoming.reminderFiredFor,
  };
}
