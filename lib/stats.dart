import 'analysis.dart';
import 'chess.dart';
import 'logic.dart';
import 'store.dart';

/// Фильтр «Моего прогресса»: период в днях (null — вся история), цвет и источник партий.
class StatsFilter {
  final int? days;
  final bool? white;
  final String? source; // 'bot' — против движка, 'import' — загруженные; null — все
  const StatsFilter({this.days, this.white, this.source});

  bool inPeriod(DateTime d, DateTime now) =>
      days == null || !d.isBefore(DateTime(now.year, now.month, now.day).subtract(Duration(days: days! - 1)));
}

/// Где встретилась ошибка: чтобы открыть партию на нужном ходу.
typedef GameRef = ({SavedGame game, int ply});

class PhaseAccuracy {
  double sum = 0;
  int n = 0;
  double? get value => n == 0 ? null : sum / n;
}

class OpeningResult {
  int games = 0;
  double score = 0;
}

class GameStats {
  int games = 0, wins = 0, draws = 0, losses = 0;
  int reviewed = 0; // только они дают движковые показатели
  final phases = {'Дебют': PhaseAccuracy(), 'Миттельшпиль': PhaseAccuracy(), 'Эндшпиль': PhaseAccuracy()};
  final byOpening = <String, OpeningResult>{};
  final blunders = <GameRef>[];
  final missedMates = <GameRef>[];
  final materialLosses = <GameRef>[];

  /// Частота на одну разобранную партию; null без выборки.
  double? rate(List<GameRef> list) => reviewed == 0 ? null : list.length / reviewed;
}

/// Партии без повторов по id: одна партия не учитывается дважды после импорта или восстановления копии.
List<SavedGame> filterGames(Store s, StatsFilter f, DateTime now) {
  final byId = <String, SavedGame>{};
  for (final g in [...s.games, ...s.imported]) {
    // Из двух копий одной партии берём разобранную.
    if (byId[g.id]?.review == null) byId[g.id] = g;
  }
  return [
    for (final g in byId.values)
      // Игра вдвоём и розыгрыши позиций не входят в личную статистику партий.
      if (g.userScore != null &&
          g.source != 'local' &&
          g.startFen == null &&
          f.inPeriod(g.date, now) &&
          (f.white == null || g.userWhite == f.white) &&
          (f.source == null || (f.source == 'bot') == (g.source == 'bot')))
        g,
  ];
}

/// Итоги одной разобранной партии. Кэш привязан к самому списку разбора: новый разбор — новый расчёт.
class _GameSummary {
  final phases = <String, (double, int)>{};
  final blunders = <int>[], missedMates = <int>[], materialLosses = <int>[];
}

final _summaries = Expando<_GameSummary>();

_GameSummary _summary(SavedGame g, List<Map<String, dynamic>> review) => _summaries[review] ??= () {
  final out = _GameSummary();
  final positions = replaySans(g.startFen, g.sans);
  final userSide = g.userWhite ? Side.white : Side.black;
  for (var i = 0; i < review.length && i < positions.length - 1; i++) {
    if (positions[i].turn != userSide) continue;
    final r = PlyReview.fromJson(review[i]);
    // Неизвестная точность старого разбора не равна нулю: такие ходы пропускаем.
    if (r.accuracy != null) {
      final endgame = material(positions[i], Side.white) + material(positions[i], Side.black) <= 26;
      final phase = endgame ? 'Эндшпиль' : i < 20 ? 'Дебют' : 'Миттельшпиль';
      final (sum, n) = out.phases[phase] ?? (0.0, 0);
      out.phases[phase] = (sum + r.accuracy!, n + 1);
    }
    if (r.cls == MoveClass.blunder) out.blunders.add(i);
    if (r.tags.contains('missedMate')) out.missedMates.add(i);
    if (r.cls.trainable && r.tags.contains('hanging')) out.materialLosses.add(i);
  }
  return out;
}();

