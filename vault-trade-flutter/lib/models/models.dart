// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'dart:typed_data';

const int kTradeLimit = 5000;
const int kMediaLimit = 8 * 1024 * 1024;
const int kStrategyLimit = 100;
const int kStrategyListLimit = 20;
const int kStrategyShotLimit = 24;
const int kWatchLimit = 500;
const int kWatchShotLimit = 24;
const int kWatchTriggerLimit = 30;
const int kWatchNoteLimit = 100;

/// A long-only trade. The highest take profit is the exit price.
class Trade {
  const Trade({
    required this.id,
    required this.date,
    required this.symbol,
    required this.entryPrice,
    required this.exitPrice,
    this.stopLoss,
    this.takeProfits,
    this.filledTargets,
    this.shares,
    this.entryTime,
    this.exitTime,
    required this.result,
    this.percentage,
    this.rr,
    required this.notes,
    this.screenshots,
  });

  final String id;
  final String date; // YYYY-MM-DD
  final String symbol;
  final double entryPrice;
  final double exitPrice;
  final double? stopLoss;
  final List<double>? takeProfits;
  final List<int>? filledTargets;
  final int? shares;
  final String? entryTime; // HH:MM
  final String? exitTime; // HH:MM
  final double result;
  final double? percentage;
  final String? rr;
  final String notes;
  final List<String>? screenshots;

  Map<String, dynamic> toJson() {
    final out = <String, dynamic>{
      'id': id,
      'date': date,
      'symbol': symbol,
      'entryPrice': entryPrice,
      'exitPrice': exitPrice,
      'result': result,
      'notes': notes,
    };
    if (stopLoss != null) out['stopLoss'] = stopLoss;
    if (takeProfits != null && takeProfits!.isNotEmpty) out['takeProfits'] = takeProfits;
    if (filledTargets != null) out['filledTargets'] = filledTargets;
    if (shares != null) out['shares'] = shares;
    if (entryTime != null) out['entryTime'] = entryTime;
    if (exitTime != null) out['exitTime'] = exitTime;
    if (percentage != null) out['percentage'] = percentage;
    if (rr != null) out['rr'] = rr;
    if (screenshots != null && screenshots!.isNotEmpty) out['screenshots'] = screenshots;
    return out;
  }

  Trade copyWith({
    String? date,
    String? symbol,
    double? entryPrice,
    double? exitPrice,
    double? stopLoss,
    bool clearStop = false,
    List<double>? takeProfits,
    List<int>? filledTargets,
    int? shares,
    bool clearShares = false,
    String? entryTime,
    String? exitTime,
    bool clearEntryTime = false,
    bool clearExitTime = false,
    double? percentage,
    String? rr,
    bool clearRr = false,
    String? notes,
    List<String>? screenshots,
    bool clearScreenshots = false,
  }) =>
      Trade(
        id: id,
        date: date ?? this.date,
        symbol: symbol ?? this.symbol,
        entryPrice: entryPrice ?? this.entryPrice,
        exitPrice: exitPrice ?? this.exitPrice,
        stopLoss: clearStop ? null : (stopLoss ?? this.stopLoss),
        takeProfits: takeProfits ?? this.takeProfits,
        filledTargets: filledTargets ?? this.filledTargets,
        shares: clearShares ? null : (shares ?? this.shares),
        entryTime: clearEntryTime ? null : (entryTime ?? this.entryTime),
        exitTime: clearExitTime ? null : (exitTime ?? this.exitTime),
        result: result,
        percentage: percentage ?? this.percentage,
        rr: clearRr ? null : (rr ?? this.rr),
        notes: notes ?? this.notes,
        screenshots: clearScreenshots
            ? null
            : ((screenshots == null || screenshots.isEmpty) ? null : List<String>.unmodifiable(screenshots)),
      );

  Trade withScreenshots(List<String>? shots) => copyWith(
        screenshots: shots,
        clearScreenshots: shots == null || shots.isEmpty,
      );

