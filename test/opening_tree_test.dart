import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/analysis.dart';
import 'package:gmsigma/chess.dart';
import 'package:gmsigma/data/repertoire.dart';
import 'package:gmsigma/import.dart' show posKey;
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/opening_tree.dart';
import 'package:gmsigma/store.dart';

String key(List<String> sans) => posKey(replaySans(null, sans).last);

SavedGame game(List<String> sans, {bool white = true, List<MoveClass>? classes}) => SavedGame(
  id: 'g${sans.join()}',
  date: DateTime(2027),
  sans: sans,
  userWhite: white,
  review: classes == null ? null : [for (final c in classes) PlyReview(0, null, c, '', const []).toJson()],
);

void main() {
  final white = buildTree(builtinLines, true);
  final black = buildTree(builtinLines, false);

  test('Белые: из начальной позиции 1.e4 и 1.d4 с объяснением', () {
    final first = white[key([])]!.map((m) => m.san).toSet();
    expect(first, containsAll(['e4', 'd4']));
    expect(white[key([])]!.every((m) => m.why.isNotEmpty), isTrue);
    expect(white[key(['e4', 'e5', 'Nf3', 'Nc6'])]!.map((m) => m.san), contains('Bc4'));
  });

  test('Чёрные: перестановка 1.d4 e6 2.e4 склеивается с французской', () {
    final viaD4 = black[key(['d4', 'e6', 'e4'])]!;
    expect(key(['d4', 'e6', 'e4']), key(['e4', 'e6', 'd4']));
    final d5 = viaD4.firstWhere((m) => m.san == 'd5');
    expect(d5.lines, contains('d4-e4'));
    expect(d5.lines.any((id) => id.startsWith('fr-')), isTrue);
  });

  test('Своя ветка попадает в дерево, встроенные id не меняются', () {
    const custom = RepLine('custom-ruy', 'Испанская', '3.Сb5', true, [
      RepMove('e4', ''), RepMove('e5', ''), RepMove('Nf3', ''), RepMove('Nc6', ''), RepMove('Bb5', 'Давим на коня c6.'),
    ], custom: true);
    final tree = buildTree([...builtinLines, custom], true);
    final moves = tree[key(['e4', 'e5', 'Nf3', 'Nc6'])]!;
    expect(moves.map((m) => m.san), containsAll(['Bc4', 'Bb5']));
    expect(moves.firstWhere((m) => m.san == 'e4', orElse: () => moves.first).lines, isNotEmpty);
    expect(tree[key([])]!.firstWhere((m) => m.san == 'e4').why, isNotEmpty); // объяснение встроенной линии сохранено
    expect(builtinLines.map((l) => l.id).toSet().length, builtinLines.length);
  });

  test('3.Сb5 вместо 3.Сc4 — отклонение; ошибкой его делает только оценка', () {
    final sans = ['e4', 'e5', 'Nf3', 'Nc6', 'Bb5', 'a6'];
    final plain = firstDeviation(game(sans), white)!;
    expect(plain.ply, 4);
    expect(plain.played, 'Bb5');
    expect(plain.expected, contains('Bc4'));
    expect(plain.byUser, isTrue);
    expect(plain.verdict, contains('после разбора'));
    final good = firstDeviation(game(sans, classes: List.filled(6, MoveClass.good)), white)!;
    expect(good.verdict, contains('без потери'));
    final bad = firstDeviation(game(sans, classes: [...List.filled(4, MoveClass.good), MoveClass.mistake, MoveClass.good]), white)!;
    expect(bad.verdict, contains('Ошибка'));
  });

  test('Отклонение соперника и партия по репертуару', () {
    final opp = firstDeviation(game(['e4', 'g5']), white)!;
    expect(opp.byUser, isFalse);
    expect(firstDeviation(game(['e4', 'e5', 'Nf3', 'Nc6', 'Bc4']), white), isNull);
    expect(firstDeviation(game(['e4', 'e6', 'd4', 'Nc6'], white: false), black)!.byUser, isTrue);
  });

  test('Частота позиций считает партию один раз и только своим цветом', () {
    final f = gameFrequency([
      game(['e4', 'e5', 'Nf3']),
      game(['e4', 'c5']),
      game(['d4', 'd5'], white: false),
    ], true);
    expect(f[key(['e4'])], 2);
    expect(f[key(['d4'])], isNull);
  });
}
