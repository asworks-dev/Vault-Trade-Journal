// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import '../models/models.dart';
import 'format.dart';

class AggregateStats {
  const AggregateStats({
    required this.net,
    required this.grossWin,
    required this.grossLoss,
    required this.wins,
    required this.losses,
    required this.breakeven,
    required this.count,
    required this.winRate,
    required this.profitFactor,
    required this.avgWin,
    required this.avgLoss,
  });

  final double net;
  final double grossWin;
  final double grossLoss;
  final int wins;
  final int losses;
  final int breakeven;
  final int count;
  final double winRate;
  final double? profitFactor;
  final double avgWin;
  final double avgLoss;
}

AggregateStats aggregate(List<Trade> trades) {
  var grossWin = 0.0;
  var grossLoss = 0.0;
  var wins = 0;
  var losses = 0;
  var breakeven = 0;
  var net = 0.0;

  for (final trade in trades) {
    final pnl = tradePnl(trade);
    net += pnl;
    if (pnl > 0.004) {
      wins += 1;
      grossWin += pnl;
    } else if (pnl < -0.004) {
      losses += 1;
      grossLoss += pnl.abs();
    } else {
      breakeven += 1;
    }
  }

  final decided = wins + losses;
  return AggregateStats(
    net: net,
    grossWin: grossWin,
    grossLoss: grossLoss,
    wins: wins,
    losses: losses,
    breakeven: breakeven,
    count: trades.length,
    winRate: decided > 0 ? wins / decided * 100 : 0,
    profitFactor: grossLoss > 0 ? grossWin / grossLoss : null,
    avgWin: wins > 0 ? grossWin / wins : 0,
    avgLoss: losses > 0 ? grossLoss / losses : 0,
  );
}

class DayStats {
  DayStats({
    required this.date,
    required this.net,
    required this.wins,
    required this.losses,
    required this.breakeven,
    required this.count,
  });

  final String date;
  double net;
  int wins;
  int losses;
  int breakeven;
  int count;
}

Map<String, DayStats> byDay(List<Trade> trades) {
  final map = <String, DayStats>{};
  for (final trade in trades) {
    final pnl = tradePnl(trade);
    final current = map.putIfAbsent(
      trade.date,
      () => DayStats(date: trade.date, net: 0, wins: 0, losses: 0, breakeven: 0, count: 0),
    );
    current.net += pnl;
    current.count += 1;
    if (pnl > 0.004) {
      current.wins += 1;
    } else if (pnl < -0.004) {
      current.losses += 1;
    } else {
      current.breakeven += 1;
    }
  }
  return map;
}

/// [month] is 1-based (January = 1).
List<Trade> tradesForMonth(List<Trade> trades, int year, int month) {
  final prefix = '$year-${month.toString().padLeft(2, '0')}';
  return trades.where((trade) => trade.date.startsWith(prefix)).toList();
}

String factorLabel(AggregateStats stats) {
  if (stats.profitFactor == null) return stats.grossWin > 0 ? '∞' : '—';
  return stats.profitFactor!.toStringAsFixed(2);
}
