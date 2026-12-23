// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
//
// Mobile viewport end-to-end check of the Flutter web preview.
//
// Serves build/web on 127.0.0.1, drives it with the agent-browser CLI at a
// 390x844 phone viewport, records a trade through the ticket, seeds the demo
// vault for the populated views, walks every redesigned page (Journal,
// Playbook sheet + ledger + editor, Analysis lenses, Consistency year/month,
// Watchlist filter sheet + stock detail + editor, Settings + licence sheet,
// Sync LAN + QR), checks the page text and the JavaScript error log, and
// saves screenshots to build/preview-shots.
//
// Usage: node tools/verify-preview.mjs
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { startStaticServer } from './serve-web.mjs';
import { seedScript } from './seed-demo.mjs';

const SESSION = 'vtpreview-check';
const ROOT = process.cwd();
const WEB_ROOT = path.join(ROOT, 'build', 'web');
const SHOTS = path.join(ROOT, 'build', 'preview-shots');
const VIEWPORT = { width: 390, height: 844 };

// Runs one agent-browser command without blocking the event loop, so the
// static server in this process can answer the browser's requests.
// Every argument is a single whitespace-free token. JavaScript reaches the
// page through eval --stdin, so long scripts never hit the Windows cmd.exe
// command-line length limit.
function ab(args, { allowFail = false, stdin = null } = {}) {
  for (const arg of args) {
    if (/\s/.test(arg)) throw new Error(`agent-browser argument must not contain whitespace: ${JSON.stringify(arg)}`);
  }
  return new Promise((resolve, reject) => {
    const child = process.platform === 'win32'
      ? spawn('cmd.exe', ['/d', '/s', '/c', ['agent-browser', '--session', SESSION, ...args].join(' ')], { cwd: ROOT, windowsHide: true })
      : spawn('agent-browser', ['--session', SESSION, ...args], { cwd: ROOT });
    let out = '';
    child.stdout.on('data', (chunk) => { out += chunk; });
    child.stderr.on('data', (chunk) => { out += chunk; });
    child.on('error', reject);
    child.on('close', (code) => {
      const text = out.trim();
      const failed = code !== 0 || /^✗/m.test(text);
      if (failed && !allowFail) {
        reject(new Error(`agent-browser ${args[0]} failed: ${text.slice(0, 600)}`));
      } else {
        resolve(text);
      }
    });
    if (stdin !== null) {
      child.stdin.write(stdin);
      child.stdin.end();
    }
  });
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function evalJs(js) {
  return (await ab(['eval', '--stdin'], { allowFail: true, stdin: js })).trim();
}

async function evalBool(js) {
  const raw = (await evalJs(js)).trim();
  // agent-browser eval prints the returned JSON value on its own line.
  const lines = raw.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
  return lines.some((line) => line === 'true');
}

/** True when the page text, its form values or any aria-label holds [text]. */
async function pageHas(text) {
  const needle = JSON.stringify(text);
  const script = `(() => {
    const labels = [...document.querySelectorAll('[aria-label]')].map((el) => el.getAttribute('aria-label') || '');
    const values = [...document.querySelectorAll('input, textarea')].map((el) => el.value || '');
    const all = [document.body ? document.body.innerText : '', labels.join('\\n'), values.join('\\n')].join('\\n');
    return all.includes(${needle});
  })()`;
  return evalBool(script);
}

async function waitFor(label, check, timeoutMs = 25000) {
  const started = Date.now();
  while (Date.now() - started < timeoutMs) {
    try {
      if (await check()) return;
    } catch {
      // The page may still be loading; try again.
    }
    await sleep(350);
  }
  throw new Error(`Timed out waiting for ${label}`);
}

function waitForText(text, timeoutMs) {
  return waitFor(`text "${text}"`, () => pageHas(text), timeoutMs);
}

async function snapshotLines() {
  return (await ab(['snapshot', '-i']))
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter(Boolean);
}

async function findButton(label, { exact = true, prefix = false } = {}) {
  const lines = await snapshotLines();
  for (const line of lines) {
    const match = /^-\s*button\s+"(.*?)"\s.*?\[ref=(e\d+)\]/.exec(line);
    if (!match) continue;
    const name = match[1];
    const ok = prefix ? name.startsWith(label) : exact ? name === label : name.includes(label);
    if (ok) return match[2];
  }
  throw new Error(`Button not found: ${label}\n${lines.slice(0, 30).join('\n')}`);
}

async function clickButton(label, options) {
  const ref = await findButton(label, options);
  const out = await ab(['click', `@${ref}`]);
  if (!out.includes('Done')) throw new Error(`Click did not complete for ${label}: ${out}`);
  return ref;
}

async function textboxRefs() {
  return (await snapshotLines())
    .map((line) => /^-\s*textbox\b.*?\[ref=(e\d+)\]/.exec(line))
    .filter(Boolean)
    .map((match) => match[1]);
}

async function fillRef(ref, value) {
  const out = await ab(['fill', `@${ref}`, value]);
  if (!out.includes('Done')) throw new Error(`Fill failed for ${ref}: ${out}`);
}

// Fills one Flutter web textbox by its stable accessibility ref and retries
// if the value did not reach the DOM.
async function fillStable(ref, value) {
  for (let attempt = 0; attempt < 4; attempt++) {
    await fillRef(ref, value);
    await sleep(450);
    const stuck = await evalBool(`(() => {
      const values = [...document.querySelectorAll('input, textarea')].map((el) => el.value || '');
      return values.includes(${JSON.stringify(value)});
    })()`);
    if (stuck) return;
    await sleep(300);
  }
  throw new Error(`Could not type ${value} into ticket field ${ref}`);
}

async function wheel(dy) {
  await ab(['mouse', 'move', '195', '430']);
  await ab(['mouse', 'wheel', String(dy)]);
  await sleep(650);
}

/** Scrolls down until [text] appears in the page semantics. */
async function scrollUntilText(text, { dy = 420, attempts = 18 } = {}) {
  for (let attempt = 0; attempt < attempts; attempt++) {
    if (await pageHas(text)) return;
    await wheel(dy);
  }
  if (await pageHas(text)) return;
  throw new Error(`Timed out scrolling to text "${text}"`);
}

/** Scrolls in one direction until [label] button shows up in the semantics tree. */
async function scrollToButton(label, options = {}, { dy = 360, attempts = 14 } = {}) {
  for (let attempt = 0; attempt < attempts; attempt++) {
    try {
      return await findButton(label, options);
    } catch (error) {
      if (!String(error.message).startsWith('Button not found')) throw error;
      await wheel(dy);
    }
  }
  return findButton(label, options);
}

async function shot(name) {
  fs.mkdirSync(SHOTS, { recursive: true });
  const rel = path.posix.join('build', 'preview-shots', name);
  await ab(['screenshot', rel]);
  return rel;
}

function assert(condition, message) {
  if (!condition) throw new Error(`Check failed: ${message}`);
  console.log(`  ok  ${message}`);
}

async function main() {
  if (!fs.existsSync(path.join(WEB_ROOT, 'index.html'))) {
    throw new Error('build/web is missing. Run "flutter build web" first.');
  }
  await ab(['close'], { allowFail: true });
  fs.rmSync(SHOTS, { recursive: true, force: true });
  const { server, url } = await startStaticServer(WEB_ROOT, 0);
  console.log(`serving ${WEB_ROOT} at ${url}`);
  const report = [];
  try {
    await ab(['set', 'viewport', String(VIEWPORT.width), String(VIEWPORT.height), '2']);
    const openOut = await ab(['open', url]);
    assert(openOut.includes('Vault Trade Journal'), 'page opens with the Vault Trade Journal title');
    await waitFor('flutter semantics tree', () => evalBool("document.querySelectorAll('flt-semantics').length > 10"), 30000);
    assert((await evalJs('document.title')).includes('Vault Trade Journal'), 'document title is "Vault Trade Journal"');

    // Start from a clean vault so the first-run state is real.
    await evalJs("localStorage.clear(); 'cleared'");
    await ab(['reload']);
    await waitForText('Your first trade starts here', 30000);
    assert((await pageHas('Journal')) && (await pageHas('Sync')) && (await pageHas('Settings')), 'journal top bar shows the page title, Sync and the Settings gear');
    assert((await pageHas('Win rate')) && (await pageHas('Factor')) && (await pageHas('Avg win')) && (await pageHas('Avg loss')), 'empty journal shows the hairline stat strip');
    assert((await pageHas('Log trade')) && (await pageHas('Tap + to log your first entry')), 'empty journal shows the first-run prompt and Log trade action');
    assert((await pageHas('Vault Trade Journal')) && (await pageHas('Load sample vault')), 'journal top bar carries the app name and the empty state offers Load sample vault');
    const navSnap = (await snapshotLines()).join('\n');
    assert(['Journal', 'Playbook', 'Analysis', 'Consistency', 'Watchlist'].every((tab) => navSnap.includes(`button "${tab}"`)), 'morph capsule exposes all five tabs');
    report.push(await shot('01-journal-empty.png'));

    // ---- Record a trade through the ticket ----
    await clickButton('Log new trade');
    await waitForText('New ticket', 10000);
    await waitForText('LIVE TICKET', 10000);
    await waitFor('ticket textboxes', async () => (await textboxRefs()).length >= 9);
    // Flutter web adds an extra active-editing textbox while a field has
    // focus, so index lookups shift after the first fill. Capture the stable
    // semantics refs once, in visual order: Symbol, Entry price, Stop loss,
    // Shares, Filled %, Exit price, Result amount, R:R, Notes.
    const boxes = await textboxRefs();
    await fillStable(boxes[0], 'AAPL');
    await fillStable(boxes[1], '185.40');
    await fillStable(boxes[2], '182.10');
    await fillStable(boxes[3], '20');
    await fillStable(boxes[5], '193.20');
    await sleep(900);
    const typed = await evalJs("JSON.stringify([...document.querySelectorAll('input, textarea')].map((el) => el.value || '').filter(Boolean))");
    assert(typed.includes('AAPL') && typed.includes('185.40') && typed.includes('182.10') && typed.includes('193.20') && typed.includes('20'), `ticket holds the typed values (${typed})`);
    report.push(await shot('02-ticket-filled.png'));
    await clickButton('Done');
    await waitForText('EXECUTION', 10000);
    const savedRaw = await evalJs(`(() => {
      const doc = JSON.parse(localStorage.getItem('vault.journal') || '{}');
      const t = (doc.trades || [])[0] || {};
      return JSON.stringify({ n: (doc.trades || []).length, symbol: t.symbol, result: t.result, shares: t.shares, exit: t.exitPrice });
    })()`);
    // eval prints the returned JSON string, so decode it twice.
    const saved = JSON.parse(JSON.parse(savedRaw));
    assert(saved.n === 1 && saved.symbol === 'AAPL' && saved.result === 156 && saved.shares === 20 && saved.exit === 193.2, `recorded trade is saved to localStorage (${JSON.stringify(saved)})`);
    assert((await pageHas('Ticket')) && (await pageHas('+$156.00')) && (await pageHas('LONG')) && (await pageHas('AAPL')), 'saved ticket opens its detail page with the net result');
    report.push(await shot('03-trade-detail-saved.png'));
    await clickButton('Back');
    await waitForText('+$156.00', 10000);
    await sleep(800);
    assert((await pageHas('December 2026 · 1 tr')) && (await pageHas('Win rate')), 'journal shows the saved trade in the month hero');
    report.push(await shot('04-journal-one-trade.png'));
    await sleep(600);

    // ---- The trade just added in Journal appears on the other tabs ----
    await clickButton('Analysis');
    await waitForText('+$156.00', 10000);
    assert((await pageHas('1 tr')) && (await pageHas('Scorecard')), 'trade added in Journal appears in Analysis (+$156.00, 1 trade)');
    await clickButton('Consistency');
    await waitForText('1 trade · 1 trading day', 10000);
    assert((await pageHas('+$156.00')) && (await pageHas('100%')), 'the same trade appears in Consistency (+$156.00, 1 trade, 100% win rate)');
    await clickButton('Journal');
    await waitForText('+$156.00', 10000);
    await sleep(2200);

    // ---- Seed the demo vault for the populated views ----
    await evalJs(seedScript());
    await ab(['reload']);
    await waitFor('flutter semantics tree after seed', () => evalBool("document.querySelectorAll('flt-semantics').length > 15"), 30000);
    await waitForText('+$915.45', 20000);
    assert((await pageHas('December 2026 · 8 tr · 5W/3L')) && (await pageHas('Win rate')) && (await pageHas('Factor')), 'seeded journal shows the month hero and metrics');
    report.push(await shot('05-journal-top.png'));

    // Calendar rollups and deep analysis.
    await wheel(560);
    await waitForText('W1 report', 10000);
    assert((await pageHas('DEC report')) && (await pageHas('W5 report')) && (await pageHas('Tap any date on the calendar above')), 'journal shows the pinned month and W1–W5 rollup cards');
    report.push(await shot('06-journal-calendar.png'));
    await clickButton('W1 report', { prefix: true });
    await waitForText('Cumulative P&L', 10000);
    await sleep(500);
    assert((await pageHas('Week analysis')) && (await pageHas('Win / loss')) && (await pageHas('Day by day')) && (await pageHas('Risk / reward')), 'tapping a week rollup opens the period deep analysis');
    report.push(await shot('06b-week-analysis.png'));
    await clickButton('Back');
    await waitForText('DEC report', 10000);
    await clickButton('DEC report', { prefix: true });
    await waitForText('Cumulative P&L', 10000);
    await sleep(500);
    assert((await pageHas('Month analysis')) && (await pageHas('Cumulative P&L')) && (await pageHas('Win / loss')) && (await pageHas('Day by day')) && (await pageHas('Share period report as PDF')), 'month rollup opens the month deep analysis with KPIs, chart, split, day bars and PDF share');
    report.push(await shot('06c-month-analysis.png'));
    await clickButton('Chart dot 3 of 8', { prefix: true });
    await waitForText('Trade 3 of 8', 10000);
    await sleep(450);
    assert((await pageHas('Trade 3 of 8')) && (await pageHas('Open trade.')), 'tapping a P&L chart dot selects that trade and shows the animated trade card with its levels');
    await clickButton('Chart dot 6 of 8', { prefix: true });
    await waitForText('Trade 6 of 8', 10000);
    await sleep(450);
    assert((await pageHas('Trade 6 of 8')) && (!(await pageHas('Trade 3 of 8'))), 'tapping another P&L chart dot switches the trade card to that trade');
    report.push(await shot('06c2-month-analysis-trade-card.png'));
    await clickButton('Open trade.', { exact: false });
    await waitForText('EXECUTION', 10000);
    assert(await pageHas('NOTES'), 'the selected trade card opens the full trade ticket');
    await clickButton('Back');
    await waitForText('Cumulative P&L', 10000);
    await sleep(500);
    await scrollUntilText('Symbol breakdown');
    assert((await pageHas('Risk / reward')) && (await pageHas('Symbol breakdown')), 'month analysis shows the risk/reward stats and symbol breakdown');
    await scrollUntilText('Best day');
    assert((await pageHas('Best day')) && (await pageHas('Worst day')), 'month analysis ends with the period facts');
    report.push(await shot('06d-month-analysis-detail.png'));
    await clickButton('Back');
    await waitForText('DEC report', 10000);

    // Select a calendar day, check the past-date guard, open a trade.
    await wheel(-5200);
    await sleep(400);
    await scrollToButton('Dec 15,', { prefix: true }, { dy: 300 });
    await clickButton('Dec 15,', { prefix: true });
    await waitForText('2 tr · 1W / 1L', 10000);
    await sleep(500);
    assert((await pageHas('Clear selected day')) && (await pageHas('+ Log')), 'tapping a calendar day selects it and offers the day actions');
    report.push(await shot('07-journal-day-selected.png'));
    await clickButton('+ Log');
    await waitForText('Add a trade for a past day?', 10000);
    assert(await pageHas('already passed'), 'adding a trade on a past date asks for confirmation');
    report.push(await shot('07b-past-date-confirm.png'));
    await clickButton('Cancel');
    await sleep(600);
    await scrollToButton('TSLA trade', { prefix: true }, { dy: 200, attempts: 12 });
    assert((await pageHas('R:R 1:1.57')) && (await pageHas('TSLA')), 'selected day lists its trade rows with ticker, levels and R:R');
    report.push(await shot('07c-journal-day-trades.png'));
    await clickButton('TSLA trade', { prefix: true });
    await waitForText('EXECUTION', 10000);
    assert((await pageHas('TSLA')) && (await pageHas('+$62.40')) && (await pageHas('NOTES')) && (await pageHas('Reclaim of the premarket high.')), 'trade detail shows result, execution, notes and risk data');
    report.push(await shot('08-trade-detail.png'));
    await clickButton('Back');
    await waitForText('TSLA trade', 10000);
    await wheel(-520);
    await clickButton('Dec 15,', { prefix: true });
    await waitForText('Select a day', 10000);
    await sleep(500);

    // ---- Playbook sheet, ledger and strategy editor ----
    await clickButton('Playbook');
    await waitForText('Opening Range Breakout', 10000);
    assert((await pageHas('Switch strategy')) && (await pageHas('STRATEGY PROFILE')) && (await pageHas('Pre-trade checklist')) && (await pageHas('Entry rules')), 'playbook sheet shows the strategy picker, thesis, profile, checklist and rule sections');
    report.push(await shot('09-playbook.png'));
    await clickButton('All strategies');
    await waitForText('Strategy ledger', 10000);
    assert((await pageHas('VWAP Reclaim')) && (await pageHas('2 strategies')), 'playbook ledger lists both seeded strategies');
    report.push(await shot('09b-playbook-ledger.png'));
    await clickButton('Back to strategy sheet');
    await waitForText('Opening Range Breakout', 10000);
    await clickButton('Edit strategy');
    await waitForText('Strategy sheet', 10000);
    assert((await pageHas('Strategy profile')) && (await pageHas('Add profile row')) && (await pageHas('Share strategy as PDF')), 'strategy editor opens with name, thesis, profile and PDF sharing');
    report.push(await shot('10-playbook-editor.png'));
    await wheel(760);
    assert((await pageHas('Pre-trade checklist')) && (await pageHas('ENTRY RULES')) && (await pageHas('EXIT RULES')), 'strategy editor shows checklist and rule sections');
    report.push(await shot('11-playbook-rules.png'));
    await scrollUntilText('Reference screenshots');
    assert((await pageHas('Add rule')) && (await pageHas('Add screenshot slot')), 'strategy editor reaches reference screenshots');
    report.push(await shot('12-playbook-screenshots.png'));
    await clickButton('Close strategy editor');
    await waitForText('Opening Range Breakout', 10000);

    // ---- All-time analysis ----
    await clickButton('Analysis');
    await waitForText('Scorecard', 10000);
    assert((await pageHas('+$915.45')) && (await pageHas('12M')) && (await pageHas('90D')) && (await pageHas('30D')) && (await pageHas('Overview')) && (await pageHas('Timing')) && (await pageHas('Edge')) && (await pageHas('Symbols')), 'analysis renders the range segments, hero, chart and lens bar');
    report.push(await shot('13-analysis.png'));
    await clickButton('Chart dot 6 of 8', { prefix: true });
    await waitForText('Peak drop', 10000);
    await sleep(450);
    assert((await pageHas('Trade 6 of 8')) && (await pageHas('Open trade.')) && (await pageHas('Peak drop')), 'tapping the analysis chart selects a trade and shows the animated trade card with its drawdown');
    await clickButton('Chart dot 8 of 8', { prefix: true });
    await waitForText('Trade 8 of 8', 10000);
    await sleep(450);
    assert((await pageHas('Trade 8 of 8')) && (!(await pageHas('Trade 6 of 8'))), 'tapping another analysis chart dot switches the trade card to that trade');
    report.push(await shot('13b-analysis-trade-card.png'));
    await clickButton('Open trade.', { exact: false });
    await waitForText('EXECUTION', 10000);
    await clickButton('Back');
    await waitForText('Scorecard', 10000);
    await sleep(500);
    await scrollUntilText('Outcome mix');
    assert((await pageHas('Month by month')) && (await pageHas('Wins')) && (await pageHas('Losses')), 'analysis overview shows month bars and outcome mix');
    report.push(await shot('14-analysis-overview.png'));
    await wheel(-5200);
    await clickButton('Timing');
    await waitForText('Day of week', 10000);
    await sleep(600);
    report.push(await shot('15-analysis-timing.png'));
    await scrollUntilText('Session highlights');
    assert((await pageHas('Time of day')) && (await pageHas('Session highlights')), 'analysis timing lens shows weekday, time of day and session highlights');
    await clickButton('Edge');
    await waitForText('R-multiple distribution', 10000);
    await scrollUntilText('Streaks & rhythm');
    await clickButton('Trade 1,', { prefix: true });
    await waitForText('Open trade.', 10000);
    await sleep(450);
    assert(await pageHas('Open trade.'), 'tapping a streak square shows the same animated trade card');
    report.push(await shot('16b-analysis-streak-trade-card.png'));
    await scrollUntilText('Risk & recovery');
    assert((await pageHas('Risk & recovery')) && (await pageHas('Streaks & rhythm')), 'analysis edge lens shows streaks, R multiples and risk/recovery');
    report.push(await shot('16-analysis-edge.png'));
    await wheel(-5200);
    await sleep(400);
    await clickButton('Symbols');
    await waitForText('Symbol leaderboard', 10000);
    assert((await pageHas('NVDA')) && (await pageHas('tap any')), 'analysis symbols lens shows the ranked symbol leaderboard');
    report.push(await shot('17-analysis-symbols.png'));

    // ---- Consistency ----
    await clickButton('Consistency');
    await waitForText('Trading days', 10000);
    assert((await pageHas('Year')) && (await pageHas('Month')) && (await pageHas('Green')) && (await pageHas('Red')) && (await pageHas('Breakeven')) && (await pageHas('Win rate')) && (await pageHas('Green streak')), 'consistency year map renders with the hairline stats and fact grid');
    assert((await pageHas('Tap a day to open in Journal')) && (await pageHas('Open in Journal')), 'consistency year map shows the legend, hint and selected-day readout');
    report.push(await shot('18-consistency-year.png'));
    await clickButton('Month');
    await waitForText('December 2026', 10000);
    assert((await pageHas('Trading days')) && (await pageHas('Win rate')), 'consistency month map renders the current month summary');
    report.push(await shot('19-consistency-month.png'));

    // ---- Watchlist, filter sheet, stock detail and editor ----
    await clickButton('Watchlist');
    await waitForText('Marked', 10000);
    assert((await pageHas('Search ticker, thesis, note…')) && (await pageHas('Filter and sort')) && (await pageHas('NVDA')) && (await pageHas('TSLA')) && (await pageHas('1/3 trig')), 'watchlist shows the summary strip, search, filter button and hairline stock rows');
    report.push(await shot('20-watchlist.png'));
    await clickButton('Filter and sort');
    await waitForText('Filter & sort', 10000);
    assert((await pageHas('SESSION')) && (await pageHas('STATUS')) && (await pageHas('SORT BY')) && (await pageHas('Recently added')) && (await pageHas('Show 2 stocks')), 'filter and sort sheet shows session, status, sort chips and live count');
    report.push(await shot('20b-filter-sheet.png'));
    await clickButton('Show 2 stocks');
    await sleep(600);
    await clickButton('NVDA, Bullish', { prefix: true });
    await waitForText('SETUP', 10000);
    assert((await pageHas('Bullish')) && (await pageHas('Watching')) && (await pageHas('Earnings')) && (await pageHas('Gap held above the prior breakout shelf')), 'stock detail shows the setup card and thesis');
    report.push(await shot('21-watch-detail.png'));
    await scrollUntilText('Waiting for triggers');
    assert((await pageHas('Holds above 181.00 on the retest')) && (await pageHas('Add a trigger…')), 'stock detail shows triggers with inline add');
    report.push(await shot('21b-watch-detail-triggers.png'));
    await scrollUntilText('Reference charts');
    assert((await pageHas('Add a note…')) && (await pageHas('Post')) && (await pageHas('Phone reminder on')), 'stock detail shows notes, reminder card and reference charts');
    report.push(await shot('21c-watch-detail-lower.png'));
    await scrollUntilText('Remove from watchlist');
    await clickButton('Edit stock');
    await waitForText('TICKER SYMBOL', 10000);
    assert((await pageHas('PRICE LADDER')) && (await pageHas('Done')), 'stock editor opens with ticker, price ladder and Done action');
    report.push(await shot('22-watch-editor.png'));
    await wheel(820);
    assert((await pageHas('REMINDER')) && (await pageHas('Reminder on')) && (await pageHas('Reminder date 2026-12-22')), 'stock editor shows reminder fields with the saved date');
    report.push(await shot('23-watch-editor-reminder.png'));
    await clickButton('Close stock editor');
    await waitFor('watch detail after editor', async () => {
      try {
        await findButton('Back to watchlist');
        return true;
      } catch {
        return false;
      }
    }, 10000);
    await clickButton('Back to watchlist');
    await waitForText('Marked', 10000);

    // ---- Settings, theme switch, licence sheet ----
    await clickButton('Settings');
    await waitForText('APPEARANCE', 10000);
    assert((await pageHas('Daylight')) && (await pageHas('Obsidian')) && (await pageHas('Display currency')) && (await pageHas('BACKUP & REPORTS')) && (await pageHas('APPEARANCE')) && (await pageHas('PREFERENCES')), 'settings shows card-style appearance, preferences and backup sections');
    assert(!(await pageHas('Sync with another device')), 'settings no longer holds the Sync row (Sync lives in the top bar)');
    report.push(await shot('24-settings-top.png'));
    await clickButton('Obsidian theme', { prefix: true });
    await waitFor('dark settings saved', () => evalBool("JSON.parse(localStorage.getItem('vault.settings') || '{}').theme === 'dark'"));
    assert(await pageHas('Obsidian theme, Deep OLED ink, selected'), 'Obsidian theme is selected and saved');
    await scrollUntilText('YOUR VAULT');
    await wheel(360);
    await waitForText('Browser preview storage', 10000);
    assert((await pageHas('Browser preview storage')) && (await pageHas('STORAGE')), 'settings shows the vault strip card and fact card');
    report.push(await shot('25-settings-vault.png'));
    await scrollUntilText('Licence & notices');
    await clickButton('Licence & notices', { prefix: true });
    await waitForText('GNU General Public License v3.0 only', 10000);
    assert((await pageHas('TYPOGRAPHY')) && (await pageHas('SIL Open Font License 1.1')), 'licence sheet shows the GPL licence and bundled typeface notices');
    report.push(await shot('26-licence-sheet.png'));
    await clickButton('Close');
    await sleep(600);
    await scrollUntilText('App version');
    await scrollUntilText('Local-first · No account · No cloud');
    assert((await pageHas('v3.1.9')) && (await pageHas('App version')) && (await pageHas('Licence & notices')), 'settings shows the about cards and ends with the colophon and app version');
    report.push(await shot('27-settings-about.png'));
    await clickButton('Back');
    await waitForText('Marked', 10000);

    // ---- Sync from the top bar ----
    await clickButton('Sync');
    await waitForText('Sync nearby', 10000);
    assert((await pageHas('Nearby (LAN)')) && (await pageHas('QR code')) && (await pageHas('Find nearby devices')) && (await pageHas('End-to-end encrypted')) && (await pageHas('This is the browser preview.')), 'sync LAN page renders the rounded segments, intro card and preview note');
    report.push(await shot('28-sync-lan.png'));
    await clickButton('QR code');
    await waitForText('Show a QR', 10000);
    report.push(await shot('29-sync-qr.png'));
    await scrollUntilText('Scan with camera');
    assert((await pageHas('Scan a QR')) && (await pageHas('Use invite link')) && (await pageHas('OR PASTE THE INVITE')), 'sync QR page shows host info, camera scan and manual invite paste');
    report.push(await shot('30-sync-qr-scan.png'));
    await clickButton('Back');
    await waitForText('Marked', 10000);

    // ---- Dark journal and restore light theme ----
    await clickButton('Journal');
    await wheel(-5200);
    await waitForText('+$915.45', 10000);
    assert((await pageHas('December 2026 · 8 tr · 5W/3L')) && (await pageHas('Win rate')), 'dark journal keeps the hero, sparkline and metrics');
    report.push(await shot('31-journal-dark.png'));
    await clickButton('Settings');
    await waitForText('APPEARANCE', 10000);
    await clickButton('Daylight theme', { prefix: true });
    await waitFor('light settings saved', () => evalBool("JSON.parse(localStorage.getItem('vault.settings') || '{}').theme === 'light'"));
    assert(await pageHas('Daylight theme, Clean slate, selected'), 'theme returns to Daylight and persists');

    // ---- Settings PDF rows, Backup page, drop import and sample loader ----
    await scrollUntilText('BACKUP & REPORTS');
    await wheel(140);
    await waitForText('Share all-time analysis as PDF', 10000);
    assert((await pageHas('Backup')) && (await pageHas('Share all-time analysis as PDF')) && !(await pageHas('Export full vault')), 'settings shows the Backup card and PDF share cards');
    report.push(await shot('32-settings-reports.png'));

    await clickButton('Share all-time analysis as PDF', { prefix: true });
    await waitForText('PDF downloaded.', 15000);

    await scrollUntilText('Share analysis by range');
    await clickButton('Share analysis by range', { prefix: true });
    await waitForText('Pick the lookback window', 10000);
    assert((await pageHas('All time')) && (await pageHas('12 months')) && (await pageHas('90 days')) && (await pageHas('30 days')), 'analysis range sheet lists all time, 12 months, 90 days and 30 days');
    report.push(await shot('33-settings-analysis-range-sheet.png'));
    await clickButton('Share 12 months analysis as PDF');
    await waitFor('range sheet closed', async () => !(await pageHas('Pick the lookback window')), 10000);
    await waitForText('PDF downloaded.', 15000);

    await scrollUntilText('Share a strategy as PDF');
    await clickButton('Share a strategy as PDF', { prefix: true });
    await waitForText('Pick a strategy from the playbook', 10000);
    assert((await pageHas('Opening Range Breakout')) && (await pageHas('VWAP Reclaim')), 'strategy PDF sheet lists the playbook strategies');
    report.push(await shot('34-settings-strategy-sheet.png'));
    await clickButton('Share Opening Range Breakout as PDF');
    await waitFor('strategy sheet closed', async () => !(await pageHas('Pick a strategy from the playbook')), 10000);
    await waitForText('PDF downloaded.', 15000);

    await scrollUntilText('Share watchlist as PDF');
    await clickButton('Share watchlist as PDF', { prefix: true });
    await waitForText('PDF downloaded.', 15000);

    await wheel(-5200);
    await waitForText('Display currency', 10000);
    await clickButton('Backup.', { prefix: true });
    await waitForText('Import backup.', 10000);
    assert((await pageHas('Export full vault')) && (await pageHas('Load sample vault')) && (await pageHas('Import backup. Drop a ZIP or JSON file here')) && (await pageHas('Vault Trade Journal')), 'Backup page shows export, the click-or-drop import box, the sample loader and the app name');
    report.push(await shot('35-backup-page.png'));
    await clickButton('Export full vault');
    await waitForText('ZIP downloaded.', 15000);

    const droppedBackup = JSON.stringify({ format: 'vault-trade.journal.folder', version: 1, updatedAt: '2026-12-20T09:00:00.000Z', trades: [{ id: 'drop_trade_1', date: '2026-12-20', symbol: 'DROP', entryPrice: 10, exitPrice: 12, shares: 10, result: 20, notes: 'Dropped backup trade' }] });
    await evalJs(`(() => {
      const dt = new DataTransfer();
      dt.items.add(new File([${JSON.stringify(droppedBackup)}], 'dropped-backup.json', { type: 'application/json' }));
      const make = (type) => {
        const ev = new DragEvent(type, { bubbles: true, cancelable: true, dataTransfer: dt });
        if (!ev.dataTransfer) Object.defineProperty(ev, 'dataTransfer', { value: dt });
        return ev;
      };
      window.dispatchEvent(make('dragenter'));
      window.dispatchEvent(make('dragover'));
      window.dispatchEvent(make('drop'));
      return 'dropped';
    })()`);
    await waitForText('Imported 1 trade.', 15000);
    await sleep(700);
    const afterDropRaw = await evalJs("JSON.stringify((JSON.parse(localStorage.getItem('vault.journal') || '{}').trades || []).map((t) => t.id))");
    const afterDrop = JSON.parse(JSON.parse(afterDropRaw));
    assert(Array.isArray(afterDrop) && afterDrop.includes('drop_trade_1') && afterDrop.length === 9, 'dropping a backup file on the Backup page imports its trade and saves it');
    report.push(await shot('35b-backup-after-import.png'));

    await clickButton('Load sample vault');
    await waitForText('Sample vault loaded', 25000);
    await sleep(900);
    const afterSampleRaw = await evalJs("JSON.stringify({ t: (JSON.parse(localStorage.getItem('vault.journal') || '{}').trades || []).length, s: (JSON.parse(localStorage.getItem('vault.strategies') || '[]')).length, w: (JSON.parse(localStorage.getItem('vault.watchlist') || '[]')).length })");
    const afterSample = JSON.parse(JSON.parse(afterSampleRaw));
    assert(afterSample.t > 40 && afterSample.s === 5 && afterSample.w >= 6, `Load sample vault fills Journal, Playbook and Watchlist (${JSON.stringify(afterSample)})`);
    report.push(await shot('36-backup-sample-loaded.png'));
    await clickButton('Back');
    await waitForText('BACKUP & REPORTS', 10000);
    await clickButton('Back');
    await waitForText('Log new trade', 10000);

    // ---- Error log ----
    const errors = (await ab(['errors'], { allowFail: true })).trim();
    const clean = errors === '' || errors === 'No errors' || errors === '[]' || errors === 'No page errors' || /no (console |page )?errors/i.test(errors);
    assert(clean, `no JavaScript errors (${errors === '' ? 'empty log' : errors.slice(0, 120)})`);

    console.log(`\nScreenshots: ${path.relative(ROOT, SHOTS)}`);
    for (const file of report) console.log(`  ${file}`);
    console.log('\nmobile preview verification passed');
  } catch (error) {
    await ab(['screenshot', 'build/preview-shots/_failure.png'], { allowFail: true }).catch(() => {});
    throw error;
  } finally {
    await ab(['close'], { allowFail: true }).catch(() => {});
    await new Promise((resolve) => server.close(resolve));
  }
}

main().catch((error) => {
  console.error(`\nmobile preview verification failed: ${error.message}`);
  process.exit(1);
});
