/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { AlertTriangle, CheckCircle2, Info } from 'lucide-react';
import { useVault } from '../store';

export function ToastHost() {
  const { toast } = useVault();
  if (!toast) return null;
  const Icon = toast.tone === 'success' ? CheckCircle2 : toast.tone === 'error' ? AlertTriangle : Info;
  return (
    <div className={`toast toast-${toast.tone}`} role="status" aria-live="polite">
      <Icon size={15} />
      <span>{toast.message}</span>
    </div>
  );
}
