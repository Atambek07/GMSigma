import 'chess.dart';
import 'engine.dart';

/// Стиль соперника: выбор между ходами почти равной силы, а не ослабление движка.
enum BotStyle {
  balanced('Классик', 'Лучший ход движка'),
  attacker('Атакующий', 'Из равноценных ходов выбирает шахи, взятия и ходы вперёд'),
  solid('Позиционный', 'Из равноценных ходов выбирает спокойные: развитие, рокировку, защиту');

  final String label;
  final String about;
  const BotStyle(this.label, this.about);
}

/// Допустимая потеря оценки ради стиля: на сильных уровнях меньше, чтобы стиль не вёл к грубым ошибкам.
int styleTolerance(int level) => level >= 8 ? 20 : level >= 6 ? 35 : 60;

/// Ход из [lines] (MultiPV, лучшая первая) с учётом стиля. Берутся только линии не хуже лучшей на [tolerance].
String? pickStyled(Position pos, List<EngineLine> lines, BotStyle style, int tolerance) {
  final valid = lines.where((l) => l.pv.isNotEmpty).toList();
  if (valid.isEmpty) return null;
  final best = valid.first;
  if (style == BotStyle.balanced || best.mate != null) return best.pv.first;
  final near = valid.where((l) => l.mate == null && best.score - l.score <= tolerance).toList();
  int flavour(EngineLine l) {
    final m = parseUci(l.pv.first);
    if (m is! NormalMove || !pos.isLegal(m)) return -100;
    final after = pos.play(m);
    final capture = pos.board.pieceAt(m.to) != null;
    final forward = (m.to.rank.value - m.from.rank.value) * (pos.turn == Side.white ? 1 : -1);
    final enemyHalf = pos.turn == Side.white ? m.to.rank.value >= 4 : m.to.rank.value <= 3;
    final attack = (after.isCheck ? 3 : 0) + (capture ? 2 : 0) + (forward > 0 ? 1 : 0) + (enemyHalf ? 1 : 0) +
        attackedBy(after, m.to).length;
    final castle = pos.board.roleAt(m.from) == Role.king && (m.to.file.value - m.from.file.value).abs() > 1 ||
        (pos.board.roleAt(m.from) == Role.king && pos.board.bySide(pos.turn).has(m.to));
    final quiet = (capture ? 0 : 2) + (after.isCheck ? 0 : 1) + (castle ? 3 : 0) + (forward <= 0 ? 1 : 0);
    return style == BotStyle.attacker ? attack : quiet;
  }
  near.sort((a, b) {
    final f = flavour(b).compareTo(flavour(a));
    return f != 0 ? f : b.score.compareTo(a.score);
  });
  return near.first.pv.first;
}
