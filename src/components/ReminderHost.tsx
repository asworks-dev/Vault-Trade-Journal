/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { BellRing } from 'lucide-react';
import { Modal } from './Overlay';
import {
  dueReminders,
  formatReminderSlot,
  reminderMessage,
  reminderTitle,
  REMINDER_TICK_MS,
  type ReminderSlot,
} from '../services/reminders';
import { useVault } from '../store';

interface ShownReminder {
  id: string;
  symbol: string;
  title: string;
  body: string;
  slot: ReminderSlot;
}

/**
 * Watches the watchlist while the app is open and pops up a reminder at the
 * stock's local date + time. The slot is stored on the item as fired so it
 * never repeats, even after a reload.
 */
export function ReminderHost() {
  const { watchlist, actions } = useVault();
  const [shown, setShown] = useState<ShownReminder[]>([]);
  const watchlistRef = useRef(watchlist);
  watchlistRef.current = watchlist;
  const busyRef = useRef(false);
  const claimedRef = useRef(new Set<string>());

  const check = useCallback(async () => {
    if (busyRef.current) return;
    const now = new Date();
    const items = watchlistRef.current;
    const due = dueReminders(items, now).filter(
      ({ item, slot }) => !claimedRef.current.has(`${item.id}|${slot.key}`),
    );
    if (!due.length) return;
    busyRef.current = true;
    try {
      for (const { item, slot } of due) claimedRef.current.add(`${item.id}|${slot.key}`);
      const firedFor = new Map(due.map(({ item, slot }) => [item.id, slot.key]));
      const next = items.map((item) =>
        firedFor.has(item.id) ? { ...item, reminderFiredFor: firedFor.get(item.id) ?? '' } : item,
      );
      const saved = await actions.saveWatchlist(next);
      if (!saved) {
        // The store already reported the save error; allow the next tick to retry.
        for (const { item, slot } of due) claimedRef.current.delete(`${item.id}|${slot.key}`);
        return;
      }
      const fresh: ShownReminder[] = due.map(({ item, slot }) => {
        const title = reminderTitle(item);
        const body = reminderMessage(item);
        if (typeof Notification !== 'undefined' && Notification.permission === 'granted') {
          try {
            new Notification(title, { body });
          } catch {
            /* The in-app reminder still shows. */
          }
        }
        return {
          id: `${item.id}|${slot.key}`,
          symbol: item.symbol,
          title,
          body,
          slot,
        };
      });
      setShown((current) => [...current, ...fresh]);
    } finally {
      busyRef.current = false;
    }
  }, [actions]);

  useEffect(() => {
    void check();
    const timer = window.setInterval(() => void check(), REMINDER_TICK_MS);
    const onFocus = () => void check();
    window.addEventListener('focus', onFocus);
    document.addEventListener('visibilitychange', onFocus);
    return () => {
      window.clearInterval(timer);
      window.removeEventListener('focus', onFocus);
      document.removeEventListener('visibilitychange', onFocus);
    };
  }, [check]);

  if (!shown.length) return null;

  return (
    <Modal
      title={shown.length === 1 ? shown[0].title : `Reminders (${shown.length})`}
      subtitle="You asked Vault Trade to remind you."
      onClose={() => setShown([])}
      footer={
        <button type="button" className="btn btn-primary" onClick={() => setShown([])}>
          Got it
        </button>
      }
    >
      <ul className="reminder-list">
        {shown.map((entry) => (
          <li key={entry.id} className="reminder-item">
            <div className="reminder-item-head">
              <span className="reminder-bell" aria-hidden="true">
                <BellRing size={14} />
              </span>
              <strong className="mono">{entry.symbol}</strong>
              <span className="reminder-time">{formatReminderSlot(entry.slot)}</span>
            </div>
            <p className="reminder-body">{entry.body}</p>
          </li>
        ))}
      </ul>
    </Modal>
  );
}
