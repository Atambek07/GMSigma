import 'dart:io' show Directory, File;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/analysis.dart';
import 'package:gmsigma/chess.dart' hide File;
import 'package:gmsigma/data/assets_db.dart';
import 'package:gmsigma/data/lessons.dart';
import 'package:gmsigma/data/repertoire.dart';
import 'package:gmsigma/engine.dart';
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/screens/analysis_board.dart';
import 'package:gmsigma/store.dart';

void main() {
  group('Репертуар', () {
    for (final line in builtinLines) {
      test('${line.id}: все ходы легальны, 6–9 ходов, у каждого есть «зачем»', () {
        Position pos = Chess.initial;
        for (final m in line.moves) {
          final mv = pos.parseSan(m.san);
          expect(mv, isNotNull, reason: '${line.id}: ${m.san} в ${pos.fen}');
          pos = pos.play(mv!);
          expect(m.why, isNotEmpty);
        }
        final fullMoves = (line.moves.length + 1) ~/ 2;
        expect(fullMoves, inInclusiveRange(6, 9), reason: line.id);
      });
    }
    test('id вариантов уникальны', () {
      expect(builtinLines.map((l) => l.id).toSet().length, builtinLines.length);
    });
  });

  test('Позиции уроков — корректные FEN', () {
    for (final l in lessons) {
      for (final p in l.parts) {
        if (p.fen != null) expect(() => posFromFen(p.fen), returnsNormally, reason: '${l.id}: ${p.fen}');
        for (final san in p.task) {
          expect(uciOfSan(posFromFen(p.fen), san), isNotNull, reason: '${l.id}: $san');
        }
      }
    }
  });

  group('Интервальные повторения', () {
    final today = DateTime(2026, 12, 23);
    test('ошибка → завтра, затем 3 дня, неделя, месяц', () {
      final c = newMistakeCard(fen: 'f', uci: 'e2e4', san: 'e4', label: 'x', today: today);
      expect(c.due, '2026-12-24');
      expect(c.isDue(today), isFalse);
      expect(c.isDue(DateTime(2026, 12, 24)), isTrue);
      c.answer(true, DateTime(2026, 12, 24));
      expect(c.due, '2026-12-27');
      c.answer(true, DateTime(2026, 12, 27));
      expect(c.due, '2027-01-03');
      c.answer(true, DateTime(2027, 1, 3));
      expect(c.due, '2027-02-02');
      c.answer(false, DateTime(2027, 2, 2));
      expect(c.due, '2027-02-03');
      expect(c.lapses, 1);
      expect(c.stage, 0);
    });
    test('сериализация', () {
      final c = newMistakeCard(fen: 'f', uci: 'e2e4', san: 'e4', label: 'x', why: 'w', today: today);
      final d = SrsCard.fromJson(c.toJson());
      expect(d.id, c.id);
      expect(d.due, c.due);
      expect(d.why, 'w');
    });
  });

  test('Эло', () {
    expect(eloUpdate(900, 900, 1), 916);
    expect(eloUpdate(900, 900, 0), 884);
    expect(eloUpdate(900, 900, 0.5), 900);
  });

  test('Серия дней', () {
    final t = DateTime(2026, 12, 23);
    expect(currentStreak({}, t), 0);
    expect(currentStreak({'2026-12-23', '2026-12-22', '2026-12-20'}, t), 2);
    expect(currentStreak({'2026-12-22', '2026-12-21'}, t), 2); // сегодня ещё не занимался
    expect(currentStreak({'2026-12-21'}, t), 0);
  });

  test('Классификация ходов', () {
    expect(classifyMove(50, 30), MoveClass.good);
    expect(classifyMove(0, -60), MoveClass.inaccuracy);
    expect(classifyMove(0, -120), MoveClass.mistake);
    expect(classifyMove(0, -200), MoveClass.blunder);
    expect(classifyMove(900, 700), MoveClass.good); // при большом перевесе мелкие потери не важны
    expect(classifyMove(60, 10), MoveClass.good); // шум движка в дебюте
  });

  test('Висящие фигуры и SAN по-русски', () {
    // Белый конь на e5 атакован пешкой d6 и не защищён.
    final pos = posFromFen('rnbqkbnr/ppp2ppp/3p4/4N3/8/8/PPPPPPPP/RNBQKB1R w KQkq - 0 3');
    expect(hangingPieces(pos, Side.white), [Square.e5]);
    expect(ruSan('Nxe5+'), 'Кxe5+');
    expect(ruSan('O-O'), '0-0');
    expect(uciOfSan(Chess.initial, 'Nf3'), 'g1f3');
    final castle = posFromFen('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    expect(uciOfSan(castle, 'O-O'), 'e1g1');
    expect(sanOf(castle, 'e1c1'), 'O-O-O');
  });

  test('Разбор: зевок фигуры объясняется', () {
    // 1.e4 e5 2.Nf3 Nc6 3.Nxe5?? — движок: до хода +30, после хода −300, ответ Кxe5.
    final before = posFromFen('r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3');
    final after = before.play(before.parseSan('Nxe5')!);
    final r = reviewPly(before, after, 'Nxe5', const PosEval(30, null, ['f1b5']), const PosEval(300, null, ['c6e5']), 4);
    expect(r.cls, MoveClass.blunder);
    expect(r.text, contains('забирает коня'));
    expect(r.text, contains('Сb5'));
    expect(r.tags, contains('hanging'));
  });

  test('Каталог дебютов и задачи из assets', () {
    final db = AssetsDb.instance;
    db.loadOpenings(File('assets/data/openings.tsv').readAsStringSync());
    expect(db.nameFor(['d4', 'd5', 'c4', 'e6', 'Nc3'])?.name, startsWith("Queen's Gambit Declined"));
    expect(db.nameFor(['e4', 'e6', 'd4', 'd5', 'e5'])?.name, contains('French Defense'));
    expect(db.isBook(['d4', 'd5', 'c4', 'e6'], 1), isTrue);
    expect(db.isBook(['d4', 'd5', 'c4', 'e6'], 4), isTrue);
    expect(db.isBook(['d4', 'd5', 'Bh6'], 3), isFalse);
    final before = Chess.initial, after = before.play(before.parseSan('d4')!);
    expect(reviewPly(before, after, 'd4', const PosEval(80, null, ['e2e4']), const PosEval(-10, null, []), 0, book: true).cls,
        MoveClass.book);
    final puzzles = File('assets/data/puzzles.csv').readAsLinesSync().map(PuzzleItem.parse).whereType<PuzzleItem>().toList();
    expect(puzzles.length, greaterThan(3000));
    for (final p in puzzles.take(200)) {
      expect(posFromFen(p.fen).isLegal(parseUci(p.moves.first)!), isTrue, reason: p.id);
    }
    final picked = pickPuzzle(puzzles, 900, theme: 'fork', seed: 1)!;
    expect(picked.themes, contains('fork'));
    expect((picked.rating - 900).abs(), lessThanOrEqualTo(100));
  });

  test('Движок Stockfish (бинарник для ПК, если есть)', () async {
    final bin = File('${Directory.current.path}/tools/stockfish-host');
    if (!bin.existsSync()) {
      markTestSkipped('tools/stockfish-host не найден');
      return;
    }
    Stockfish.overridePath = bin.path;
    final r = await Stockfish.instance.search(Chess.initial.fen, const SearchLimits(depth: 8));
    expect(r.bestMove, isNotNull);
    expect(Chess.initial.isLegal(parseUci(r.bestMove!)!), isTrue);
    final evaluate = stockfishEvaluator(depth: 8, multiPv: 2);
    expect((await evaluate(Chess.initial)).second, isNotNull);
    const sans = ['f3', 'e5', 'g4', 'Qh4#'];
    final review = await analyseGame(replaySans(null, sans), sans, evaluate);
    expect(review.last.evalWhite, -10000);
    expect(review.last.accuracy, 100);
    expect(review[2].cls, MoveClass.blunder);
    // Мат в 1: Фxf7#.
    final mate = await Stockfish.instance
        .search('r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4', const SearchLimits(depth: 6));
    expect(mate.bestMove, 'h5f7');
    expect(mate.top?.mate, 1);
    // Ограничение силы принимается.
    final weak = await Stockfish.instance.search(Chess.initial.fen, const SearchLimits(depth: 1, skill: 0));
    expect(weak.bestMove, isNotNull);
  });

  test('Задачи из моих ошибок: ход соперника + лучший ответ, только мои ошибки', () {
    final sans = ['e4', 'e5', 'Nf3', 'Nc6', 'Nxe5'];
    final positions = replaySans(null, sans);
    PlyReview ok() => const PlyReview(0, null, MoveClass.good, '', []);
    final review = [ok(), ok(), ok(), ok(), const PlyReview(-300, 'f1b5', MoveClass.blunder, 'x', ['hanging'])];
    final lines = mistakePuzzleLines('g1', positions, sans, review, Side.white);
    expect(lines, ['my:g1:4,${positions[3].fen},b8c6 f1b5,0,myMistake']);
    final p = PuzzleItem.parse(lines.first)!;
    expect(posFromFen(p.fen).isLegal(parseUci(p.moves[0])!), isTrue);
    expect(posFromFen(p.fen).play(parseUci(p.moves[0])!).isLegal(parseUci(p.moves[1])!), isTrue);
    // Ошибки соперника задачами не становятся.
    expect(mistakePuzzleLines('g1', positions, sans, review, Side.black), isEmpty);
  });

  test('Ввод FEN и PGN для доски анализа', () {
    final f = parseFenOrPgn('r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3')!;
    expect(f.$2, isEmpty);
    expect(f.$1.turn, Side.white);
    final g = parseFenOrPgn('[Event "x"]\n\n1. d4 d5 2. c4 {[%clk 0:10:00]} e6 3. Nc3 *')!;
    expect(g.$2, ['d4', 'd5', 'c4', 'e6', 'Nc3']);
    expect(parseFenOrPgn('чепуха'), isNull);
  });
  test('Резервная копия: экспорт → восстановление, чужой файл отклоняется', () async {
    Store.overrideDir = Directory.systemTemp.createTempSync('gmsigma_backup').path;
    final s = Store.instance;
    await s.load();
    s.puzzleRating = 1234;
    s.lessonsRead.add('x-lesson');
    s.lessonsDone.add('x-done');
    final backup = s.exportBackup();
    s.puzzleRating = 500;
    s.lessonsRead.clear();
    await s.restoreBackup(backup);
    expect(s.puzzleRating, 1234);
    expect(s.lessonsRead, contains('x-lesson'));
    expect(s.lessonsDone, contains('x-done'));
    expect(() => s.restoreBackup('{"foo": 1}'), throwsFormatException);
    expect(s.puzzleRating, 1234);
  });
}
