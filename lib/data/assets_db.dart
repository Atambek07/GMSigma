import 'package:flutter/services.dart';

import '../logic.dart';

/// Статистика партий мастеров для одного хода.
class MasterMove {
  final String san;
  final int white, draws, black;
  const MasterMove(this.san, this.white, this.draws, this.black);
  int get total => white + draws + black;
}

class OpeningName {
  final String eco;
  final String name;
  final List<String> sans;
  const OpeningName(this.eco, this.name, this.sans);
}

/// Каталог дебютов lichess-org/chess-openings (CC0) и подборка задач Lichess (CC0) из assets.
class AssetsDb {
  AssetsDb._();
  static final AssetsDb instance = AssetsDb._();

  List<OpeningName> openings = [];
  final Map<String, OpeningName> _bySans = {};
  List<PuzzleItem> puzzles = [];
  /// Ходы мастеров по позиции; ключ — SAN от начальной позиции через пробел.
  final Map<String, List<MasterMove>> masters = {};
  Future<void>? _loading;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final tsv = await rootBundle.loadString('assets/data/openings.tsv');
    loadOpenings(tsv);
    final csv = await rootBundle.loadString('assets/data/puzzles.csv');
    puzzles = [for (final l in csv.split('\n')) ?PuzzleItem.parse(l.trim())];
    loadMasters(await rootBundle.loadString('assets/data/masters.tsv'));
  }

  void loadOpenings(String tsv) {
    openings = [];
    _bySans.clear();
    for (final line in tsv.split('\n')) {
      final p = line.split('\t');
      if (p.length < 3) continue;
      final o = OpeningName(p[0], p[1], p[2].trim().split(' '));
      openings.add(o);
      _bySans[p[2].trim()] = o;
    }
  }

  void loadMasters(String tsv) {
    masters.clear();
    for (final line in tsv.split('\n')) {
      final p = line.split('\t');
      if (p.length < 2) continue;
      masters[p[0]] = [
        for (final m in p[1].split(';'))
          if (m.split(':') case [final san, final w, final d, final b])
            MasterMove(san, int.tryParse(w) ?? 0, int.tryParse(d) ?? 0, int.tryParse(b) ?? 0),
      ];
    }
  }

  /// Название по самому длинному совпадающему началу партии.
  OpeningName? nameFor(List<String> sans) {
    for (var n = sans.length < 40 ? sans.length : 40; n > 0; n--) {
      final o = _bySans[sans.take(n).join(' ')];
      if (o != null) return o;
    }
    return null;
  }

  /// Первые [n] ходов партии точно совпадают с позицией из каталога (книжный ход).
  bool isBook(List<String> sans, int n) => n <= sans.length && _bySans.containsKey(sans.take(n).join(' '));

  List<OpeningName> search(String q) {
    final s = q.toLowerCase().trim();
    if (s.isEmpty) return const [];
    return openings.where((o) => o.name.toLowerCase().contains(s) || o.eco.toLowerCase() == s).take(60).toList();
  }
}
