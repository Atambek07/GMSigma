import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/bot_style.dart';
import 'package:gmsigma/chess.dart';
import 'package:gmsigma/engine.dart';

EngineLine line(String uci, int cp, {int? mate}) => EngineLine(cp: cp, mate: mate, pv: [uci], depth: 10);

void main() {
  // Итальянская: у белых есть спокойные c3/d3, рокировка и острое Кg5.
  final pos = posFromFen('r1bqk1nr/pppp1ppp/2n5/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4');
  final lines = [line('c2c3', 40), line('e1g1', 35), line('f3g5', 30), line('b2b4', -60)];

  test('Стиль меняет выбор только среди равноценных ходов', () {
    expect(pickStyled(pos, lines, BotStyle.balanced, 60), 'c2c3');
    expect(pickStyled(pos, lines, BotStyle.attacker, 60), 'f3g5');
    expect(pickStyled(pos, lines, BotStyle.solid, 60), 'e1g1');
  });

  test('На сильном уровне ход хуже лучшего больше допуска не выбирается ни одним стилем', () {
    final strong = [line('c2c3', 40), line('e1g1', 25), line('f3g5', 5), line('b2b4', -60)];
    for (final style in BotStyle.values) {
      expect(pickStyled(pos, strong, style, styleTolerance(10)), isIn(['c2c3', 'e1g1']));
    }
  });

  test('Мат не меняется на стильный ход, пустой ответ — null', () {
    expect(pickStyled(pos, [line('d1h5', 0, mate: 3), line('f3g5', 30)], BotStyle.solid, 60), 'd1h5');
    expect(pickStyled(pos, const [], BotStyle.attacker, 60), isNull);
  });
}