  Trade withResult(double next) => Trade(
        id: id,
        date: date,
        symbol: symbol,
        entryPrice: entryPrice,
        exitPrice: exitPrice,
        stopLoss: stopLoss,
        takeProfits: takeProfits,
        filledTargets: filledTargets,
        shares: shares,
        entryTime: entryTime,
        exitTime: exitTime,
        result: next,
        percentage: percentage,
        rr: rr,
        notes: notes,
        screenshots: screenshots,
      );
}

class JournalData {
  const JournalData({required this.trades, required this.updatedAt});
  final List<Trade> trades;
  final String updatedAt;

  factory JournalData.empty() =>
      JournalData(trades: const [], updatedAt: DateTime.now().toUtc().toIso8601String());
}

class Settings {
  const Settings({this.theme = 'light', this.currency = 'USD', this.watchlist = true, this.savedSymbols = const []});
  final String theme;
  final String currency;
  final bool watchlist;

  /// Stock symbols saved in the trade ticket for one-tap reuse.
  final List<String> savedSymbols;

  bool get isDark => theme == 'dark';

  Map<String, dynamic> toJson() => {
        'theme': theme,
        'currency': currency,
        'watchlist': watchlist,
        'savedSymbols': savedSymbols,
      };

  Settings copyWith({String? theme, String? currency, bool? watchlist, List<String>? savedSymbols}) => Settings(
        theme: theme ?? this.theme,
        currency: currency ?? this.currency,
        watchlist: watchlist ?? this.watchlist,
        savedSymbols: savedSymbols ?? this.savedSymbols,
      );
}

class StrategyProfileRow {
  const StrategyProfileRow({required this.k, required this.v});
  final String k;
  final String v;
  StrategyProfileRow copyWith({String? k, String? v}) => StrategyProfileRow(k: k ?? this.k, v: v ?? this.v);
  Map<String, dynamic> toJson() => {'k': k, 'v': v};
}

class StrategyScreenshot {
  const StrategyScreenshot({required this.url, required this.caption});
  final String url;
  final String caption;
  StrategyScreenshot copyWith({String? url, String? caption}) =>
      StrategyScreenshot(url: url ?? this.url, caption: caption ?? this.caption);
  Map<String, dynamic> toJson() => {'url': url, 'caption': caption};
}

const List<String> kStrategyRuleKeys = ['entry', 'exit', 'risk', 'manage', 'nogo', 'mind', 'review'];
const List<String> kDefaultProfileKeys = ['Markets', 'Timeframes', 'Session', 'Direction', 'Max trades / day', 'Risk per trade'];
const List<String> kStrategyShotSlots = ['A+ setup', 'Entry trigger', 'Invalid setup', 'Management'];

class Strategy {
  const Strategy({
    required this.id,
    required this.name,
    required this.thesis,
    required this.profile,
    required this.checklist,
    required this.entry,
    required this.exit,
    required this.risk,
    required this.manage,
    required this.nogo,
    required this.mind,
    required this.review,
    required this.screenshots,
  });

  final String id;
  final String name;
  final String thesis;
  final List<StrategyProfileRow> profile;
  final List<String> checklist;
  final List<String> entry;
  final List<String> exit;
  final List<String> risk;
  final List<String> manage;
  final List<String> nogo;
  final List<String> mind;
  final List<String> review;
  final List<StrategyScreenshot> screenshots;

  String get displayName => name.trim().isEmpty ? 'Untitled strategy' : name.trim();

  List<String> ruleList(String key) => switch (key) {
        'entry' => entry,
        'exit' => exit,
        'risk' => risk,
        'manage' => manage,
        'nogo' => nogo,
        'mind' => mind,
        'review' => review,
        _ => const [],
      };

  Strategy copyWithRule(String key, List<String> items) => Strategy(
        id: id,
        name: name,
        thesis: thesis,
        profile: profile,
        checklist: checklist,
        entry: key == 'entry' ? items : entry,
        exit: key == 'exit' ? items : exit,
        risk: key == 'risk' ? items : risk,
        manage: key == 'manage' ? items : manage,
        nogo: key == 'nogo' ? items : nogo,
        mind: key == 'mind' ? items : mind,
        review: key == 'review' ? items : review,
        screenshots: screenshots,
      );

