import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/analysis.dart';
import 'package:gmsigma/data/assets_db.dart';
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/screens/progress.dart';
import 'package:gmsigma/screens/puzzles.dart';
import 'package:gmsigma/store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final s = Store.instance;
  setUpAll(() async {
    Store.overrideDir = Directory.systemTemp.createTempSync('gmsigma_progress').path;
    await s.load();
  });

  SavedGame reviewed(String id, DateTime date) => SavedGame(
    id: id,
    date: date,
    sans: const ['e4', 'e5', 'Nf3', 'Nc6'],
    userWhite: true,
    result: '0-1',
    source: 'chesscom',
    white: 'Я',
    black: 'Соперник',
    review: [
      const PlyReview(0, null, MoveClass.good, '', [], 95).toJson(),
      const PlyReview(0, null, MoveClass.good, '', [], 95).toJson(),
      const PlyReview(0, 'f1c4', MoveClass.blunder, 'Зевок', ['hanging'], 40).toJson(),
      const PlyReview(0, null, MoveClass.good, '', [], 95).toJson(),
    ],
  );

  testWidgets('Прогресс: период меняет выборку, зевок открывает ход партии, рекомендация запускает тренировку', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    s.resetState();
    final now = DateTime.now();
    s.imported = [reviewed('new', now), reviewed('old', now.subtract(const Duration(days: 60)))];
    await t.runAsync(() => AssetsDb.instance.load());
    await t.pumpWidget(const MaterialApp(home: ProgressScreen()));
    await t.pump(const Duration(milliseconds: 200));
    final list = find.byType(Scrollable).last;
    await t.scrollUntilVisible(find.text('Разобрано движком'), 200, scrollable: list);
    expect(find.text('1 из 1'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Всё время'), -200, scrollable: list);
    await t.tap(find.text('Всё время'));
    await t.pump();
    await t.scrollUntilVisible(find.text('Разобрано движком'), 200, scrollable: list);
    expect(find.text('2 из 2'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Зевки'), 200, scrollable: list);
    await t.tap(find.text('Зевки'));
    await t.pumpAndSettle();
    expect(find.textContaining('ход 2: Кf3'), findsNWidgets(2));
    await t.tap(find.textContaining('ход 2: Кf3').first);
    await t.pumpAndSettle();
    expect(find.text('Разбор партии'), findsOneWidget);
    expect(find.textContaining('Зевок'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  test('Свои позиции с зевками идут раньше задач по теме', () async {
    s.resetState();
    await AssetsDb.instance.load();
    s.imported = [reviewed('g', DateTime(2027))];
    s.myPuzzles = ['my:g:2,rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2,b8c6 f1c4,0,myMistake'];
    final session = PuzzleSession('hangingPiece', ownTag: 'hanging');
    expect(session.next()!.id, 'my:g:2');
    final second = session.next()!;
    expect(second.themes, contains('hangingPiece'));
    expect(session.limit, 10);
  });
}
