// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import '../models/models.dart';
import 'defaults.dart';
import 'rr.dart';

/// Deterministic sample vault used to try every screen with realistic data.
/// Dates are relative to [now] so Journal (today / week / month), Consistency,
/// period analysis, and the Analysis ranges all show activity. IDs start with
/// `demo_` so loading twice never duplicates rows.
class DemoVault {
  const DemoVault({required this.trades, required this.strategies, required this.watchlist});
  final List<Trade> trades;
  final List<Strategy> strategies;
  final List<WatchItem> watchlist;
}

class _Rng {
  _Rng(this._state);
  int _state;

  double next() {
    _state = (_state * 1103515245 + 12345) & 0x7fffffff;
    return _state / 0x7fffffff;
  }

  double range(double min, double max) => min + (max - min) * next();
  int intRange(int min, int max) => min + (next() * (max - min + 1)).floor().clamp(0, max - min);
}

const List<({String s, double p})> _symbols = [
  (s: 'NVDA', p: 182.0),
  (s: 'AAPL', p: 231.0),
  (s: 'TSLA', p: 342.0),
  (s: 'MSFT', p: 468.0),
  (s: 'AMD', p: 156.0),
  (s: 'META', p: 612.0),
  (s: 'AMZN', p: 224.0),
  (s: 'SPY', p: 598.0),
  (s: 'PLTR', p: 76.0),
  (s: 'COIN', p: 268.0),
  (s: 'GOOGL', p: 194.0),
  (s: 'NFLX', p: 905.0),
];

const List<String> _setups = [
  'Opening range break above the premarket high. Waited for the first five-minute pullback and entered on the reclaim with rising volume.',
  'VWAP reclaim after the morning flush. Risk defined under the swing low, scaled out into the prior day high.',
  'Bull flag on the 15-minute chart with a tightening range. Entered on the break of the flag high, moved the stop to breakeven after the first target.',
  'Gap-and-go continuation with relative strength versus the index. Trimmed half into the first target and trailed the rest.',
  'Failed breakdown below the prior low. The reversal back over VWAP with a higher low gave a clean entry against the level.',
  'Earnings drift setup. Held above the pre-earnings close, added on the intraday breakout, exited into the close.',
  'Trend day pullback to the 20 EMA. Shallow retrace, strong bounce, managed with the 9 EMA trail.',
  'Range fade at the top of the opening range on declining volume. Quick scalp, took the bulk off at the midpoint.',
  'Momentum continuation after a clean break of the previous day high. Partial at 1R, rest into the measured move.',
  'Reversal off the session low with a volume spike and a reclaim of the opening price.',
  'First pullback to the 9 EMA in a strong open. Entered on the first higher low, stop under the pullback low.',
  'Base breakout above the midday consolidation. Volume expanded on the break, added on the retest of the level.',
];

const List<String> _lossNotes = [
  'Stopped out as the level failed and the index sold off. No add, followed the plan.',
  'Chopped above and below VWAP, then lost the opening low. Stop hit cleanly.',
  'Breakout failed on light volume. Exit was taken at the stop without hesitation.',
];