  Strategy copyWith({
    String? name,
    String? thesis,
    List<StrategyProfileRow>? profile,
    List<String>? checklist,
    List<StrategyScreenshot>? screenshots,
  }) =>
      Strategy(
        id: id,
        name: name ?? this.name,
        thesis: thesis ?? this.thesis,
        profile: profile ?? this.profile,
        checklist: checklist ?? this.checklist,
        entry: entry,
        exit: exit,
        risk: risk,
        manage: manage,
        nogo: nogo,
        mind: mind,
        review: review,
        screenshots: screenshots ?? this.screenshots,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'thesis': thesis,
        'profile': [for (final r in profile) r.toJson()],
        'checklist': checklist,
        'entry': entry,
        'exit': exit,
        'risk': risk,
        'manage': manage,
        'nogo': nogo,
        'mind': mind,
        'review': review,
        'screenshots': [for (final s in screenshots) s.toJson()],
      };
}

class WatchTrigger {
  const WatchTrigger({required this.t, this.d = false});
  final String t;
  final bool d;
  WatchTrigger copyWith({String? t, bool? d}) => WatchTrigger(t: t ?? this.t, d: d ?? this.d);
  Map<String, dynamic> toJson() => {'t': t, 'd': d};
}

class WatchNote {
  const WatchNote({required this.id, required this.at, required this.text});
  final String id;
  final String at;
  final String text;
  Map<String, dynamic> toJson() => {'id': id, 'at': at, 'text': text};
}

const List<String> kWatchSessions = ['Pre-market', 'In market', 'After hours', 'Long-term'];
const List<String> kWatchStatuses = ['Watching', 'Planned', 'Entered', 'Exited', 'Passed'];
const List<String> kWatchBiases = ['Bullish', 'Bearish', 'Neutral'];
const List<String> kWatchCatalysts = ['None', 'News', 'Earnings', 'Breakout', 'Halt', 'High volume'];

class WatchItem {
  const WatchItem({
    required this.id,
    required this.symbol,
    required this.session,
    required this.status,
    required this.bias,
    required this.catalyst,
    required this.entry,
    required this.exit,
    required this.stop,
    required this.target,
    required this.reviewDate,
    required this.thesis,
    required this.triggers,
    required this.notes,
    required this.screenshots,
    required this.pinned,
    required this.reminderOn,
    required this.reminderDate,
    required this.reminderTime,
    required this.reminderNote,
    required this.reminderFiredFor,
    required this.createdAt,
  });

  final String id;
  final String symbol;
  final String session;
  final String status;
  final String bias;
  final String catalyst;
  final String entry;
  final String exit;
  final String stop;
  final String target;
  final String reviewDate;
  final String thesis;
  final List<WatchTrigger> triggers;
  final List<WatchNote> notes;
  final List<String> screenshots;
  final bool pinned;
  final bool reminderOn;
  final String reminderDate;
  final String reminderTime;
  final String reminderNote;
  final String reminderFiredFor;
  final String createdAt;

  WatchItem copyWith({
    String? symbol,
    String? session,
    String? status,
    String? bias,
    String? catalyst,
    String? entry,
    String? exit,
    String? stop,
    String? target,
    String? reviewDate,
    String? thesis,
    List<WatchTrigger>? triggers,
    List<WatchNote>? notes,
    List<String>? screenshots,
    bool? pinned,
    bool? reminderOn,
    String? reminderDate,
    String? reminderTime,
    String? reminderNote,
    String? reminderFiredFor,
  }) =>
      WatchItem(
        id: id,
        symbol: symbol ?? this.symbol,
        session: session ?? this.session,
        status: status ?? this.status,
        bias: bias ?? this.bias,
        catalyst: catalyst ?? this.catalyst,
        entry: entry ?? this.entry,
        exit: exit ?? this.exit,
        stop: stop ?? this.stop,
        target: target ?? this.target,
        reviewDate: reviewDate ?? this.reviewDate,
        thesis: thesis ?? this.thesis,
        triggers: triggers ?? this.triggers,
        notes: notes ?? this.notes,
        screenshots: screenshots ?? this.screenshots,
        pinned: pinned ?? this.pinned,
        reminderOn: reminderOn ?? this.reminderOn,
        reminderDate: reminderDate ?? this.reminderDate,
        reminderTime: reminderTime ?? this.reminderTime,
        reminderNote: reminderNote ?? this.reminderNote,
        reminderFiredFor: reminderFiredFor ?? this.reminderFiredFor,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'symbol': symbol,
        'session': session,
        'status': status,
        'bias': bias,
        'catalyst': catalyst,
        'entry': entry,
        'exit': exit,
        'stop': stop,
        'target': target,
        'reviewDate': reviewDate,
        'thesis': thesis,
        'triggers': [for (final t in triggers) t.toJson()],
        'notes': [for (final n in notes) n.toJson()],
        'screenshots': screenshots,
        'pinned': pinned,
        'reminderOn': reminderOn,
        'reminderDate': reminderDate,
        'reminderTime': reminderTime,
        'reminderNote': reminderNote,
        'reminderFiredFor': reminderFiredFor,
        'createdAt': createdAt,
      };
}

