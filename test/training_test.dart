import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/store.dart';

void main() {
  test('Повторы 1, 3, 7, 30 дней, ранний ответ и сброс', () {
    final start = DateTime(2027, 1, 31);
    var r = PuzzleRepeat.answer(null, false, start);
    expect(r!.due, '2027-02-01');
    expect(PuzzleRepeat.answer(r, true, start), same(r));
    for (final days in [3, 7, 30]) {
      final day = parseDay(r!.due);
      r = PuzzleRepeat.answer(r, true, day);
      expect(parseDay(r!.due).difference(day).inDays, days);
      expect(PuzzleRepeat.answer(r, false, day)!.stage, 0);
    }
    expect(PuzzleRepeat.answer(r, true, parseDay(r!.due)), isNull);
  });

  test('За одну задачу рейтинг меняется один раз, за свои позиции и спринт — никогда', () {
    final s = Store.instance;
    const p = PuzzleItem('test', '', [], 900, ['fork']);
    s.recordPuzzle(p, false);
    final rating = s.puzzleRating;
    expect(rating, lessThan(900));
    s.recordPuzzle(p, true);
    s.recordPuzzle(const PuzzleItem('my:a:2', '', [], 0, ['myMistake']), true);
    s.recordPuzzle(const PuzzleItem('speed', '', [], 1200, ['pin']), true, rated: false);
    expect(s.puzzleRating, rating);
    expect(s.themeStats['fork']!.attempts, 1);
    expect(s.puzzleRepeats.containsKey(p.id), isTrue);
  });
}
