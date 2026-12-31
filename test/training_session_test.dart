import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/data/assets_db.dart';
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/screens/puzzles.dart';
import 'package:gmsigma/store.dart';
import 'package:material_ui/material_ui.dart';

const _fen = 'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = Store.instance;

  setUpAll(() async {
    Store.overrideDir = Directory.systemTemp.createTempSync('gmsigma_training').path;
    await s.load();
    await AssetsDb.instance.load();
  });

  setUp(() {
    s.resetState();
    clock = DateTime.now;
  });

  test('Пустая история: 10 разных позиций около рейтинга', () {
    s.puzzleRating = 1000;
    final session = PuzzleSession(null, mode: TrainingMode.personal);
    final fens = <String>{};
    for (var i = 0; i < 10; i++) {
      final p = session.next()!;
      expect(fens.add(p.fen), isTrue);
      expect((p.rating - session.target).abs(), lessThanOrEqualTo(150));
      session.answer(p, true);
    }
    expect(session.next(), isNull);
    expect(session.own, 0);
  });

  test('Одна позиция из двух партий попадает в сессию один раз', () {
    s.myPuzzles = ['my:a:b:5,$_fen,f8c5 f1b5,0,myMistake', 'my:c:7,$_fen,f8c5 f1b5,0,myMistake'];
    final session = PuzzleSession(myMistakeTheme);
    final first = session.next()!;
    expect(first.themes, contains(myMistakeTheme));
    session.answer(first, false);
    expect(session.next(), isNull);
    expect(session.own, 1);
  });

  test('Источник своей задачи с двоеточиями в id партии', () {
    s.imported = [
      SavedGame(id: 'chesscom:https://x/1', date: DateTime(2027), sans: ['e4', 'e5', 'Nf3'], userWhite: true),
    ];
    final src = s.puzzleSource('my:chesscom:https://x/1:2');
    expect(src?.ply, 2);
    expect(src?.review, isNull); // старый разбор без кэша открывается
    expect(s.puzzleSource('my:chesscom:https://x/1:9'), isNull);
  });

  test('Задача дня не меняется после изменения рейтинга', () {
    clock = () => DateTime(2027, 3, 4, 9);
    s.puzzleRating = 800;
    final morning = dailyPuzzle()!;
    s.puzzleRating = 1400;
    expect(dailyPuzzle()!.id, morning.id);
    clock = () => DateTime(2027, 3, 5, 9);
    dailyPuzzle();
    expect(s.dailyPinDay, '2027-03-05');
  });

  test('Повторы по сроку идут первыми в «Повторении»', () {
    clock = () => DateTime(2027, 5, 10);
    final p = AssetsDb.instance.puzzles.first;
    s.puzzleRepeats[p.id] = const PuzzleRepeat(0, '2027-05-09');
    final session = PuzzleSession(null, mode: TrainingMode.review);
    expect(session.next()!.id, p.id);
    expect(session.repeats, 1);
    expect(session.next(), isNull);
  });

  test('Старая резервная копия без новых полей восстанавливается', () async {
    await s.restoreBackup('{"app":"gmsigma","version":1,"state":{"puzzleRating":1111,"solvedPuzzles":["x"]}}');
    expect(s.puzzleRating, 1111);
    expect(s.puzzleRepeats, isEmpty);
    expect(s.dailyPinDay, isNull);
    s.puzzleRepeats['y'] = const PuzzleRepeat(1, '2027-01-02');
    s.dailyPinDay = '2027-01-01';
    final text = s.exportBackup();
    s.resetState();
    await s.restoreBackup(text);
    expect(s.puzzleRepeats['y']!.stage, 1);
    expect(s.dailyPinDay, '2027-01-01');
  });

  testWidgets('Спринт без ответов заканчивается понятным итогом', (t) async {
    var now = DateTime(2027, 2, 1, 12);
    clock = () => now;
    await t.pumpWidget(MaterialApp(home: PuzzleScreen(session: PuzzleSession(null, mode: TrainingMode.sprint))));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('Спринт · 3:00'), findsOneWidget);
    now = now.add(const Duration(minutes: 3, seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('Время вышло'), findsOneWidget);
    expect(s.sprintBest, 0);
    expect(s.puzzleRatingHistory, isEmpty);
  });
}
