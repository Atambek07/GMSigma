import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/data/assets_db.dart';
import 'package:gmsigma/data/lessons.dart';
import 'package:gmsigma/data/repertoire.dart';
import 'package:gmsigma/board.dart';
import 'package:gmsigma/main.dart';
import 'package:gmsigma/screens/analysis_board.dart';
import 'package:gmsigma/screens/lessons.dart';
import 'package:gmsigma/screens/my_games.dart';
import 'package:gmsigma/screens/openings.dart';
import 'package:gmsigma/screens/play.dart';
import 'package:gmsigma/screens/progress.dart';
import 'package:gmsigma/screens/puzzles.dart';
import 'package:gmsigma/screens/settings.dart';
import 'package:gmsigma/store.dart';
import 'package:material_ui/material_ui.dart';

/// Smoke-тест: каждый экран строится без исключений и переполнений.
void main() {
  setUpAll(() async {
    Store.overrideDir = Directory.systemTemp.createTempSync('gmsigma').path;
    await Store.instance.load();
  });

  // Размер экрана как у эмулятора Medium Phone (1080×2400, 420 dpi).
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
  }

  Future<void> open(WidgetTester t, Widget w) async {
    phone(t);
    await t.runAsync(() => AssetsDb.instance.load());
    await t.pumpWidget(const SizedBox()); // новый State для каждого экрана
    await t.pumpWidget(MaterialApp(home: w));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  }

  testWidgets('Главный экран', (t) async {
    phone(t);
    await t.runAsync(() => AssetsDb.instance.load());
    await t.pumpWidget(const ChessApp());
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Играть'), findsOneWidget);
    expect(find.text('Задача дня'), findsOneWidget);
    expect(find.text('10 минут повторения дебютов'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Игра: настройка и партия белыми', (t) async {
    await open(t, const PlaySetupScreen());
    expect(find.text('Начать партию'), findsOneWidget);
    await open(t, const GameScreen(level: 3, userWhite: true, checkMode: true));
    expect(find.text('Подсказка'), findsOneWidget);
    await open(t, const GameScreen(level: 6, userWhite: true, clock: TimeControl(10, 0)));
    expect(find.text('Вы  10:00'), findsOneWidget);
    expect(find.text('Компьютер  10:00'), findsOneWidget);
    await open(t, PuzzleScreen(session: PuzzleSession(myMistakeTheme)));
  });

  testWidgets('Дебюты', (t) async {
    await open(t, const OpeningsScreen());
    await open(t, LineTrainerScreen(line: builtinLines.first));
    await t.pump(const Duration(seconds: 2));
    await open(t, LineTrainerScreen(line: builtinLines.firstWhere((l) => !l.white)));
    await t.pump(const Duration(seconds: 2));
    await open(t, const ReviewSessionScreen());
    await open(t, const AddOpeningScreen());
  });

  testWidgets('Задачи', (t) async {
    await open(t, const PuzzlesScreen());
    await open(t, PuzzleScreen(session: PuzzleSession('fork')));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  });

  testWidgets('Уроки, прогресс, мои партии', (t) async {
    await open(t, const LessonsScreen());
    for (final l in lessons) {
      await open(t, LessonScreen(lesson: l));
    }
    await open(t, const ProgressScreen());
    await open(t, const AnalysisBoardScreen());
    await open(t, const SettingsScreen());
    await open(t, const BoardEditorScreen(fen: '8/8/8/4k3/8/8/8/3QK3 w - - 0 1'));
    await open(t, const MyGamesScreen());
  });

  testWidgets('Доска: тапами сыграть 1.d4 в тренажёре, соперник отвечает', (t) async {
    await open(t, LineTrainerScreen(line: builtinLines.first));
    final rect = t.getRect(find.byType(ChessBoard));
    final sq = rect.width / 8;
    Offset at(int file, int rank) => rect.topLeft + Offset((file + 0.5) * sq, (7 - rank + 0.5) * sq);
    await t.tapAt(at(3, 1)); // d2
    await t.pump();
    await t.tapAt(at(3, 3)); // d4
    await t.pump();
    expect(find.textContaining('верно'), findsOneWidget);
    await t.pump(const Duration(seconds: 1)); // ответ 1...d5
    expect(find.textContaining('d5'), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
