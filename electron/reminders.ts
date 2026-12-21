/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { Notification } from 'electron';
import {
  dueReminders,
  formatReminderSlot,
  reminderMessage,
  reminderTitle,
  REMINDER_TICK_MS,
  type ReminderFiredEvent,
} from '../shared/reminders';
import type { WatchItem } from '../shared/watchlist';

/** The part of JournalStore the reminder clock needs. */
export interface ReminderStore {
  readonly watchlist: WatchItem[];
  saveWatchlist(items: WatchItem[]): WatchItem[];
}

export interface ReminderServiceOptions {
  store: ReminderStore;
  now?: () => Date;
  /** Called for every reminder that fired (the renderer shows its popup). */
  onFired?: (event: ReminderFiredEvent) => void;
  /** Called when the user clicks a reminder notification. */
  onOpen?: () => void;
  /** Called when a notification is shown so the renderer can play the app sound. */
  onSound?: () => void;
  /** Test seam: replaces the Electron notification call. */
  showSystem?: (title: string, body: string, onClick: () => void) => boolean;
}

/**
 * Watchlist reminder clock for the Electron main process. It runs for as long
 * as the app is alive (including while the window sits in the tray), saves
 * reminderFiredFor before anything is shown, and raises a native notification
 * so the alert arrives even when the window is hidden.
 */
export class ReminderService {
  private timer: NodeJS.Timeout | null = null;
  /**
   * Strong references to notifications that were shown and not closed yet.
   * Without them a Notification can be garbage-collected before Windows
   * displays it, and the toast silently never appears.
   */
  private readonly liveNotifications = new Set<Notification>();

  constructor(private readonly options: ReminderServiceOptions) {}

  start(): void {
    if (this.timer) return;
    this.timer = setInterval(() => this.checkNow(), REMINDER_TICK_MS);
    this.checkNow();
  }

  stop(): void {
    if (this.timer) clearInterval(this.timer);
    this.timer = null;
  }

  private now(): Date {
    return this.options.now ? this.options.now() : new Date();
  }

  private show(title: string, body: string, onClick: () => void = () => undefined): boolean {
    if (this.options.showSystem) return this.options.showSystem(title, body, onClick);
    try {
      if (!Notification.isSupported()) return false;
      // `silent` keeps Windows from adding its own chime: the renderer plays
      // the app's notification sound for every alert.
      const notification = new Notification({ title, body, silent: true });
      this.liveNotifications.add(notification);
      const release = () => {
        this.liveNotifications.delete(notification);
      };
      // A toast that is never dismissed must not stay referenced forever.
      const keepAlive = setTimeout(release, 60_000);
      keepAlive.unref?.();
      notification.on('show', () => {
        console.log(`[vault-trade] notification shown: ${title}`);
      });
      notification.on('failed', (_event, error) => {
        console.error('[vault-trade] notification failed:', error);
        clearTimeout(keepAlive);
        release();
      });
      notification.on('click', () => {
        clearTimeout(keepAlive);
        release();
        onClick();
      });
      notification.on('close', () => {
        clearTimeout(keepAlive);
        release();
      });
      notification.show();
      this.options.onSound?.();
      return true;
    } catch (error) {
      console.error('[vault-trade] reminder notification failed:', error);
      return false;
    }
  }

  /** Checks the clock once and returns the reminders that fired in this tick. */
  checkNow(): ReminderFiredEvent[] {
    const items = this.options.store.watchlist;
    const due = dueReminders(items, this.now());
    if (!due.length) return [];
    const firedFor = new Map(due.map(({ item, slot }) => [item.id, slot.key]));
    const next = items.map((item) =>
      firedFor.has(item.id) ? { ...item, reminderFiredFor: firedFor.get(item.id) ?? '' } : item,
    );
    let saved: WatchItem[];
    try {
      saved = this.options.store.saveWatchlist(next);
    } catch (error) {
      // The next tick retries; nothing is claimed as sent.
      console.error('[vault-trade] reminder state could not be saved:', error);
      return [];
    }
    const freshById = new Map(saved.map((item) => [item.id, item]));
    const events: ReminderFiredEvent[] = [];
    for (const { item, slot } of due) {
      const fresh = freshById.get(item.id) ?? item;
      const event: ReminderFiredEvent = {
        id: `${item.id}|${slot.key}`,
        itemId: item.id,
        symbol: item.symbol,
        title: reminderTitle(fresh),
        body: reminderMessage(fresh),
        slotKey: slot.key,
        slotLabel: formatReminderSlot(slot),
        slotAt: slot.at.toISOString(),
        items: saved,
      };
      this.show(event.title, event.body, () => this.options.onOpen?.());
      events.push(event);
      this.options.onFired?.(event);
    }
    return events;
  }

  /** Sends a test notification through the same channel as real reminders. */
  test(): { ok: boolean; error?: string } {
    try {
      const shown = this.show(
        'Vault Trade test reminder',
        'Watchlist alerts are working. A real reminder shows the stock, levels and your note.',
        () => this.options.onOpen?.(),
      );
      if (shown) return { ok: true };
      return { ok: false, error: 'Windows notifications are not available on this machine.' };
    } catch (error) {
      return { ok: false, error: error instanceof Error ? error.message : String(error) };
    }
  }

  /** Shows a native sync approval request (the window is focused by the caller). */
  announceSyncRequest(title: string, body: string): boolean {
    return this.show(title, body, () => this.options.onOpen?.());
  }
}
