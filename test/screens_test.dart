import 'dart:io' show Directory;

import 'package:flutter_test/flutter_test.dart';
import 'package:gmsigma/data/assets_db.dart';
import 'package:gmsigma/data/lessons.dart';
import 'package:gmsigma/data/repertoire.dart';
import 'package:gmsigma/board.dart';
import 'package:gmsigma/main.dart';
import 'package:gmsigma/screens/review.dart';
import 'package:gmsigma/analysis.dart';
import 'package:gmsigma/logic.dart';
import 'package:gmsigma/screens/analysis_board.dart';
import 'package:gmsigma/screens/lessons.dart';
import 'package:gmsigma/screens/my_games.dart';
import 'package:gmsigma/screens/openings.dart';
import 'package:gmsigma/screens/play.dart';
import 'package:gmsigma/screens/progress.dart';
import 'package:gmsigma/screens/puzzles.dart';
import 'package:gmsigma/screens/settings.dart';
import 'package:gmsigma/store.dart';
import 'package:gmsigma/ui.dart';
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

  testWidgets('Навигация, фильтр 1.e4 и поворот телефона', (t) async {
    phone(t);
    await t.runAsync(() => AssetsDb.instance.load());
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    await t.pumpWidget(const ChessApp());
    await t.pumpAndSettle();
    await t.tap(find.text('Дебюты'));
    await t.pumpAndSettle();
    await t.tap(find.text('1.e4'));
    await t.pumpAndSettle();
    expect(find.textContaining('Тихая итальянская'), findsOneWidget);
    t.view.physicalSize = const Size(844, 390);
    await t.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.textContaining('Тихая итальянская'), findsOneWidget);
    for (final label in ['Задачи', 'Партии', 'Главная']) {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    await t.ensureVisible(find.text('Играть'));
    await t.pumpAndSettle();
    await t.tap(find.text('Играть'));
    await t.pumpAndSettle();
    expect(find.text('Начать партию'), findsOneWidget);
  });

  testWidgets('Узкий экран, крупный шрифт и горизонтальный режим', (t) async {
    phone(t);
    t.view.devicePixelRatio = 1;
    await t.runAsync(() => AssetsDb.instance.load());
    for (final screen in [
      const PlaySetupScreen(), const GameScreen(level: 3, userWhite: true, checkMode: false, clock: TimeControl(10, 0)),
      const PuzzlesScreen(), const OpeningsScreen(), const SettingsScreen(), const ProgressScreen(),
      const LessonsScreen(), const MyGamesScreen(), const AnalysisBoardScreen(),
      LineTrainerScreen(line: builtinLines.first), PuzzleScreen(session: PuzzleSession.daily()),
    ]) {
      for (final size in [const Size(320, 568), const Size(640, 320), const Size(900, 1100)]) {
        t.view.physicalSize = size;
        await t.pumpWidget(MaterialApp(home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: const TextScaler.linear(1.35)), child: screen)));
        await t.pump(const Duration(milliseconds: 100));
        expect(t.takeException(), isNull, reason: '${screen.runtimeType} $size');
        if (find.byType(ChessBoard).evaluate().isNotEmpty) {
          final rect = t.getRect(find.byType(ChessBoard).first);
          expect(rect.width, closeTo(rect.height, 0.01));
          expect(rect.bottom, lessThanOrEqualTo(size.height));
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }
  });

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

  testWidgets('Разбор на телефоне и планшете, переигрывание ошибки', (t) async {
    final game = SavedGame(id: 'review', date: DateTime(2027), sans: ['e4', 'e5', 'Nf3', 'Nc6', 'Nxe5'],
        userWhite: true, review: [
      for (var i = 0; i < 4; i++) const PlyReview(0, null, MoveClass.book, 'Теория', [], 100).toJson(),
      const PlyReview(-300, 'f1b5', MoveClass.blunder, 'Потеря коня', ['hanging'], 10).toJson(),
    ]);
    await open(t, ReviewScreen(game: game));
    t.view.devicePixelRatio = 1;
    for (final size in [const Size(320, 568), const Size(1024, 768), const Size(640, 360), const Size(390, 844)]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(ChessBoard), findsOneWidget);
    }
    expect(find.textContaining('В вашем репертуаре здесь — Сc4'), findsOneWidget);
    await t.ensureVisible(find.text('Переиграть ход'));
    await t.tap(find.text('Переиграть ход'));
    await t.pumpAndSettle();
    final board = find.descendant(of: find.byType(Dialog), matching: find.byType(ChessBoard));
    final rect = t.getRect(board);
    for (final (f, r) in [(5, 7), (1, 3)]) {
      await t.tapAt(rect.topLeft + Offset(f + .5, r + .5) * (rect.width / 8));
      await t.pumpAndSettle();
    }
    expect(find.text('Верно! Сb5'), findsOneWidget);
    await t.tap(find.text('К разбору'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Точность'));
    expect(find.text('70.0%'), findsOneWidget);
    expect(find.text('100.0%'), findsOneWidget);
    expect(game.sans.last, 'Nxe5');
  });

  testWidgets('Фокус разбора на своей самой дорогой ошибке за чёрных', (t) async {
    final game = SavedGame(id: 'focus', date: DateTime(2027), sans: ['e4', 'e5', 'Nf3', 'Nc6', 'Bc4'],
        userWhite: false, review: [
      for (final value in [5.0, 55.0, 20.0, 30.0, 0.0])
        PlyReview(0, null, MoveClass.mistake, 'Оценка $value', const [], value).toJson(),
    ]);
    await open(t, ReviewScreen(game: game));
    expect(find.textContaining('Оценка 30.0'), findsOneWidget);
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

  testWidgets('Урок: задание на доске, ошибка, подсказка и отметка «выполнено»', (t) async {
    final lesson = lessons.firstWhere((l) => l.id == 'eg-kp');
    Store.instance.lessonsDone.remove(lesson.id);
    await open(t, LessonScreen(lesson: lesson));
    Future<void> move(int f1, int r1, int f2, int r2) async {
      await t.ensureVisible(find.byType(ChessBoard).first);
      await t.pumpAndSettle();
      final rect = t.getRect(find.byType(ChessBoard).first);
      final sq = rect.width / 8;
      Offset at(int file, int rank) => rect.topLeft + Offset((file + 0.5) * sq, (7 - rank + 0.5) * sq);
      await t.tapAt(at(f1, r1));
      await t.pump();
      await t.tapAt(at(f2, r2));
      await t.pump();
    }
    await move(4, 5, 3, 4); // Кd5 — не то
    expect(find.textContaining('не то'), findsOneWidget);
    await t.tap(find.text('Подсказка').first);
    await t.pump();
    await move(4, 5, 3, 5); // Кd6
    expect(find.textContaining('Верно'), findsOneWidget);
    expect(find.text('Разыграть дальше'), findsOneWidget);
    expect(Store.instance.lessonsDone, isNot(contains(lesson.id))); // второе задание урока ещё не решено
    expect(t.takeException(), isNull);
  });

  testWidgets('Настройки: светлая тема, символы фигур и выключенная анимация переживают перезапуск', (t) async {
    phone(t);
    await t.runAsync(() => AssetsDb.instance.load());
    final s = Store.instance;
    await t.pumpWidget(const ChessApp());
    await t.pumpAndSettle();
    s
      ..lightTheme = true
      ..pieceSet = 1
      ..animations = false
      ..haptics = true;
    s.save(); // запись на диск в fake async не ждём: состояние применено синхронно
    await t.pumpAndSettle();
    expect(Palette.light, isTrue);
    expect(find.text('Задача дня'), findsOneWidget);
    final copy = s.exportBackup();
    s
      ..lightTheme = false
      ..pieceSet = 0;
    s.restoreBackup(copy);
    await t.pumpAndSettle();
    expect([s.lightTheme, s.pieceSet, s.animations, s.haptics], [true, 1, false, true]);
    await t.tap(find.text('Задачи').last);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    s
      ..lightTheme = false
      ..pieceSet = 0
      ..animations = true
      ..haptics = false;
    s.save(); // запись на диск в fake async не ждём: состояние применено синхронно
    await t.pumpAndSettle();
  });
}
