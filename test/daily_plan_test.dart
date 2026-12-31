import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/daily_plan.dart';
import 'package:gmsigma/data/assets_db.dart';
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/main.dart';
import 'package:gmsigma/screens/home.dart';
import 'package:gmsigma/store.dart';
import 'package:material_ui/material_ui.dart';

const _fen = 'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = Store.instance;
  final now = DateTime(2027, 4, 10, 9);
  setUpAll(() async {
    Store.overrideDir = Directory.systemTemp.createTempSync('gmsigma_plan').path;
    await s.load();
    await AssetsDb.instance.load();
  });
  setUp(s.resetState);

  test('Пустой профиль: один блок задач по рейтингу на все минуты', () {
    for (final m in [5, 10, 20]) {
      final p = buildPlan(s, m, now);
      expect(p.blocks.single.kind, BlockKind.practice);
      expect(p.blocks.single.count, m);
      expect(p.blocks.single.why, contains('Истории пока нет'));
    }
  });

  test('Профиль с историей: повторы, свои ошибки, дебюты и тема, не больше заданного времени', () {
    s.puzzleRepeats = {for (var i = 0; i < 6; i++) 'r$i': const PuzzleRepeat(0, '2027-04-09')};
    s.myPuzzles = [for (var i = 0; i < 5; i++) 'my:g:$i,$_fen,f8c5 f1b5,0,myMistake'];
    s.cards = {for (var i = 0; i < 4; i++) 'c$i': SrsCard(fen: 'f$i', uci: 'e2e4', san: 'e4', label: '', due: '2020-01-01')};
    s.mistakeTags = {'hanging': 3};
    final p = buildPlan(s, 10, now);
    expect(p.blocks.map((b) => b.kind), [BlockKind.repeats, BlockKind.mistakes, BlockKind.openings, BlockKind.theme]);
    expect(p.blocks.map((b) => b.count).reduce((a, b) => a + b), 10);
    expect(p.blocks[3].theme, 'hangingPiece');
    expect(buildPlan(s, 5, now).blocks.any((b) => b.kind == BlockKind.openings), isFalse);
  });

  test('Прогресс блока, пропуск и досрочное завершение переживают сохранение', () {
    final p = buildPlan(s, 5, now);
    final b = p.current!;
    final session = sessionFor(b, {}, (item, ok) {
      b.done++;
      if (ok) b.solved++;
    });
    final first = session.next()!;
    session.answer(first, true);
    expect([b.done, b.solved], [1, 1]);
    final again = DailyPlan.fromJson(p.toJson())!;
    expect(again.current!.done, 1);
    expect(sessionFor(again.current!, {}, (_, _) {}).limit, 4);
    again.current!.skipped = true;
    expect(again.complete, isTrue);
    final early = buildPlan(s, 10, now)..ended = true;
    expect(DailyPlan.fromJson(early.toJson())!.complete, isTrue);
    expect(DailyPlan.fromJson({'day': 'x', 'b': []}), isNull); // повреждённый план не открывается
  });

  test('Общий набор позиций: одна позиция не повторяется в разных блоках', () {
    s.myPuzzles = ['my:a:1,$_fen,f8c5 f1b5,0,myMistake', 'my:b:3,$_fen,f8c5 f1b5,0,myMistake'];
    final shared = <String>{};
    final mine = sessionFor(PlanBlock(BlockKind.mistakes, 2, ''), shared, (_, _) {});
    expect(mine.next()!.fen, _fen);
    expect(mine.next(), isNull);
  });

  testWidgets('Главная: план одним нажатием, пропуск блока, досрочное завершение и итоги', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    s.resetState();
    await t.pumpWidget(const MaterialApp(home: HomeScreen()));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('План на сегодня'), findsOneWidget);
    await t.tap(find.text('5 мин'));
    await t.pump();
    await t.tap(find.text('Начать'));
    await t.pumpAndSettle();
    expect(find.text('План на 5 минут'), findsOneWidget);
    expect(find.textContaining('Истории пока нет'), findsOneWidget);
    await t.tap(find.text('Закончить на сегодня'));
    await t.pump();
    expect(find.text('Занятие закончено'), findsOneWidget);
    expect(s.planDoneDay, dayKey(DateTime.now()));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Итоги'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Блок плана: ответ учитывается в счётчике задачи и в плане сразу', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    s.resetState();
    // Полное приложение: оно перерисовывается на каждое сохранение Store, как на телефоне.
    await t.pumpWidget(const ChessApp());
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('5 мин'));
    await t.pump();
    await t.tap(find.text('Начать'));
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.textContaining('Начать:'));
    await t.pump(const Duration(milliseconds: 500));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(seconds: 1)); // ход соперника в задаче
    await t.tap(find.text('Решение'));
    await t.pump();
    expect(find.textContaining('Ошибок 1'), findsOneWidget);
    expect(DailyPlan.fromJson(s.plan)!.blocks.first.done, 1);
    await t.pageBack();
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('Задачи по рейтингу · 1/5'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
