/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import {
  useCallback,
  useEffect,
  useId,
  useRef,
  useState,
  type KeyboardEvent as ReactKeyboardEvent,
} from 'react';
import { createPortal } from 'react-dom';
import { Check, ChevronDown } from 'lucide-react';

export interface SelectOption<T extends string> {
  value: T;
  label: string;
}

interface SelectProps<T extends string> {
  value: T;
  options: ReadonlyArray<SelectOption<T>>;
  onChange: (value: T) => void;
  ariaLabel?: string;
  /** Shown dimmed when the current value is not one of the options. */
  placeholder?: string;
  /** Extra class on the trigger button, e.g. `is-block` or a table width hook. */
  className?: string;
  /** `sm` is the compact table and filter size; `md` matches form inputs. */
  size?: 'sm' | 'md';
  disabled?: boolean;
  title?: string;
}

interface MenuPlacement {
  left: number;
  top: number;
  width: number;
  up: boolean;
}

/**
 * Styled dropdown that replaces the native select: one trigger, a floating
 * listbox with a check on the current value, and full keyboard control
 * (Arrow keys, Home/End, Enter/Space, Escape). The menu renders in a portal
 * with fixed placement, so it is never clipped by a card or scrolled table.
 */
export function Select<T extends string>({
  value,
  options,
  onChange,
  ariaLabel,
  placeholder,
  className,
  size = 'sm',
  disabled = false,
  title,
}: SelectProps<T>) {
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const [placement, setPlacement] = useState<MenuPlacement | null>(null);
  const buttonRef = useRef<HTMLButtonElement>(null);
  const menuRef = useRef<HTMLDivElement>(null);
  const listId = useId();
  const selected = options.find((option) => option.value === value);
  const selectedIndex = selected ? options.indexOf(selected) : 0;

  const place = useCallback(() => {
    const el = buttonRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    const menuHeight = Math.min(options.length, 9) * 34 + 12;
    const spaceBelow = window.innerHeight - rect.bottom;
    const up = spaceBelow < menuHeight + 12 && rect.top > menuHeight + 12;
    const width = Math.max(rect.width, 148);
    const left = Math.max(8, Math.min(rect.left, window.innerWidth - width - 8));
    setPlacement({ left, top: up ? rect.top - 6 : rect.bottom + 6, width, up });
  }, [options.length]);

  const openMenu = () => {
    if (disabled) return;
    setActive(selectedIndex);
    place();
    setOpen(true);
  };

  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => {
      const target = event.target as Node;
      if (buttonRef.current?.contains(target) || menuRef.current?.contains(target)) return;
      setOpen(false);
    };
    const close = () => setOpen(false);
    document.addEventListener('mousedown', onDown);
    window.addEventListener('scroll', close, true);
    window.addEventListener('resize', close);
    return () => {
      document.removeEventListener('mousedown', onDown);
      window.removeEventListener('scroll', close, true);
      window.removeEventListener('resize', close);
    };
  }, [open]);

  // Keep the highlighted option inside the visible part of long menus.
  useEffect(() => {
    if (!open) return;
    const el = menuRef.current?.querySelector<HTMLElement>(`[data-index="${active}"]`);
    el?.scrollIntoView({ block: 'nearest' });
  }, [open, active]);

  const choose = (next: T) => {
    if (next !== value) onChange(next);
    setOpen(false);
    buttonRef.current?.focus();
  };

  const onKeyDown = (event: ReactKeyboardEvent<HTMLButtonElement>) => {
    if (disabled) return;
    if (!open) {
      if (event.key === 'ArrowDown' || event.key === 'ArrowUp' || event.key === 'Enter' || event.key === ' ') {
        event.preventDefault();
        openMenu();
      }
      return;
    }
    switch (event.key) {
      case 'ArrowDown':
        event.preventDefault();
        setActive((index) => Math.min(options.length - 1, index + 1));
        break;
      case 'ArrowUp':
        event.preventDefault();
        setActive((index) => Math.max(0, index - 1));
        break;
      case 'Home':
        event.preventDefault();
        setActive(0);
        break;
      case 'End':
        event.preventDefault();
        setActive(options.length - 1);
        break;
      case 'Enter':
      case ' ': {
        event.preventDefault();
        const option = options[active];
        if (option) choose(option.value);
        break;
      }
      case 'Escape':
        event.preventDefault();
        event.stopPropagation();
        setOpen(false);
        break;
      case 'Tab':
        setOpen(false);
        break;
      default:
        break;
    }
  };

  return (
    <>
      <button
        ref={buttonRef}
        type="button"
        className={`vt-select is-${size}${open ? ' is-open' : ''}${disabled ? ' is-disabled' : ''}${
          className ? ` ${className}` : ''
        }`}
        role="combobox"
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={open ? listId : undefined}
        aria-activedescendant={open ? `${listId}-${active}` : undefined}
        aria-label={ariaLabel}
        title={title}
        disabled={disabled}
        onClick={() => (open ? setOpen(false) : openMenu())}
        onKeyDown={onKeyDown}
      >
        <span className={`vt-select-value${selected ? '' : ' is-placeholder'}`}>
          {selected?.label ?? placeholder ?? ''}
        </span>
        <ChevronDown size={13} className="vt-select-chevron" aria-hidden="true" />
      </button>

      {open && placement
        ? createPortal(
            <div
              ref={menuRef}
              id={listId}
              className="vt-menu"
              role="listbox"
              aria-label={ariaLabel}
              style={{
                left: placement.left,
                top: placement.top,
                width: placement.width,
                transform: placement.up ? 'translateY(-100%)' : undefined,
              }}
            >
              {options.map((option, index) => (
                <button
                  key={option.value}
                  id={`${listId}-${index}`}
                  type="button"
                  role="option"
                  aria-selected={option.value === value}
                  data-index={index}
                  tabIndex={-1}
                  className={`vt-menu-option${index === active ? ' is-active' : ''}${
                    option.value === value ? ' is-selected' : ''
                  }`}
                  onMouseEnter={() => setActive(index)}
                  onMouseDown={(event) => event.preventDefault()}
                  onClick={() => choose(option.value)}
                >
                  <span>{option.label}</span>
                  {option.value === value ? <Check size={13} aria-hidden="true" /> : null}
                </button>
              ))}
            </div>,
            document.body,
          )
        : null}
    </>
  );
}

/** Turns a tuple of labels into Select options whose value is the label itself. */
export function optionsFrom<T extends string>(values: readonly T[]): Array<SelectOption<T>> {
  return values.map((value) => ({ value, label: value }));
}
