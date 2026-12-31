import 'dart:math' as math;

import 'chess.dart';
import 'engine.dart';
import 'logic.dart';

/// Разбор одного полухода.
class PlyReview {
  final int evalWhite; // оценка после хода с точки зрения белых
  final String? bestUci; // лучший ход в позиции до хода
  final MoveClass cls;
  final String text; // простое объяснение
  final List<String> tags; // hanging, missedMate, missedWin, opening, endgame
  final double? accuracy;
  const PlyReview(this.evalWhite, this.bestUci, this.cls, this.text, this.tags, [this.accuracy]);

  Map<String, dynamic> toJson() => {'e': evalWhite, 'b': bestUci, 'c': cls.index, 'x': text, 't': tags, 'a': accuracy};
  static PlyReview fromJson(Map<String, dynamic> j) => PlyReview(
        j['e'] as int? ?? 0,
        j['b'] as String?,
        MoveClass.values[(j['c'] as int? ?? 0).clamp(0, MoveClass.values.length - 1)],
        j['x'] as String? ?? '',
        (j['t'] as List? ?? []).cast<String>(),
        (j['a'] as num?)?.toDouble(),
      );
}

/// Оценка позиции с точки зрения стороны, которая ходит, и лучшая линия.
class PosEval {
  final int score;
  final int? mate;
  final List<String> pv;
  final int? second;
  const PosEval(this.score, this.mate, this.pv, {this.second});

  bool get onlyGoodMove => second != null && score >= -60 &&
      winningChances(score) - winningChances(second!) >= 0.35;

}

typedef Evaluator = Future<PosEval> Function(Position pos);

/// Оценка через Stockfish с обработкой конца партии.
Evaluator stockfishEvaluator({int depth = 11, int multiPv = 1}) => (Position pos) async {
      if (pos.isCheckmate) return const PosEval(-10000, 0, []);
      if (pos.isStalemate || pos.isInsufficientMaterial) return const PosEval(0, null, []);
      final r = await Stockfish.instance.search(pos.fen, SearchLimits(depth: depth, multiPv: multiPv));
      final t = r.top;
      if (t == null) throw StateError('Движок не вернул оценку позиции');
      return PosEval(t.score, t.mate, t.pv.isEmpty && r.bestMove != null ? [r.bestMove!] : t.pv,
          second: r.lines.length > 1 && r.lines[1].depth == t.depth ? r.lines[1].score : null);
    };

/// Разбор партии: n+1 оценок для n ходов.
Future<List<PlyReview>> analyseGame(
  List<Position> positions,
  List<String> sans,
  Evaluator eval, {
  void Function(int done, int total)? onProgress,
  bool Function()? cancelled,
  bool Function(int ply)? isBook,
}) async {
  final evals = <PosEval>[];
  for (var i = 0; i < positions.length; i++) {
    if (cancelled?.call() ?? false) throw StateError('cancelled');
    evals.add(await eval(positions[i]));
    onProgress?.call(i + 1, positions.length);
  }
  final out = <PlyReview>[];
  for (var i = 0; i < sans.length && i + 1 < positions.length; i++) {
    out.add(reviewPly(positions[i], positions[i + 1], sans[i], evals[i], evals[i + 1], i, book: isBook?.call(i) ?? false));
  }
  return out;
}

// Считаем жертву только при принятии в линии движка и без немедленного возврата материала.
bool _sacrifice(Position before, Position after, String uci, PosEval reply) {
  final to = parseUci(uci)?.to;
  if (to == null || (pieceValue[after.board.roleAt(to)] ?? 0) < 3 ||
      !hangingPieces(after, before.turn).contains(to) || reply.pv.isEmpty) {
    return false;
  }
  int balance(Position p) => material(p, before.turn) - material(p, after.turn);
  var pos = after;
  for (final code in reply.pv.take(2)) {
    final move = parseUci(code);
    if (move == null || !pos.isLegal(move) || (pos == after && move.to != to)) return false;
    pos = pos.play(move);
  }
  return balance(before) - balance(pos) >= 2 && (reply.pv.length >= 2 || pos.isGameOver);
}