String _hhmm(int minutes) {
  final m = minutes.clamp(0, 23 * 60 + 59);
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

Trade _makeTrade({
  required String id,
  required String date,
  required _Rng rng,
  required int seq,
}) {
  final sym = _symbols[rng.intRange(0, _symbols.length - 1)];
  final entry = round2(sym.p * rng.range(0.9, 1.1));
  final riskPct = rng.range(0.012, 0.032);
  final stop = round2(entry * (1 - riskPct));
  final risk = entry - stop;
  final t1 = round2(entry + risk * rng.range(1.1, 1.8));
  final t2 = round2(entry + risk * rng.range(2.0, 3.4));
  final shares = ((rng.range(900, 1800)) / entry).round().clamp(4, 5000);

  final entryMinutes = rng.intRange(9 * 60 + 35, 15 * 60 + 30);
  final exitMinutes = (entryMinutes + rng.intRange(8, 115)).clamp(entryMinutes + 5, 16 * 60);
  final entryTime = _hhmm(entryMinutes);
  final exitTime = _hhmm(exitMinutes);

  final roll = rng.next();
  final setup = _setups[seq % _setups.length];
  final rr = calculateRr(entry: entry, stop: stop, targets: [t1, t2]);

  if (roll < 0.43) {
    // Loss: exit near the stop, no targets filled.
    final exit = round2(entry - risk * rng.range(0.85, 1.12));
    final safeExit = exit <= 0 ? stop : exit;
    return Trade(
      id: id,
      date: date,
      symbol: sym.s,
      entryPrice: entry,
      exitPrice: safeExit,
      stopLoss: stop,
      shares: shares,
      entryTime: entryTime,
      exitTime: exitTime,
      result: round2((safeExit - entry) * shares),
      rr: rr,
      notes: '${_lossNotes[seq % _lossNotes.length]} $setup',
    );
  }
  if (roll < 0.46) {
    // Breakeven scratch.
    return Trade(
      id: id,
      date: date,
      symbol: sym.s,
      entryPrice: entry,
      exitPrice: entry,
      stopLoss: stop,
      shares: shares,
      entryTime: entryTime,
      exitTime: exitTime,
      result: 0,
      percentage: 0,
      rr: rr,
      notes: 'Scratched at breakeven when momentum stalled. $setup',
    );
  }
  // Win: either the first target only (partial capture) or both targets.
  final both = rng.next() < 0.55;
  final targets = both ? [t1, t2] : [t1];
  final exit = targets.last;
  return Trade(
    id: id,
    date: date,
    symbol: sym.s,
    entryPrice: entry,
    exitPrice: exit,
    stopLoss: stop,
    takeProfits: targets,
    filledTargets: both ? const [1, 2] : const [1],
    shares: shares,
    entryTime: entryTime,
    exitTime: exitTime,
    result: round2((exit - entry) * shares),
    percentage: both ? 100 : rng.range(55, 95).roundToDouble(),
    rr: calculateRr(entry: entry, stop: stop, targets: [t1, t2]),
    notes: both ? '$setup Closed the runner at the second target.' : '$setup Took the first target and closed the rest into the close.',
  );
}

List<Strategy> _demoStrategies() {
  Strategy build({
    required String id,
    required String name,
    required String thesis,
    required String markets,
    required String timeframes,
    required String session,
    required String direction,
    required String maxTrades,
    required String risk,
    required List<String> checklist,
    required List<String> entry,
    required List<String> exit,
    required List<String> riskRules,
    required List<String> manage,
    required List<String> nogo,
    required List<String> mind,
    required List<String> review,
  }) =>
      Strategy(
        id: id,
        name: name,
        thesis: thesis,
        profile: [
          StrategyProfileRow(k: 'Markets', v: markets),
          StrategyProfileRow(k: 'Timeframes', v: timeframes),
          StrategyProfileRow(k: 'Session', v: session),
          StrategyProfileRow(k: 'Direction', v: direction),
          StrategyProfileRow(k: 'Max trades / day', v: maxTrades),
          StrategyProfileRow(k: 'Risk per trade', v: risk),
        ],
        checklist: checklist,
        entry: entry,
        exit: exit,
        risk: riskRules,
        manage: manage,
        nogo: nogo,
        mind: mind,
        review: review,
        screenshots: [for (final caption in kStrategyShotSlots) StrategyScreenshot(url: '', caption: caption)],
      );

  return [
    build(
      id: 'demo_strategy_orb',
      name: 'Opening Range Breakout',
      thesis: 'High relative-volume leaders tend to continue through the opening range high once the first pullback holds above VWAP. I only take the first clean break with the index green.',
      markets: 'US equities, large cap',
      timeframes: '5m execution, 15m structure, daily levels',
      session: '09:35 – 11:00',
      direction: 'Long only',
      maxTrades: '2',
      risk: '0.75% of account',
      checklist: ['Pre-market high and low marked', 'Relative volume above 2x', 'Index and sector green', 'Clear invalidation below the opening range low'],
      entry: ['Wait for the 5-minute range to form', 'Enter on the break of the opening range high with volume', 'Stop goes under the most recent 5-minute higher low'],
      exit: ['Sell half at 1.5R', 'Trail the rest under the 9 EMA', 'Close everything by 11:00 if the runner stalls'],
      riskRules: ['Never more than 0.75% risk on one idea', 'No averaging down', 'Two losses in the session and I stop trading'],
      manage: ['Move the stop to breakeven after the first target fills', 'Take partials into prior day high', 'Cut early if relative volume fades'],
      nogo: ['No setup in the first two minutes', 'Skip when the index is red at the break', 'No trades with earnings before the open unless planned'],
      mind: ['I do not need to trade every day', 'A missed breakout is not a loss', 'Follow the level, not the P&L'],
      review: ['Screenshot the entry and the exit', 'Grade execution A to F', 'Note whether the partials followed the plan'],
    ),
    build(
      id: 'demo_strategy_vwap',
      name: 'VWAP Reclaim Reversal',
      thesis: 'After a morning flush, a reclaim of VWAP with a higher low often marks the low of the day. The stop is tight under the reclaim low and the first target is the prior day high.',
      markets: 'High-beta tech and ETFs',
      timeframes: '1m entries, 5m structure',
      session: '10:00 – 14:00',
      direction: 'Long only',
      maxTrades: '2',
      risk: '0.5% of account',
      checklist: ['Morning flush below the prior day low', 'Volume spike on the reversal candle', 'VWAP reclaimed and held on a retest'],
      entry: ['Wait for a failed breakdown below the prior day low', 'Enter on the first 1-minute close back above VWAP', 'Stop under the reversal low'],
      exit: ['Take half at the midpoint to prior day high', 'Second target is prior day high', 'If VWAP is lost again, exit the rest'],
      riskRules: ['Risk 0.5% per attempt', 'One re-entry only if the first stop was noise', 'Skip if the flush is news-driven with a halt'],
      manage: ['Move stop to the higher low on each 5-minute close', 'Scale out into the prior day high', 'Do not widen the stop'],
      nogo: ['No entries in the last 30 minutes', 'Skip thin pre-market movers', 'No counter-trend trades when the index is breaking down'],
      mind: ['Patience pays the reclaim', 'One good entry beats three forced ones', 'The stop is the cost of doing business'],
      review: ['Check the VWAP retest quality', 'Record the time from low to reclaim', 'Did I wait for the 1-minute close?'],
    ),
    build(
      id: 'demo_strategy_flag',
      name: '15m Bull Flag Continuation',
      thesis: 'Strong momentum names that pause in a tight, low-volume flag after a run often continue in the direction of the impulse. I buy the break of the flag high with a stop under the flag low.',
      markets: 'Momentum leaders, mid and large cap',
      timeframes: '15m setup, 5m trigger',
      session: '10:00 – 15:30',
      direction: 'Long only',
      maxTrades: '3',
      risk: '1% of account',
      checklist: ['Impulse leg of at least 3 ATR', 'Flag retraces less than 38%', 'Volume dries up inside the flag'],
      entry: ['Flag high is marked', 'Enter on a 5-minute close above the flag high', 'Stop under the flag low'],
      exit: ['Target 1 is the measured move of the pole', 'Trail the runner under 15-minute higher lows', 'Exit at the close if the trail is not hit'],
      riskRules: ['1% risk per flag', 'No more than three flags per day', 'Skip flags that form after 15:00'],
      manage: ['Partial at the measured move', 'Move the stop to the flag high after the first target', 'Let the runner work with the trail'],
      nogo: ['No flags into earnings', 'Skip wide and loose consolidations', 'No entries below the 20 EMA on the 15-minute chart'],
      mind: ['The best flags are obvious at a glance', 'Let the runner pay for the losers', 'No chasing the first spike'],
      review: ['Screenshot the pole and flag', 'Note the volume dry-up', 'Was the entry on the close of the 5-minute bar?'],
    ),
  ];
}

List<WatchItem> _demoWatchlist(DateTime today) {
  final created = DateTime.utc(today.year, today.month, today.day, 13, 30).subtract(const Duration(days: 3)).toIso8601String();
  final entries = <({String symbol, String session, String status, String bias, String catalyst, String entry, String exit, String stop, String target, String thesis, List<String> triggers, String note, bool pinned})>[
    (
      symbol: 'NVDA',
      session: 'In market',
      status: 'Planned',
      bias: 'Bullish',
      catalyst: 'Breakout',
      entry: '184.20',
      exit: '190.00',
      stop: '180.40',
      target: '192.50',
      thesis: 'Holding above the breakout shelf after yesterday\'s close. A tight range into the open with rising relative volume would set up a continuation through the premarket high.',
      triggers: ['5m close above 184.50 on 2x volume', 'VWAP held on a retest', 'Semis green at the open'],
      note: 'Watching the first 15 minutes for a clean opening range before any entry.',
      pinned: true,
    ),
    (
      symbol: 'TSLA',
      session: 'Pre-market',
      status: 'Watching',
      bias: 'Neutral',
      catalyst: 'News',
      entry: '340.00',
      exit: '352.00',
      stop: '334.00',
      target: '356.00',
      thesis: 'Gapping on news. I want the gap to hold through the first pullback before I take a side; if it fills in the first hour I stay out.',
      triggers: ['Gap holds above 338', 'Opening range breakout with volume', 'Higher low above VWAP'],
      note: 'News-driven gaps have been choppy lately. Smaller size if it triggers.',
      pinned: true,
    ),
    (
      symbol: 'AMD',
      session: 'In market',
      status: 'Entered',
      bias: 'Bullish',
      catalyst: 'High volume',
      entry: '156.40',
      exit: '162.00',
      stop: '153.20',
      target: '164.00',
      thesis: 'Reclaimed the 20 EMA on the daily and set a higher low. Entered the break of the intraday flag with the stop under the flag low.',
      triggers: ['Flag break at 156.40', 'Stop under 153.20', 'Partial at 160'],
      note: 'Filled at 156.40. Partial taken at 160, runner on the 9 EMA trail.',
      pinned: false,
    ),
    (
      symbol: 'PLTR',
      session: 'Long-term',
      status: 'Watching',
      bias: 'Bullish',
      catalyst: 'None',
      entry: '72.00',
      exit: '84.00',
      stop: '66.00',
      target: '88.00',
      thesis: 'Building a base above the 50-day average. I am waiting for a weekly close above the range high before adding to the swing position.',
      triggers: ['Weekly close above 76', 'Volume above average on the breakout week'],
      note: 'Swing idea, not an intraday setup.',
      pinned: false,
    ),
    (
      symbol: 'COIN',
      session: 'After hours',
      status: 'Passed',
      bias: 'Bearish',
      catalyst: 'Earnings',
      entry: '270.00',
      exit: '250.00',
      stop: '278.00',
      target: '244.00',
      thesis: 'Failed at the prior high after earnings. Passed the short because I only trade long setups, but it is a good read on risk appetite.',
      triggers: ['Loses 262 on volume', 'Lower high below the earnings spike'],
      note: 'Passed. Watching for a bounce back over VWAP as a long instead.',
      pinned: false,
    ),
    (
      symbol: 'META',
      session: 'In market',
      status: 'Planned',
      bias: 'Bullish',
      catalyst: 'None',
      entry: '615.00',
      exit: '630.00',
      stop: '607.00',
      target: '634.00',
      thesis: 'Tight daily consolidation above the 20 EMA. A quiet open that holds above 612 keeps the setup alive for a midday breakout.',
      triggers: ['Holds above 612 on the first hourly close', 'Break above 618 with volume'],
      note: 'Set an alert at 618.',
      pinned: false,
    ),
  ];
  return [
    for (var i = 0; i < entries.length; i++)
      WatchItem(
        id: 'demo_watch_${i + 1}',
        symbol: entries[i].symbol,
        session: entries[i].session,
        status: entries[i].status,
        bias: entries[i].bias,
        catalyst: entries[i].catalyst,
        entry: entries[i].entry,
        exit: entries[i].exit,
        stop: entries[i].stop,
        target: entries[i].target,
        reviewDate: dateKey(DateTime(today.year, today.month, today.day + 2 + i)),
        thesis: entries[i].thesis,
        triggers: [for (var t = 0; t < entries[i].triggers.length; t++) WatchTrigger(t: entries[i].triggers[t], d: t == 0 && entries[i].status == 'Entered')],
        notes: i == 4 ? const [] : [WatchNote(id: 'demo_note_${i + 1}', at: created, text: entries[i].note)],
        screenshots: const [],
        pinned: entries[i].pinned,
        reminderOn: false,
        reminderDate: '',
        reminderTime: '',
        reminderNote: '',
        reminderFiredFor: '',
        createdAt: created,
      ),
  ];
}

/// Builds the sample vault for the calendar day of [now].
DemoVault buildDemoVault(DateTime now) {
  final rng = _Rng(0x5eed1234);
  final today = DateTime(now.year, now.month, now.day);
  final trades = <Trade>[];
  var seq = 0;
  for (var back = 160; back >= 0; back--) {
    final day = DateTime(today.year, today.month, today.day - back);
    final isToday = back == 0;
    final weekday = day.weekday <= 5;
    if (!weekday && !isToday) continue;
    final rollDay = rng.next();
    final active = isToday || rollDay < 0.54;
    if (!active) continue;
    final count = isToday ? 2 : (rollDay > 0.86 ? 2 : 1);
    for (var k = 0; k < count && trades.length < 88; k++) {
      seq++;
      trades.add(_makeTrade(id: 'demo_trade_${seq.toString().padLeft(3, '0')}', date: dateKey(day), rng: rng, seq: seq));
    }
  }
  return DemoVault(trades: trades, strategies: _demoStrategies(), watchlist: _demoWatchlist(today));
}
