import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/analysis.dart';
import 'package:gmsigma/chess.dart';
import 'package:gmsigma/logic.dart';

void main() {
  test('Старые номера классов сохранены, тренируем только ошибки и упущения', () {
    for (final c in [MoveClass.good, MoveClass.inaccuracy, MoveClass.mistake, MoveClass.blunder].asMap().entries) {
      expect(PlyReview.fromJson({'c': c.key}).cls, c.value);
    }
    expect(MoveClass.values.where((c) => c.trainable), [MoveClass.mistake, MoveClass.blunder, MoveClass.miss]);
    expect(moveClassMark.keys, unorderedEquals(MoveClass.values));
    expect(moveClassRu.keys, unorderedEquals(MoveClass.values));
  });

  test('Оценка за ходившего, единственный ход, ловушка и упущение', () {
    final p = Chess.initial;
    final next = p.play(p.parseSan('e4')!);
    PlyReview check(PosEval a, PosEval b) => reviewPly(p, next, 'e4', a, b, 0);
    const equal = PosEval(0, null, ['e7e5']);
    const other = PosEval(0, null, ['d2d4']);
    expect(check(const PosEval(0, null, ['e2e4']), equal).cls, MoveClass.best);
    expect(check(const PosEval(0, null, ['e2e4'], second: -300), equal).cls, MoveClass.great);
    expect(check(other, equal).cls, MoveClass.excellent);
    expect(check(other, const PosEval(0, null, ['e7e5'], second: -300)).cls, MoveClass.tricky);
    final miss = check(const PosEval(220, null, ['d2d4']), equal);
    expect(miss.cls, MoveClass.miss);
    expect(miss.accuracy, lessThan(60));
    expect(PlyReview.fromJson(miss.toJson()).accuracy, miss.accuracy);
    final black = reviewPly(next, next.play(next.parseSan('c5')!), 'c5', equal, const PosEval(350, null, []), 1);
    expect(black.cls, MoveClass.blunder);
    expect(black.evalWhite, 350);
  });

  test('Жертва коня требует подтверждения движком и принятия', () {
    final p = replaySans(null, ['e4', 'e5', 'Nf3', 'Nc6']).last;
    final next = p.play(p.parseSan('Nxe5')!);
    MoveClass check(int score, List<String> pv) =>
        reviewPly(p, next, 'Nxe5', const PosEval(50, null, ['f3e5']), PosEval(score, null, pv), 4).cls;
    expect(check(-50, ['c6e5', 'd2d4']), MoveClass.brilliant);
    expect(check(300, ['c6e5', 'd2d4']), isNot(MoveClass.brilliant));
    expect(check(-50, ['d7d6', 'e5c6']), isNot(MoveClass.brilliant));
  });
}
