import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/analysis.dart';
import 'package:gmsigma/import.dart' show mergeImported;
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/stats.dart';
import 'package:gmsigma/store.dart';

Map<String, dynamic> ply(MoveClass c, {double? acc = 90, List<String> tags = const []}) =>
    PlyReview(0, 'e2e4', c, '', tags, acc).toJson();

SavedGame game(String id, DateTime d, String result, {bool white = true, String source = 'chesscom', List<Map<String, dynamic>>? review}) =>
    SavedGame(id: id, date: d, sans: const ['e4', 'e5', 'Nf3', 'Nc6'], userWhite: white, result: result, source: source, review: review);

void main() {
  final now = DateTime(2027, 3, 31, 18);
  final s = Store.instance;

  setUp(() => s.resetState());

  test('Контрольный набор: счётчики, точность по стадиям и частоты на разобранную партию', () {
    s.imported = [
      // Белые: ход 0 и 2 — свои. Зевок с потерей фигуры, точность 90 и 50.
      game('a', DateTime(2027, 3, 30), '1-0', review: [
        ply(MoveClass.good), ply(MoveClass.good), ply(MoveClass.blunder, acc: 50, tags: ['hanging']), ply(MoveClass.good),
      ]),
      // Чёрные: свои ходы 1 и 3. Старый разбор без точности и упущенный мат.
      game('b', DateTime(2027, 3, 20), '0-1', white: false, review: [
        ply(MoveClass.good), ply(MoveClass.good, acc: null), ply(MoveClass.good), ply(MoveClass.mistake, acc: 70, tags: ['missedMate']),
      ]),
      game('c', DateTime(2026, 12, 1), '1/2-1/2'), // без разбора
    ];
    s.games = [game('a', DateTime(2027, 3, 30), '1-0')]; // дубль id не считается
    final all = gameStats(filterGames(s, const StatsFilter(), now), (_) => 'Итальянская');
    expect([all.games, all.wins, all.draws, all.losses, all.reviewed], [3, 2, 1, 0, 2]);
    expect(all.phases['Дебют']!.n, 3); // ход без точности не учтён как ноль
    expect(all.phases['Дебют']!.value, closeTo((90 + 50 + 70) / 3, 1e-9));
    expect(all.blunders.length, 1);
    expect(all.materialLosses.single.ply, 2);
    expect(all.missedMates.single.game.id, 'b');
    expect(all.rate(all.blunders), .5);
    expect(all.byOpening['Итальянская']!.games, 3);

    final week = gameStats(filterGames(s, const StatsFilter(days: 7), now), (_) => '');
    expect(week.games, 1);
    final black = gameStats(filterGames(s, const StatsFilter(white: false), now), (_) => '');
    expect([black.games, black.wins], [1, 1]);
    expect(filterGames(s, const StatsFilter(source: 'bot'), now), isEmpty);
  });

  test('События задач: первая попытка, повторение и подсказка разделены', () {
    const p = PuzzleItem('p1', '', [], 900, ['fork']);
    s.recordPuzzle(p, false, hint: true, today: DateTime(2027, 3, 1));
    s.recordPuzzle(p, false, today: DateTime(2027, 3, 2)); // ошибка после тренировки
    s.recordPuzzle(p, true, today: DateTime(2027, 3, 3));
    s.recordPuzzle(const PuzzleItem('p2', '', [], 900, ['pin']), true, today: DateTime(2027, 3, 30));
    final st = puzzleStats(s.puzzleEvents, const StatsFilter(), now);
    expect([st.first, st.firstSolved, st.repeats, st.repeatsSolved, st.hints], [2, 1, 2, 1, 1]);
    expect(st.returning, {'p1'});
    expect(puzzleStats(s.puzzleEvents, const StatsFilter(days: 7), now).first, 1);
  });

  test('Пустой профиль получает базовую тренировку, зевки — свои позиции', () {
    final empty = recommendations(s, GameStats(), PuzzleStats(), dueCards: 0);
    expect(empty.single.action, RecAction.personal);
    final g = GameStats()..reviewed = 2;
    final ref = (game: game('x', now, '0-1'), ply: 0);
    g.materialLosses.addAll([ref, ref]);
    g.missedMates.add(ref);
    final recs = recommendations(s, g, PuzzleStats(), dueCards: 4);
    expect(recs.map((r) => r.action), [RecAction.ownHanging, RecAction.ownMate, RecAction.openings]);
  });

  test('Повторный импорт не дублирует партию и дополняет рейтинг сайта', () {
    expect(mergeImported(s, [game('i', now, '1-0')]), 1);
    expect(mergeImported(s, [game('i', now, '1-0')..userRating = 1046]), 0);
    expect(s.imported.single.userRating, 1046);
    expect(SavedGame.fromJson(s.imported.single.toJson()).userRating, 1046);
    expect(SavedGame.fromJson(game('old', now, '1-0').toJson()).userRating, isNull);
  });
}
