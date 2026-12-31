import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/analysis.dart';
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/opening_tree.dart';
import 'package:gmsigma/stats.dart';
import 'package:gmsigma/store.dart';

/// Замер на большой истории: 1000 разобранных партий по 60 полуходов.
void main() {
  test('Статистика 1000 разобранных партий считается быстро', () {
    const line = ['e4', 'e5', 'Nf3', 'Nc6', 'Bc4', 'Bc5', 'c3', 'Nf6', 'd3', 'd6', 'O-O', 'O-O', 'Re1', 'a6', 'a4', 'Ba7',
      'h3', 'h6', 'Nbd2', 'Re8', 'Nf1', 'Be6', 'Bxe6', 'Rxe6', 'Ng3', 'd5', 'exd5', 'Nxd5', 'Qb3', 'Qd7'];
    final s = Store.instance..resetState();
    s.imported = [
      for (var i = 0; i < 1000; i++)
        SavedGame(
          id: 'g$i',
          date: DateTime(2026, 1, 1).add(Duration(hours: i)),
          sans: line,
          userWhite: i.isEven,
          result: '1-0',
          source: 'chesscom',
          review: [for (var p = 0; p < line.length; p++) PlyReview(0, 'e2e4', MoveClass.good, '', const ['opening'], 90).toJson()],
        ),
    ];
    int ms(void Function() f) {
      final sw = Stopwatch()..start();
      f();
      return sw.elapsedMilliseconds;
    }
    late GameStats st;
    final first = ms(() => st = gameStats(filterGames(s, const StatsFilter(), DateTime(2027)), (_) => 'Итальянская'));
    final again = ms(() => st = gameStats(filterGames(s, const StatsFilter(white: true), DateTime(2027)), (_) => ''));
    final freqFirst = ms(() => gameFrequency(s.imported, true));
    final freqAgain = ms(() => gameFrequency(s.imported, true));
    // ignore: avoid_print
    print('PERF stats first=${first}ms again=${again}ms freq first=${freqFirst}ms again=${freqAgain}ms');
    expect(st.reviewed, 500);
    expect(st.phases['Дебют']!.n, 500 * 10); // по 10 своих ходов в первых 20 полуходах
    expect(again, lessThan(first));
  });
}