GameStats gameStats(List<SavedGame> games, String Function(SavedGame) openingOf) {
  final st = GameStats();
  for (final g in games) {
    final score = g.userScore!;
    st.games++;
    if (score == 1) st.wins++;
    if (score == 0.5) st.draws++;
    if (score == 0) st.losses++;
    final o = st.byOpening.putIfAbsent(openingOf(g), OpeningResult.new);
    o.games++;
    o.score += score;
    final review = g.review;
    if (review == null) continue;
    st.reviewed++;
    final sum = _summary(g, review);
    for (final e in sum.phases.entries) {
      st.phases[e.key]!
        ..sum += e.value.$1
        ..n += e.value.$2;
    }
    st.blunders.addAll([for (final i in sum.blunders) (game: g, ply: i)]);
    st.missedMates.addAll([for (final i in sum.missedMates) (game: g, ply: i)]);
    st.materialLosses.addAll([for (final i in sum.materialLosses) (game: g, ply: i)]);
  }
  return st;
}

/// Задачи за период по датированным событиям (они пишутся с версии 1.8.0).
class PuzzleStats {
  int first = 0, firstSolved = 0;
  int repeats = 0, repeatsSolved = 0;
  int hints = 0;
  /// Задачи, где после тренировки снова ошиблись: ошибка на повторении.
  final returning = <String>{};
}

PuzzleStats puzzleStats(List<Map<String, dynamic>> events, StatsFilter f, DateTime now) {
  final st = PuzzleStats();
  for (final e in events) {
    final day = DateTime.tryParse(e['d'] as String? ?? '');
    if (day == null || !f.inPeriod(day, now)) continue;
    final ok = e['ok'] == true;
    if (e['h'] == true) st.hints++;
    if (e['f'] == true) {
      st.first++;
      if (ok) st.firstSolved++;
    } else if (e['r'] == true) {
      st.repeats++;
      if (ok) {
        st.repeatsSolved++;
      } else {
        st.returning.add(e['id'] as String);
      }
    }
  }
  return st;
}

enum RecAction { ownHanging, ownMate, weakTheme, personal, openings, review }

class Recommendation {
  final String title;
  final String why;
  final RecAction action;
  final String? theme;
  const Recommendation(this.title, this.why, this.action, {this.theme});
}

/// До трёх рекомендаций из своих данных; без истории — базовая тренировка.
List<Recommendation> recommendations(Store s, GameStats g, PuzzleStats p, {required int dueCards}) {
  final out = <Recommendation>[];
  final losses = g.rate(g.materialLosses);
  if (losses != null && g.materialLosses.length >= 2 && losses >= 0.5) {
    out.add(Recommendation(
      'Не терять фигуры',
      'Потери материала в ${g.materialLosses.length} случаях на ${g.reviewed} разобранных партий. '
          'Сначала свои позиции с зевками, затем похожие задачи по рейтингу.',
      RecAction.ownHanging,
    ));
  }
  if (g.missedMates.isNotEmpty) {
    out.add(Recommendation(
      'Видеть мат',
      'Упущенный мат — ${g.missedMates.length} раз на ${g.reviewed} разобранных партий. Задачи «Мат в 1 и 2 хода».',
      RecAction.ownMate,
      theme: 'mateIn2',
    ));
  }
  final weak = s.themeStats.entries.where((e) => e.value.attempts >= 3).toList()
    ..sort((a, b) => (a.value.solved / a.value.attempts).compareTo(b.value.solved / b.value.attempts));
  if (weak.isNotEmpty && weak.first.value.solved < weak.first.value.attempts * .7) {
    final e = weak.first;
    out.add(Recommendation(
      'Тема: ${puzzleThemesRu[e.key] ?? e.key}',
      'Решено ${e.value.solved} из ${e.value.attempts} с первой попытки — самая слабая тема.',
      RecAction.weakTheme,
      theme: e.key,
    ));
  }
  if (p.returning.isNotEmpty || s.duePuzzles > 0) {
    out.add(Recommendation(
      'Повторить ошибки',
      p.returning.isNotEmpty
          ? '${p.returning.length} задач снова решены неверно после тренировки. Повторение закрепит их.'
          : 'На сегодня ${s.duePuzzles} задач по расписанию повторов.',
      RecAction.review,
    ));
  }
  if (dueCards > 0) {
    out.add(Recommendation('Повторить дебюты', 'Позиций из репертуара на сегодня — $dueCards.', RecAction.openings));
  }
  if (out.isEmpty) {
    out.add(const Recommendation(
      'Тренировка для вас',
      'Данных пока мало: начните с 10 задач около своего рейтинга. Разбор партий добавит персональные советы.',
      RecAction.personal,
    ));
  }
  return out.take(3).toList();
}
