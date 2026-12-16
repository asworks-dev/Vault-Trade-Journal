/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useVault } from '../store';
import { adaptiveMoney, relativeTime } from '../services/format';
import { aggregate } from '../services/metrics';

export function StatusBar() {
  const { journal, settings, mode } = useVault();
  const stats = aggregate(journal.trades);
  const tone = stats.net > 0.004 ? 'is-positive' : stats.net < -0.004 ? 'is-negative' : 'is-neutral';

  return (
    <footer className="status-bar">
      <div className="status-group">
        <span className="status-item">
          <span className="status-dot is-ok" />
          Trading Journal
          <span className="status-muted">
            {stats.count} trade{stats.count === 1 ? '' : 's'}
          </span>
        </span>
        <span className="status-divider" />
        <span className="status-item">
          Net <strong className={tone}>{adaptiveMoney(stats.net)}</strong>
          <span className="status-muted">· {settings.currency}</span>
        </span>
      </div>

      <div className="status-group">
        <span className="status-item status-muted">journal.json saved {relativeTime(journal.updatedAt)}</span>
        <span className="status-divider" />
        <span className="status-item">{mode === 'preview' ? 'Preview build' : 'Local vault'}</span>
        <span className="status-divider" />
        <span className="maker-mark" title="Vault Trade — created by AS Works">
          Made by AS Works
        </span>
      </div>
    </footer>
  );
}