/// Классификация и объяснение одного хода.
/// [book] — ход из каталога дебютов: ошибкой не считается.
PlyReview reviewPly(Position before, Position after, String san, PosEval eBefore, PosEval eAfter, int plyIndex,
    {bool book = false}) {
  final mover = before.turn;
  final scoreBefore = eBefore.score; // за ходившего
  final scoreAfter = -eAfter.score; // за ходившего
  final best = eBefore.pv.isEmpty ? null : eBefore.pv.first;
  final playedUci = uciOfSan(before, san);
  final evalWhite = after.turn == Side.white ? eAfter.score : -eAfter.score;

  var cls = classifyMove(scoreBefore, scoreAfter);
  final top = best != null && best == playedUci;
  final drop = math.max(0.0, winningChances(scoreBefore) - winningChances(scoreAfter));
  // Локальная метрика 0–100. Потеря 10 процентных пунктов даёт около 67 баллов.
  final accuracy = book || top ? 100.0 : 100 * math.exp(-2 * drop);
  if (book) {
    cls = MoveClass.book;
  } else if (top) {
    if (scoreAfter >= -50 && scoreBefore < 400 && _sacrifice(before, after, best, eAfter)) {
      cls = MoveClass.brilliant;
    } else {
      cls = eBefore.onlyGoodMove ? MoveClass.great : MoveClass.best;
    }
  } else if (eBefore.mate != null && eBefore.mate! > 0 && (eAfter.mate ?? 0) < 0) {
    cls = MoveClass.excellent;
  } else if (cls == MoveClass.good) {
    if (eAfter.onlyGoodMove && scoreAfter >= -50 && !after.isCheck) {
      cls = MoveClass.tricky;
    } else if (scoreBefore - scoreAfter <= 20) {
      cls = MoveClass.excellent;
    }
  } else if (scoreBefore >= 150 && scoreAfter.abs() <= 60) {
    cls = MoveClass.miss;
  }
  if (!cls.isError) {
    final explanation = switch (cls) {
      MoveClass.book => 'Ход есть в каталоге дебютов.',
      MoveClass.brilliant => 'Жертва фигуры оправдана. После взятия позиция остаётся как минимум близкой к равной.',
      MoveClass.great => 'По оценке движка второй вариант заметно хуже.',
      MoveClass.tricky => 'У соперника только один сильный ответ по оценке движка.',
      MoveClass.best => 'Первый выбор движка.',
      MoveClass.excellent => 'Оценка близка к лучшему продолжению.',
      _ => 'Ход сохраняет шансы в позиции.',
    };
    return PlyReview(evalWhite, best, cls, explanation, const [], accuracy);
  }

  final tags = <String>[];
  final parts = <String>[];
  final bestSan = best == null ? null : sanOf(before, best);

  // Что плохого в сыгранном ходе: лучший ответ соперника.
  final reply = eAfter.pv.isEmpty ? null : parseUci(eAfter.pv.first);
  if (eAfter.mate != null && eAfter.mate! > 0) {
    parts.add('После ${ruSan(san)} у соперника мат в ${eAfter.mate} ход${_plural(eAfter.mate!)}.');
  } else if (reply != null && after.isLegal(reply)) {
    final victim = after.board.pieceAt(reply.to);
    final replySan = sanOf(after, reply.uci) ?? '';
    if (victim != null && victim.color == mover) {
      parts.add('Соперник отвечает ${ruSan(replySan)} и забирает ${roleRuAcc[victim.role]}.');
      tags.add('hanging');
    } else {
      parts.add('Сильный ответ соперника: ${ruSan(replySan)}.');
    }
  }
  final to = parseUci(playedUci ?? '')?.to;
  if (to != null && hangingPieces(after, mover).contains(to) && !tags.contains('hanging')) {
    parts.add('${_cap(roleRu[after.board.roleAt(to)] ?? 'фигура')} на ${to.name} остаётся под ударом без защиты.');
    tags.add('hanging');
  }

  // Что давал лучший ход.
  if (bestSan != null) {
    final bm = parseUci(best!)!;
    final captured = before.board.pieceAt(bm.to);
    if (eBefore.mate != null && eBefore.mate! > 0) {
      parts.add('Был мат в ${eBefore.mate} ход${_plural(eBefore.mate!)}: ${ruSan(bestSan)}.');
      tags.add('missedMate');
    } else if (captured != null && captured.color != mover) {
      parts.add('Лучше ${ruSan(bestSan)} — забрать ${roleRuAcc[captured.role]}.');
      if (scoreBefore - scoreAfter > 150) tags.add('missedWin');
    } else if (bestSan.endsWith('+')) {
      parts.add('Лучше ${ruSan(bestSan)} — с шахом.');
    } else {
      parts.add('Лучше ${ruSan(bestSan)}.');
    }
  }
  if (plyIndex < 20) tags.add('opening');
  if (material(before, Side.white) + material(before, Side.black) <= 26) tags.add('endgame');

  return PlyReview(evalWhite, best, cls, parts.join(' '), tags, accuracy);
}

String _plural(int n) {
  final m10 = n % 10, m100 = n % 100;
  if (m10 == 1 && m100 != 11) return '';
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return 'а';
  return 'ов';
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Задачи из своих ошибок: позиция перед ходом соперника, затем его ход и лучший ответ.
/// Формат строки — как у задач Lichess в assets: id,fen,ходы,рейтинг,темы.
List<String> mistakePuzzleLines(String gameId, List<Position> positions, List<String> sans, List<PlyReview> review, Side userSide) {
  final out = <String>[];
  for (var i = 1; i < review.length && i < positions.length; i++) {
    final r = review[i];
    if (positions[i].turn != userSide || !r.cls.trainable || r.bestUci == null) continue;
    final prev = uciOfSan(positions[i - 1], sans[i - 1]);
    if (prev == null) continue;
    out.add('my:$gameId:$i,${positions[i - 1].fen},$prev ${r.bestUci},0,myMistake');
  }
  return out;
}

const mistakeTagsRu = {
  'hanging': 'Зевки фигур',
  'missedMate': 'Упущенный мат',
  'missedWin': 'Упущенное взятие',
  'opening': 'Ошибки в дебюте (первые 10 ходов)',
  'endgame': 'Ошибки в эндшпиле',
};
