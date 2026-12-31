import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/board.dart';
import 'package:gmsigma/data/assets_db.dart';
import 'package:gmsigma/screens/play.dart';
import 'package:gmsigma/stats.dart';
import 'package:gmsigma/store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final s = Store.instance;
  setUpAll(() async {
    Store.overrideDir = Directory.systemTemp.createTempSync('gmsigma_play').path;
    await s.load();
  });

  Future<void> open(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    await t.runAsync(() => AssetsDb.instance.load());
    await t.pumpWidget(MaterialApp(home: w));
    await t.pump(const Duration(milliseconds: 100));
  }

  /// Ход тапами; [flipped] — доска повёрнута к чёрным.
  Future<void> move(WidgetTester t, String from, String to, {bool flipped = false}) async {
    final rect = t.getRect(find.byType(ChessBoard));
    final sq = rect.width / 8;
    Offset at(String n) {
      final f = n.codeUnitAt(0) - 97, r = int.parse(n[1]) - 1;
      final x = flipped ? 7 - f : f, y = flipped ? r : 7 - r;
      return rect.topLeft + Offset((x + .5) * sq, (y + .5) * sq);
    }
    await t.tapAt(at(from));
    await t.pump();
    await t.tapAt(at(to));
    await t.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Вдвоём: автоповорот, сохранение отдельно от рейтинга и статистики', (t) async {
    s.resetState();
    final rating = s.gameRating;
    await open(t, const GameScreen(level: 0, userWhite: true, twoPlayer: true));
    expect(find.text('Ход белых'), findsOneWidget);
    await move(t, 'e2', 'e4');
    expect(find.text('Ход чёрных'), findsOneWidget);
    await move(t, 'e7', 'e5', flipped: true); // доска повернулась к чёрным
    expect(find.text('Ход белых'), findsOneWidget);
    await t.tap(find.text('Сдаться'));
    await t.pumpAndSettle();
    await t.tap(find.text('Сдаться').last);
    await t.pumpAndSettle();
    expect(find.textContaining('Победа чёрных'), findsOneWidget);
    final g = s.games.first;
    expect([g.source, g.sans, g.result], ['local', ['e4', 'e5'], '0-1']);
    expect(s.gameRating, rating);
    expect(filterGames(s, const StatsFilter(), DateTime.now()), isEmpty);
  });

  testWidgets('Сворачивание сохраняет партию с остатком часов, продолжение берёт его', (t) async {
    s.resetState();
    await open(t, const GameScreen(level: 3, userWhite: true, clock: TimeControl(5, 3)));
    expect(find.textContaining('Часы стоят'), findsOneWidget);
    await move(t, 'e2', 'e4');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    final saved = s.games.first;
    expect(saved.clock?['m'], 5);
    expect(saved.clock!['w']! > 4 * 60000, isTrue);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(const SizedBox());
    final resumed = SavedGame.fromJson(saved.toJson()..['clock'] = {'m': 5, 'i': 3, 'w': 61000, 'b': 200000});
    await t.pumpWidget(MaterialApp(home: GameScreen(level: 3, userWhite: true, resume: resumed, clock: const TimeControl(5, 3))));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('1:01'), findsOneWidget);
    expect(find.textContaining('3:20'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  test('Уровень для розыгрыша ближе всего к рейтингу партий', () {
    expect(levelForRating(1000), 4);
    expect(levelForRating(50), 1);
    expect(levelForRating(3000), 10);
  });
}
