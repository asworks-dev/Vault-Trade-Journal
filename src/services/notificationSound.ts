/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */

/**
 * Plays the bundled notification sound (`public/sounds/notification.mp3`,
 * copied to `dist/sounds/notification.mp3`). One Audio element is reused so a
 * second alert restarts the clip instead of layering two copies over each other.
 */
let sound: HTMLAudioElement | null = null;

export function playNotificationSound(): void {
  if (typeof Audio === 'undefined') return;
  try {
    if (!sound) {
      sound = new Audio(new URL('./sounds/notification.mp3', document.baseURI).href);
      sound.preload = 'auto';
      sound.volume = 1;
    }
    sound.currentTime = 0;
    void sound.play().catch(() => {
      /* Autoplay blocked or audio unavailable: the notification still shows. */
    });
  } catch {
    /* Audio is best-effort; it must never break a notification. */
  }
}
