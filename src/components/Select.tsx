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
  type PointerEvent as ReactPointerEvent,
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
  /** Hides the value text and shows only the chevron, for a compact icon trigger. */
  iconOnly?: boolean;
  /** Enables hold-to-select removal inside the menu plus a Remove button. */
  onRemove?: (values: T[]) => void | Promise<void>;
  /** Quiet hint at the bottom of the menu when onRemove is set. */
  removeHint?: string;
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

/** Time a pointer must stay down on an option before removal mode starts. */
const HOLD_MS = 450;

/**
 * Styled dropdown that replaces the native select: one trigger, a floating
 * listbox with a check on the current value, and full keyboard control
 * (Arrow keys, Home/End, Enter/Space, Escape). The menu renders in a portal
 * with fixed placement, so it is never clipped by a card or scrolled table.
 *
 * With `onRemove`, holding an option (or pressing Delete on it) switches the
 * menu into selection mode: options get checkboxes, clicks toggle them, and
 * Remove deletes every checked value in one step.
 */
export function Select<T extends string>({
  value,
  options,
  onChange,
  ariaLabel,
  placeholder,
  iconOnly = false,
  onRemove,
  removeHint,
  className,
  size = 'sm',
  disabled = false,
  title,
}: SelectProps<T>) {
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const [placement, setPlacement] = useState<MenuPlacement | null>(null);
  const [selecting, setSelecting] = useState(false);
  const [checked, setChecked] = useState<Set<T>>(() => new Set<T>());
  const [removing, setRemoving] = useState(false);
  const buttonRef = useRef<HTMLButtonElement>(null);
  const menuRef = useRef<HTMLDivElement>(null);
  const pressTimer = useRef<number | null>(null);
  const suppressClick = useRef(false);
  const listId = useId();
  const selected = options.find((option) => option.value === value);
  const selectedIndex = selected ? options.indexOf(selected) : 0;

  const place = useCallback(() => {
    const el = buttonRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    const menuHeight = Math.min(options.length, 9) * 34 + 12 + (onRemove ? 34 : 0);
    const spaceBelow = window.innerHeight - rect.bottom;
    const up = spaceBelow < menuHeight + 12 && rect.top > menuHeight + 12;
    const width = Math.max(rect.width, 148);
    const left = Math.max(8, Math.min(rect.left, window.innerWidth - width - 8));
    setPlacement({ left, top: up ? rect.top - 6 : rect.bottom + 6, width, up });
  }, [options.length, onRemove]);

  const closeMenu = useCallback(() => {
    setOpen(false);
    setSelecting(false);
    setChecked(new Set<T>());
  }, []);

  const clearPress = useCallback(() => {
    if (pressTimer.current !== null) {
      window.clearTimeout(pressTimer.current);
      pressTimer.current = null;
    }
  }, []);

  const openMenu = () => {
    if (disabled) return;
    setActive(selectedIndex);
    setSelecting(false);
    setChecked(new Set<T>());
    suppressClick.current = false;
    place();
    setOpen(true);
  };

  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => {
      const target = event.target as Node;
      if (buttonRef.current?.contains(target) || menuRef.current?.contains(target)) return;
      closeMenu();
    };
    // Scrolling the page moves the trigger away, so the menu closes; scrolling
    // inside the menu itself (long lists, keyboard navigation) keeps it open.
    const onScroll = (event: Event) => {
      if (event.target instanceof Node && menuRef.current?.contains(event.target)) return;
      closeMenu();
    };
    const onResize = () => closeMenu();
    document.addEventListener('mousedown', onDown);
    window.addEventListener('scroll', onScroll, true);
    window.addEventListener('resize', onResize);
    return () => {
      document.removeEventListener('mousedown', onDown);
      window.removeEventListener('scroll', onScroll, true);
      window.removeEventListener('resize', onResize);
    };
  }, [open, closeMenu]);

  useEffect(() => clearPress, [clearPress]);

  // Keep the highlighted option inside the visible part of long menus.
  useEffect(() => {
    if (!open) return;
    const el = menuRef.current?.querySelector<HTMLElement>(`[data-index="${active}"]`);
    el?.scrollIntoView({ block: 'nearest' });
  }, [open, active]);

  const choose = (next: T) => {
    if (next !== value) onChange(next);
    closeMenu();
    buttonRef.current?.focus();
  };

  const toggleChecked = (target: T) => {
    setChecked((previous) => {
      const next = new Set(previous);
      if (next.has(target)) next.delete(target);
      else next.add(target);
      return next;
    });
  };

  const cancelSelection = () => {
    setSelecting(false);
    setChecked(new Set<T>());
  };

  const confirmRemove = async () => {
    if (!onRemove || removing || !checked.size) return;
    const values = options.filter((option) => checked.has(option.value)).map((option) => option.value);
    if (!values.length) return;
    setRemoving(true);
    try {
      await onRemove(values);
      closeMenu();
      buttonRef.current?.focus();
    } finally {
      setRemoving(false);
    }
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
        if (!option) break;
        if (selecting) toggleChecked(option.value);
        else choose(option.value);
        break;
      }
      case 'Delete':
      case 'Backspace': {
        if (!onRemove) break;
        event.preventDefault();
        if (selecting) {
          void confirmRemove();
        } else {
          const option = options[active];
          if (!option) break;
          setSelecting(true);
          setChecked(new Set<T>([option.value]));
        }
        break;
      }
      case 'Escape':
        event.preventDefault();
        event.stopPropagation();
        if (selecting) cancelSelection();
        else closeMenu();
        break;
      case 'Tab':
        closeMenu();
        break;
      default:
        break;
    }
  };

  const startPress = (option: SelectOption<T>, event: ReactPointerEvent<HTMLButtonElement>) => {
    if (!onRemove || selecting) return;
    if (event.pointerType === 'mouse' && event.button !== 0) return;
    suppressClick.current = false;
    clearPress();
    // A held pointer asks to manage the list; it must not also pick the symbol.
    pressTimer.current = window.setTimeout(() => {
      pressTimer.current = null;
      suppressClick.current = true;
      setSelecting(true);
      setActive(options.indexOf(option));
      setChecked(new Set<T>([option.value]));
    }, HOLD_MS);
  };

  const onOptionClick = (option: SelectOption<T>) => {
    if (suppressClick.current) {
      suppressClick.current = false;
      return;
    }
    if (selecting) toggleChecked(option.value);
    else choose(option.value);
  };

  return (
    <>
      <button
        ref={buttonRef}
        type="button"
        className={`vt-select is-${size}${open ? ' is-open' : ''}${disabled ? ' is-disabled' : ''}${
          iconOnly ? ' is-icon' : ''
        }${className ? ` ${className}` : ''}`}
        role="combobox"
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={open ? listId : undefined}
        aria-activedescendant={open ? `${listId}-${active}` : undefined}
        aria-label={ariaLabel}
        title={title}
        disabled={disabled}
        onClick={() => (open ? closeMenu() : openMenu())}
        onKeyDown={onKeyDown}
      >
        {iconOnly ? null : (
          <span className={`vt-select-value${selected ? '' : ' is-placeholder'}`}>
            {selected?.label ?? placeholder ?? ''}
          </span>
        )}
        <ChevronDown size={13} className="vt-select-chevron" aria-hidden="true" />
      </button>

      {open && placement
        ? createPortal(
            <div
              ref={menuRef}
              id={listId}
              className={`vt-menu${selecting ? ' is-selecting' : ''}`}
              role="listbox"
              aria-label={ariaLabel}
              aria-multiselectable={onRemove ? selecting : undefined}
              style={{
                left: placement.left,
                top: placement.top,
                width: placement.width,
                transform: placement.up ? 'translateY(-100%)' : undefined,
              }}
            >
              {options.map((option, index) => {
                const isChecked = selecting && checked.has(option.value);
                const isCurrent = !selecting && option.value === value;
                return (
                  <button
                    key={option.value}
                    id={`${listId}-${index}`}
                    type="button"
                    role="option"
                    aria-selected={selecting ? isChecked : option.value === value}
                    data-index={index}
                    tabIndex={-1}
                    className={`vt-menu-option${index === active ? ' is-active' : ''}${
                      isCurrent ? ' is-selected' : ''
                    }${selecting ? ' is-selecting' : ''}${isChecked ? ' is-checked' : ''}`}
                    onMouseEnter={() => setActive(index)}
                    onMouseDown={(event) => event.preventDefault()}
                    onPointerDown={(event) => startPress(option, event)}
                    onPointerUp={clearPress}
                    onPointerLeave={clearPress}
                    onPointerCancel={clearPress}
                    onClick={() => onOptionClick(option)}
                  >
                    {selecting ? (
                      <span className={`vt-menu-check${isChecked ? ' is-checked' : ''}`} aria-hidden="true">
                        {isChecked ? <Check size={11} /> : null}
                      </span>
                    ) : null}
                    <span className="vt-menu-label">{option.label}</span>
                    {isCurrent ? <Check size={13} aria-hidden="true" /> : null}
                  </button>
                );
              })}

              {onRemove ? (
                selecting ? (
                  <div className="vt-menu-manage">
                    <span className="vt-menu-manage-head">Select symbols to remove</span>
                    <div className="vt-menu-manage-actions">
                      <button
                        type="button"
                        className="vt-menu-link"
                        onMouseDown={(event) => event.preventDefault()}
                        onClick={cancelSelection}
                        disabled={removing}
                      >
                        Cancel
                      </button>
                      <button
                        type="button"
                        className="vt-menu-remove"
                        onMouseDown={(event) => event.preventDefault()}
                        onClick={() => void confirmRemove()}
                        disabled={!checked.size || removing}
                      >
                        {removing ? 'Removing…' : `Remove${checked.size ? ` ${checked.size}` : ''}`}
                      </button>
                    </div>
                  </div>
                ) : (
                  <div className="vt-menu-hint">{removeHint ?? 'Click and hold a symbol to remove it.'}</div>
                )
              ) : null}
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
