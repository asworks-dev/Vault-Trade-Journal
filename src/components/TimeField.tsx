/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useEffect, useRef, useState } from 'react';
import { Check, ChevronDown, Clock3, Eraser } from 'lucide-react';

const ITEM_HEIGHT = 32;
const HOURS = Array.from({ length: 24 }, (_, index) => String(index).padStart(2, '0'));
const MINUTES = Array.from({ length: 60 }, (_, index) => String(index).padStart(2, '0'));

function nowValue(): string {
  const now = new Date();
  return `${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
}

function scrollToIndex(element: HTMLDivElement | null, index: number) {
  if (!element || index < 0) return;
  element.scrollTop = index * ITEM_HEIGHT;
}

interface TimeFieldProps {
  label: string;
  value: string;
  onChange: (value: string) => void;
}

/**
 * A scroll-wheel time picker: two snapping columns, hours and minutes. Scrolling
 * a column settles on the row in the centre band and writes the new time.
 */
export function TimeField({ label, value, onChange }: TimeFieldProps) {
  const [open, setOpen] = useState(false);
  const boxRef = useRef<HTMLDivElement>(null);
  const hourRef = useRef<HTMLDivElement>(null);
  const minuteRef = useRef<HTMLDivElement>(null);
  const settleTimer = useRef<number | undefined>(undefined);
  const releaseTimer = useRef<number | undefined>(undefined);
  const ignoreScroll = useRef(false);
  const [hour, minute] = value ? value.split(':') : ['', ''];
  const currentHour = hour || '09';
  const currentMinute = minute || '30';

  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => {
      if (boxRef.current && !boxRef.current.contains(event.target as Node)) setOpen(false);
    };
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setOpen(false);
    };
    document.addEventListener('mousedown', onDown);
    document.addEventListener('keydown', onKey);
    return () => {
      document.removeEventListener('mousedown', onDown);
      document.removeEventListener('keydown', onKey);
    };
  }, [open]);

  // The wheel is centred when the picker opens, not after every scroll tick.
  const latestValue = useRef({ hour: currentHour, minute: currentMinute });
  latestValue.current = { hour: currentHour, minute: currentMinute };

  useEffect(() => {
    if (!open) return;
    ignoreScroll.current = true;
    const frame = requestAnimationFrame(() => {
      const opening = latestValue.current;
      scrollToIndex(hourRef.current, HOURS.indexOf(opening.hour));
      scrollToIndex(minuteRef.current, MINUTES.indexOf(opening.minute));
      releaseTimer.current = window.setTimeout(() => {
        ignoreScroll.current = false;
      }, 180);
    });
    return () => {
      cancelAnimationFrame(frame);
      window.clearTimeout(settleTimer.current);
      window.clearTimeout(releaseTimer.current);
    };
  }, [open]);

  // Pending scroll timers must not fire after the drawer closes.
  useEffect(() => () => {
    window.clearTimeout(settleTimer.current);
    window.clearTimeout(releaseTimer.current);
  }, []);

  const onWheelScroll = (kind: 'hour' | 'minute') => {
    if (ignoreScroll.current) return;
    const element = kind === 'hour' ? hourRef.current : minuteRef.current;
    if (!element) return;
    const list = kind === 'hour' ? HOURS : MINUTES;
    window.clearTimeout(settleTimer.current);
    settleTimer.current = window.setTimeout(() => {
      const index = Math.max(
        0,
        Math.min(list.length - 1, Math.round(element.scrollTop / ITEM_HEIGHT)),
      );
      if (kind === 'hour') onChange(`${list[index]}:${currentMinute}`);
      else onChange(`${currentHour}:${list[index]}`);
    }, 80);
  };

  const choose = (kind: 'hour' | 'minute', entry: string) => {
    const element = kind === 'hour' ? hourRef.current : minuteRef.current;
    const list = kind === 'hour' ? HOURS : MINUTES;
    const index = list.indexOf(entry);
    ignoreScroll.current = true;
    element?.scrollTo({ top: index * ITEM_HEIGHT, behavior: 'smooth' });
    window.clearTimeout(releaseTimer.current);
    releaseTimer.current = window.setTimeout(() => {
      ignoreScroll.current = false;
    }, 220);
    onChange(kind === 'hour' ? `${entry}:${currentMinute}` : `${currentHour}:${entry}`);
  };

  return (
    <div className="time-field" ref={boxRef}>
      <span className="field-label">{label}</span>
      <button
        type="button"
        className={`time-trigger${value ? ' has-value' : ''}${open ? ' is-open' : ''}`}
        onClick={() => setOpen((current) => !current)}
        aria-haspopup="dialog"
        aria-expanded={open}
      >
        <Clock3 size={14} />
        <span className="time-trigger-value">{value || 'Set time'}</span>
        <ChevronDown size={12} className={`time-chevron${open ? ' is-open' : ''}`} />
      </button>

      {open ? (
        <div className="time-pop" role="dialog" aria-label={label}>
          <div className="time-pop-head">
            <span>{label}</span>
            <strong className="time-pop-display">
              {currentHour}
              <em>:</em>
              {currentMinute}
            </strong>
          </div>

          <div className="time-pop-body">
            <div className="time-col">
              <span className="time-col-label">Hour</span>
              <div className="time-wheel-shell">
                <span className="time-wheel-band" aria-hidden="true" />
                <div
                  className="time-wheel"
                  ref={hourRef}
                  role="listbox"
                  aria-label="Hour"
                  onScroll={() => onWheelScroll('hour')}
                >
                  {HOURS.map((entry) => (
                    <button
                      key={entry}
                      type="button"
                      role="option"
                      aria-selected={entry === currentHour}
                      className={`time-option${entry === currentHour ? ' is-active' : ''}`}
                      onClick={() => choose('hour', entry)}
                    >
                      {entry}
                    </button>
                  ))}
                </div>
              </div>
            </div>

            <div className="time-col">
              <span className="time-col-label">Minute</span>
              <div className="time-wheel-shell">
                <span className="time-wheel-band" aria-hidden="true" />
                <div
                  className="time-wheel"
                  ref={minuteRef}
                  role="listbox"
                  aria-label="Minute"
                  onScroll={() => onWheelScroll('minute')}
                >
                  {MINUTES.map((entry) => (
                    <button
                      key={entry}
                      type="button"
                      role="option"
                      aria-selected={entry === currentMinute}
                      className={`time-option${entry === currentMinute ? ' is-active' : ''}`}
                      onClick={() => choose('minute', entry)}
                    >
                      {entry}
                    </button>
                  ))}
                </div>
              </div>
            </div>
          </div>

          <div className="time-pop-foot">
            <button
              type="button"
              className="time-action"
              onClick={() => {
                onChange('');
                setOpen(false);
              }}
              disabled={!value}
            >
              <Eraser size={12} />
              Clear
            </button>
            <button
              type="button"
              className="time-action"
              onClick={() => {
                onChange(nowValue());
                setOpen(false);
              }}
            >
              <Clock3 size={12} />
              Now
            </button>
            <button
              type="button"
              className="time-action is-primary"
              onClick={() => {
                if (!value) onChange(`${currentHour}:${currentMinute}`);
                setOpen(false);
              }}
            >
              <Check size={12} />
              Done
            </button>
          </div>
        </div>
      ) : null}
    </div>
  );
}
