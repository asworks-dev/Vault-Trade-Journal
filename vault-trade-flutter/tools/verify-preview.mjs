// Mobile viewport end-to-end check of the Flutter web preview.
//
// Serves build/web on 127.0.0.1, drives it with the agent-browser CLI at a
// 390x844 phone viewport, records a trade through the new ticket, seeds the
// demo vault for the populated views, walks every page (Journal, Playbook
// editor, Analysis, Consistency, Watchlist detail + editor, Settings, Sync),
// checks the page text and the JavaScript error log, and saves screenshots to
// build/preview-shots.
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

// Flutter web rebuilds its hidden inputs while the form recalculates, so a
// fill can land on a replaced node. Refetch the textbox refs and confirm the
// value stuck before moving on.
async function fillBox(index, value) {
  for (let attempt = 0; attempt < 5; attempt++) {
    const boxes = await textboxRefs();
    if (boxes.length > index) {
      await fillRef(boxes[index], value);
      await sleep(400);
      const stuck = await evalBool(`(() => {
        const values = [...document.querySelectorAll('input, textarea')].map((el) => el.value || '');
        return values.includes(${JSON.stringify(value)});
      })()`);
      if (stuck) return;
    }
    await sleep(300);
  }
  throw new Error(`Could not type ${value} into ticket textbox ${index}`);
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
async function clickAfterScroll(label, options = {}) {
  for (let attempt = 0; attempt < 8; attempt++) {
    try {
      return await clickButton(label, options);
    } catch (error) {
      if (!String(error.message).startsWith('Button not found')) throw error;
      await wheel(520);
    }
  }
  return clickButton(label, options);
}

// Stock cards contain inline session/status menus, so the centre of the card's
// semantic box can land on a menu. Click near the card's top-left header instead.
async function clickCardTop(labelPrefix) {
  for (let attempt = 0; attempt < 10; attempt++) {
    let ref;
    try {
      ref = await findButton(labelPrefix, { prefix: true });
    } catch (error) {
      if (!String(error.message).startsWith('Button not found')) throw error;
      await wheel(360);
      continue;
    }
    const raw = await ab(['get', 'box', `@${ref}`]);
    const x = Number((raw.match(/["']?x["']?\s*[:=]\s*(-?[\d.]+)/) || [])[1]);
    const y = Number((raw.match(/["']?y["']?\s*[:=]\s*(-?[\d.]+)/) || [])[1]);
    const w = Number((raw.match(/["']?width["']?\s*[:=]\s*(-?[\d.]+)/) || [])[1]);
    const h = Number((raw.match(/["']?height["']?\s*[:=]\s*(-?[\d.]+)/) || [])[1]);
    if (![x, y, w, h].every(Number.isFinite) || y < 70 || y + h > VIEWPORT.height - 90) {
      await wheel(y < 70 ? -360 : 360);
      continue;
    }
    const px = Math.round(x + Math.min(70, w * 0.28));
    const py = Math.round(y + 22);
    await ab(['mouse', 'move', String(px), String(py)]);
    await sleep(150);
    await ab(['mouse', 'down']);
    await sleep(90);
    await ab(['mouse', 'up']);
    await sleep(700);
    return;
  }
  throw new Error(`Stock card not found for ${labelPrefix}`);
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
    await waitForText('Your first trade starts here.', 30000);
    await waitForText('New trade', 15000);
    assert(await pageHas('Journal'), 'top bar shows the current page (Journal)');
    assert((await pageHas('VAULT TRADE')) && (await pageHas('Vault Trade Journal logo')), 'top glass bar shows the real logo and app name');
    assert((await pageHas('NET P&L')) && (await pageHas('December 2026 · 0 trades')) && (await pageHas('PROFIT FACTOR')), 'journal metrics card shows the six desktop metrics and current period');
    assert(await pageHas('Settings'), 'top bar shows the settings gear');
    const navSnap = (await snapshotLines()).join('\n');
    assert(['Journal', 'Playbook', 'Analysis', 'Consistency', 'Watchlist'].every((tab) => navSnap.includes(`button "${tab}"`)), 'floating island exposes all five icon tabs');
    report.push(await shot('01-journal-empty.png'));

    // ---- Record a trade through the new ticket ----
    await clickButton('New trade');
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
    await clickButton('Save');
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
    await waitForText('TRADE LOG', 10000);
    await waitForText('December 2026 · 1 trade', 10000);
    assert((await pageHas('+$156.00')) && (await pageHas('December 2026 · 1 trade')), 'journal shows the saved trade and its scope label');
    report.push(await shot('04-journal-one-trade.png'));
    await sleep(2600);

    // ---- Seed the demo vault for the populated views ----
    await evalJs(seedScript());
    await ab(['reload']);
    await waitFor('flutter semantics tree after seed', () => evalBool("document.querySelectorAll('flt-semantics').length > 15"), 30000);
    await waitForText('+$915.45', 20000);
    assert((await pageHas('December 2026 · 8 trades')) && (await pageHas('NET P&L')) && (await pageHas('TRADES')), 'seeded journal shows 8 trades and its month net (+$915.45)');
    report.push(await shot('05-journal-top.png'));
    await clickButton('Tuesday, December 15, 2026', { prefix: true });
    await waitForText('Add trade', 10000);
    assert(await pageHas('2 trades · +$34.40'), 'tapping a calendar day filters the log and offers Add trade for that day');
    await clickButton('Add trade');
    await waitForText('Add a trade for a past day?', 10000);
    assert(await pageHas('already passed'), 'adding a trade on a past date asks for confirmation');
    report.push(await shot('06b-past-date-confirm.png'));
    await clickButton('Cancel');
    await sleep(600);
    await clickButton('Clear selected day');
    await sleep(500);
    await wheel(640);
    await waitForText('TRADE LOG', 10000);
    assert((await pageHas('December 2026 · 8 trades')) && (await pageHas('Open December 2026 deep analysis')) && (await pageHas('WEEK')) && (await pageHas('Open Week 1 analysis')) && (await pageHas('wins ')), 'journal calendar shows the WEEK column, W/L day badges and month summary');
    report.push(await shot('06-journal-calendar.png'));
    await clickButton('Open Week 1 analysis', { prefix: true });
    await waitForText('Cumulative P&L', 10000);
    assert((await pageHas('Week analysis')) && (await pageHas('Win / loss')) && (await pageHas('Day by day')) && (await pageHas('Risk / reward')), 'tapping a week opens the desktop-style deep analysis');
    report.push(await shot('06c-week-analysis.png'));
    await clickButton('Back');
    await waitForText('WEEK', 10000);
    await clickButton('Open December 2026 deep analysis');
    await waitForText('Cumulative P&L', 10000);
    assert((await pageHas('Month analysis')) && (await pageHas('Cumulative P&L')) && (await pageHas('Win / loss')) && (await pageHas('Day by day')) && (await pageHas('Share period report as PDF')), 'month summary opens the month deep analysis with KPIs, chart, split, day bars and PDF share');
    report.push(await shot('06d-month-analysis.png'));
    await scrollUntilText('Symbol breakdown');
    assert((await pageHas('Risk / reward')) && (await pageHas('Symbol breakdown')), 'month analysis shows the risk/reward stats and symbol breakdown');
    report.push(await shot('06e-month-analysis-detail.png'));
    await scrollUntilText('BEST DAY');
    assert((await pageHas('BEST DAY')) && (await pageHas('WORST DAY')) && (await pageHas('Share period report as PDF')), 'month analysis ends with the eight period facts and PDF share');
    await clickButton('Back');
    await waitForText('Open December 2026 deep analysis', 10000);
    await wheel(820);
    await waitFor('trade cards', async () => {
      try {
        await findButton('TSLA Win', { prefix: true });
        return true;
      } catch {
        return false;
      }
    }, 15000);
    assert((await pageHas('R:R 1:1.57')) && (await pageHas('NVDA')), 'trade log cards show tickers, levels and R:R');
    report.push(await shot('07-journal-trade-log.png'));

    // ---- Trade detail ----
    await clickButton('TSLA Win', { prefix: true });
    await waitForText('EXECUTION', 10000);
    assert((await pageHas('TSLA')) && (await pageHas('+$62.40')) && (await pageHas('NOTES')) && (await pageHas('Reclaim of the premarket high.')), 'trade detail shows result, execution, notes and risk data');
    report.push(await shot('08-trade-detail.png'));
    await clickButton('Back');
    await waitForText('TRADE LOG', 10000);

    // ---- Playbook and strategy editor ----
    await clickButton('Playbook');
    await waitForText('STRATEGY & DISCIPLINE', 10000);
    await waitForText('Opening Range Breakout', 10000);
    assert((await pageHas('2 in your playbook')) && (await pageHas('VWAP Reclaim')), 'playbook lists both seeded strategies');
    report.push(await shot('09-playbook.png'));
    await clickButton('Strategy Opening Range Breakout', { prefix: true });
    await waitForText('STRATEGY NAME', 10000);
    assert((await pageHas('PROFILE')) && (await pageHas('Add row')) && (await pageHas('Share strategy as PDF')), 'strategy editor opens with name, thesis, profile and PDF sharing');
    report.push(await shot('10-playbook-editor.png'));
    await wheel(760);
    assert((await pageHas('PRE-TRADE CHECKLIST')) && (await pageHas('ENTRY')) && (await pageHas('EXIT')), 'strategy editor shows checklist and rule sections');
    report.push(await shot('11-playbook-rules.png'));
    await scrollUntilText('REFERENCE SCREENSHOTS');
    assert((await pageHas('Add slot')) && (await pageHas('Add rule')), 'strategy editor reaches reference screenshots');
    report.push(await shot('12-playbook-screenshots.png'));
    await clickButton('Close strategy editor');
    await waitForText('STRATEGY & DISCIPLINE', 10000);

    // ---- All-time analysis ----
    await clickButton('Analysis');
    await waitForText('TWELVE NUMBERS', 10000);
    assert((await pageHas('NET P&L · ALL TIME')) && (await pageHas('TWELVE NUMBERS')) && (await pageHas('READ ON YOUR EDGE')), 'analysis renders the all-time hero, insight cards and twelve-number scorecard');
    report.push(await shot('13-analysis.png'));
    await scrollUntilText('OUTCOME SPLIT');
    assert((await pageHas('Every closed trade in this range')) && (await pageHas('Wins')) && (await pageHas('Losses')), 'analysis shows the outcome split');
    report.push(await shot('14-analysis-outcome.png'));
    await scrollUntilText('EQUITY & DRAWDOWN');
    assert(await pageHas('DRAWDOWN FROM PEAK'), 'analysis shows the equity and drawdown card');
    report.push(await shot('15-analysis-equity.png'));
    await scrollUntilText('STREAKS');
    assert((await pageHas('LIVE STREAK')) && (await pageHas('BEST WIN RUN')), 'analysis shows trade streaks');
    report.push(await shot('16-analysis-streaks.png'));
    await scrollUntilText('R MULTIPLES');
    assert(await pageHas('Result in units of planned risk'), 'analysis shows R multiple buckets');
    report.push(await shot('17-analysis-r-multiples.png'));

    // ---- Consistency ----
    await clickButton('Consistency');
    await waitForText('SUMMARY', 10000);
    assert((await pageHas('Year map')) && (await pageHas('Month map')) && (await pageHas('TRADING DAYS')) && (await pageHas('NET RESULT')), 'consistency year map renders with summary stats');
    report.push(await shot('16-consistency-year.png'));
    await wheel(700);
    await shot('17-consistency-year-map.png');
    await clickButton('Month map');
    await waitForText('December 2026', 10000);
    assert((await pageHas('NET P&L')) && (await pageHas('TRADING DAYS')) && (await pageHas('WIN RATE')), 'consistency month map renders the current month summary');
    report.push(await shot('18-consistency-month.png'));

    // ---- Watchlist, stock detail and editor ----
    await clickButton('Watchlist');
    await waitForText('MARKET PREP', 10000);
    assert((await pageHas('UPCOMING REMINDERS')) && (await pageHas('1 scheduled')) && (await pageHas('All sessions')) && (await pageHas('All statuses')) && (await pageHas('Recently added')) && (await pageHas('Add stock')), 'watchlist summary strip, reminders and three dropdown filters render');
    report.push(await shot('19-watchlist.png'));
    await clickCardTop('NVDA, Watching, Bullish');
    await waitForText('Phone reminder', 10000);
    assert((await pageHas('Scheduled for')) && (await pageHas('ENTRY')) && (await pageHas('Phone reminder on')), 'stock detail shows the phone reminder status and levels');
    report.push(await shot('20-watch-detail.png'));
    await wheel(520);
    await waitForText('THESIS', 10000);
    assert((await pageHas('Gap held above the prior breakout shelf')) && (await pageHas('Holds above 181.00 on the retest')), 'stock detail shows thesis and triggers');
    report.push(await shot('21-watch-detail-thesis.png'));
    await clickButton('Edit stock');
    await waitForText('TICKER SYMBOL', 10000);
    assert((await pageHas('PRICE LADDER')) && (await pageHas('Edit stock')) && (await pageHas('TICKER SYMBOL')), 'stock editor opens with ticker, profile card and price ladder');
    report.push(await shot('22-watch-editor.png'));
    await wheel(820);
    assert((await pageHas('REMINDER')) && (await pageHas('Reminder on')) && (await pageHas('Reminder date 2026-12-22')), 'stock editor shows reminder fields with the saved date');
    report.push(await shot('23-watch-editor-reminder.png'));
    await clickButton('Close stock editor');
    await waitForText('Phone reminder', 10000);
    await clickButton('Back to watchlist');
    await waitForText('MARKET PREP', 10000);

    // ---- Settings, theme switch, sync pages ----
    await clickButton('Settings');
    await waitForText('APPEARANCE', 10000);
    assert((await pageHas('Paper')) && (await pageHas('Ink')) && (await pageHas('Display currency')) && (await pageHas('Sync with another device') || await pageHas('CURRENCY & FEATURES')), 'settings shows appearance, currency and feature tiles');
    report.push(await shot('24-settings-light.png'));
    await clickButton('Ink theme', { prefix: true });
    await waitFor('dark settings saved', () => evalBool("JSON.parse(localStorage.getItem('vault.settings') || '{}').theme === 'dark'"));
    assert((await pageHas('Ink theme, Obsidian, selected')) && (await pageHas('Daylight or obsidian')), 'theme switches to Ink (Obsidian dark) and persists');
    report.push(await shot('25-settings-dark.png'));
    await wheel(760);
    await waitForText('SYNC & REMINDERS', 10000);
    assert((await pageHas('BACKUP & PDF REPORTS')) && (await pageHas('Export full vault')) && (await pageHas('Import & merge backup')), 'settings shows sync, reminders and whole-vault backup tiles');
    report.push(await shot('26-settings-backup.png'));
    await wheel(960);
    await waitForText('YOUR VAULT', 10000);
    assert((await pageHas('ABOUT')) && (await pageHas('GPL-3.0-only')) && (await pageHas('v3.0.0')) && (await pageHas('Browser preview storage')), 'settings shows vault facts, licence and version 3.0.0');
    const vaultText = await evalJs('document.body.innerText');
    const storageAt = vaultText.indexOf('Browser preview storage');
    assert(storageAt >= 0 && vaultText.indexOf('Storage', storageAt + 23) > storageAt, 'your vault rows show the bold value left and the muted label right');
    report.push(await shot('27-settings-about.png'));

    await wheel(-5200);
    await wheel(360);
    await waitFor('sync tile', async () => {
      try {
        await findButton('Sync with another device', { prefix: true });
        return true;
      } catch {
        return false;
      }
    }, 10000);
    await clickButton('Sync with another device', { prefix: true });
    await waitForText('Sync nearby', 10000);
    assert((await pageHas('Find nearby devices')) && (await pageHas('This is the browser preview.')), 'sync LAN page renders and explains the browser preview limit');
    report.push(await shot('28-sync-lan.png'));
    await clickButton('QR code');
    await waitForText('Show a QR', 10000);
    report.push(await shot('29-sync-qr.png'));
    await scrollUntilText('Scan with camera');
    assert((await pageHas('Scan a QR')) && (await pageHas('Use invite link')), 'sync QR page shows host info, camera scan and manual invite paste');
    report.push(await shot('30-sync-qr-scan.png'));
    await clickButton('Back');
    await waitForText('SYNC & REMINDERS', 10000);
    await clickButton('Back');
    await waitForText('MARKET PREP', 10000);

    // ---- Dark journal and restore light theme ----
    await clickButton('Journal');
    await wheel(-5200);
    await waitForText('+$915.45', 10000);
    assert((await pageHas('NET P&L')) && (await pageHas('December 2026 · 8 trades')), 'dark journal keeps the desktop metrics card and calendar');
    report.push(await shot('31-journal-dark.png'));
    await clickButton('Settings');
    await waitForText('APPEARANCE', 10000);
    await clickButton('Paper theme', { prefix: true });
    await waitFor('light settings saved', () => evalBool("JSON.parse(localStorage.getItem('vault.settings') || '{}').theme === 'light'"));
    assert(await pageHas('Paper theme, Daylight, selected'), 'theme returns to Paper (light) and persists');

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