class DeviceInfo {
  const DeviceInfo({required this.id, required this.name, required this.platform});
  final String id;
  final String name;
  final String platform;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'platform': platform};
}

class BootstrapData {
  const BootstrapData({
    required this.mode,
    required this.appVersion,
    required this.dataDir,
    required this.journal,
    required this.settings,
    required this.strategies,
    required this.watchlist,
    required this.device,
  });
  final String mode;
  final String appVersion;
  final String dataDir;
  final JournalData journal;
  final Settings settings;
  final List<Strategy> strategies;
  final List<WatchItem> watchlist;
  final DeviceInfo device;
}

class TransferResult {
  const TransferResult({
    required this.ok,
    this.canceled = false,
    required this.trades,
    this.strategies = 0,
    this.watchlist = 0,
    required this.screenshots,
    required this.skipped,
    required this.message,
    this.journal,
    this.settings,
    this.strategiesData,
    this.watchlistData,
  });
  final bool ok;
  final bool canceled;
  final int trades;
  final int strategies;
  final int watchlist;
  final int screenshots;
  final int skipped;
  final String message;
  final JournalData? journal;
  final Settings? settings;
  final List<Strategy>? strategiesData;
  final List<WatchItem>? watchlistData;
}

class ShotBytes {
  const ShotBytes({required this.bytes, required this.ext});
  final Uint8List bytes;
  final String ext;
  String get mime => switch (ext) {
        'png' => 'image/png',
        'jpg' => 'image/jpeg',
        'webp' => 'image/webp',
        _ => 'application/octet-stream',
      };
}

class ExportFile {
  const ExportFile({required this.path, required this.bytes});
  final String path;
  final Uint8List bytes;
}

class ToastState {
  const ToastState({required this.id, required this.message, required this.tone});
  final int id;
  final String message;
  final String tone;
}

class JumpRequest {
  const JumpRequest({required this.date, required this.nonce});
  final String date;
  final int nonce;
}

class ImportOutcome {
  const ImportOutcome({
    required this.trades,
    this.strategies = 0,
    this.watchlist = 0,
    required this.screenshots,
    required this.skipped,
    required this.message,
    required this.ok,
  });
  final int trades;
  final int strategies;
  final int watchlist;
  final int screenshots;
  final int skipped;
  final String message;
  final bool ok;
}

// ------------------------------------------------------------------ helpers

String pickOption(List<String> list, Object? value, String fallback) =>
    value is String && list.contains(value) ? value : fallback;

Strategy blankStrategy(String name) => Strategy(
      id: 'strategy_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      thesis: '',
      profile: [for (final key in kDefaultProfileKeys) StrategyProfileRow(k: key, v: '')],
      checklist: const [],
      entry: const [],
      exit: const [],
      risk: const [],
      manage: const [],
      nogo: const [],
      mind: const [],
      review: const [],
      screenshots: [for (final caption in kStrategyShotSlots) StrategyScreenshot(url: '', caption: caption)],
    );

String strategyName(Strategy strategy) => strategy.displayName;

List<({String n, String t})> numberedItems(List<String> items) {
  final out = <({String n, String t})>[];
  for (final raw in items) {
    final t = raw.trim();
    if (t.isEmpty) continue;
    out.add((n: (out.length + 1).toString().padLeft(2, '0'), t: t));
  }
  return out;
}

