import 'analysis.dart';
import 'chess.dart';
import 'data/repertoire.dart';
import 'import.dart' show posKey;
import 'logic.dart';
import 'store.dart';

/// Ход дерева репертуара: одинаковые позиции из разных вариантов склеиваются (перестановки ходов).
class TreeMove {
  final String san;
  final String uci;
  String why;
  final Set<String> lines = {};
  TreeMove(this.san, this.uci, this.why);
}

/// Ключ позиции → продолжения из всех вариантов за [white], включая ходы соперника.
Map<String, List<TreeMove>> buildTree(List<RepLine> lines, bool white) {
  final tree = <String, List<TreeMove>>{};
  for (final l in lines.where((l) => l.white == white)) {
    Position pos = Chess.initial;
    for (final m in l.moves) {
      final uci = uciOfSan(pos, m.san);
      if (uci == null) break;
      final moves = tree.putIfAbsent(posKey(pos), () => []);
      var node = moves.where((t) => t.uci == uci).firstOrNull;
      if (node == null) moves.add(node = TreeMove(m.san, uci, m.why));
      if (node.why.isEmpty) node.why = m.why;
      node.lines.add(l.id);
      pos = pos.play(parseUci(uci)!);
    }
  }
  return tree;
}

/// Сколько партий игрока за этот цвет прошло через каждую позицию (не больше раза на партию).
// Ключи позиций партии считаются один раз: ходы партии не меняются (кэш привязан к списку ходов).
final _keys = Expando<Set<String>>();

Map<String, int> gameFrequency(Iterable<SavedGame> games, bool white, {int plies = 24}) {
  final out = <String, int>{};
  for (final g in games.where((g) => g.userWhite == white && g.startFen == null && g.source != 'local')) {
    final keys = plies == 24
        ? _keys[g.sans] ??= {for (final p in replaySans(null, g.sans.take(24).toList())) posKey(p)}
        : {for (final p in replaySans(null, g.sans.take(plies).toList())) posKey(p)};
    for (final key in keys) {
      out[key] = (out[key] ?? 0) + 1;
    }
  }
  return out;
}

/// Первое расхождение партии с деревом репертуара.
class Deviation {
  final int ply; // индекс полухода в партии
  final String played;
  final List<String> expected;
  final bool byUser;
  final MoveClass? cls; // из кэша разбора; null — партия не разобрана
  const Deviation(this.ply, this.played, this.expected, this.byUser, this.cls);

  /// Отклонение от репертуара не обязательно ошибка: решает только оценка движка.
  String get verdict => !byUser
      ? 'Соперник сыграл не по вашему репертуару.'
      : cls == null
      ? 'Оценка появится после разбора партии движком.'
      : cls!.isError
      ? '${moveClassRu[cls]}: ход теряет оценку.'
      : 'Отклонение без потери оценки — ход тоже играбелен.';
}

Deviation? firstDeviation(SavedGame g, Map<String, List<TreeMove>> tree) {
  if (g.startFen != null) return null;
  final positions = replaySans(null, g.sans);
  final userSide = g.userWhite ? Side.white : Side.black;
  for (var i = 0; i < positions.length - 1; i++) {
    final moves = tree[posKey(positions[i])];
    if (moves == null) return null;
    final played = uciOfSan(positions[i], g.sans[i]);
    if (moves.any((m) => m.uci == played)) continue;
    final review = g.review;
    final cls = review != null && i < review.length ? PlyReview.fromJson(review[i]).cls : null;
    return Deviation(i, g.sans[i], [for (final m in moves) m.san], positions[i].turn == userSide, cls);
  }
  return null;
}
