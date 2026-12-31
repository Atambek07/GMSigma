import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'analysis.dart';
import 'chess.dart' hide File;
import 'data/repertoire.dart';
import 'logic.dart';

/// Партия: своя против бота или загруженная с сайта.
class SavedGame {
  final String id;
  final DateTime date;
  final List<String> sans;
  final String? startFen;
  final bool userWhite;
  final int level; // 0 для загруженных
  String result; // 1-0, 0-1, 1/2-1/2, *
  final String source; // bot, lichess, chesscom
  final String white;
  final String black;
  final String? url;
  /// Часы незаконченной партии: {m: минуты, i: добавка, w/b: остаток в мс}. null — без часов.
  Map<String, int>? clock;
  /// Рейтинг игрока на сайте в этой партии (только загруженные, если сервис его отдал).
  int? userRating;
  /// Кэш разбора: для каждого полухода {e: оценка за белых после хода, b: лучший ход UCI до хода, c: класс}.
  List<Map<String, dynamic>>? review;

  SavedGame({
    required this.id,
    required this.date,
    required this.sans,
    this.startFen,
    required this.userWhite,
    this.level = 0,
    this.result = '*',
    this.source = 'bot',
    this.white = '',
    this.black = '',
    this.url,
    this.review,
    this.userRating,
    this.clock,
  });

  double? get userScore => switch (result) {
        '1-0' => userWhite ? 1 : 0,
        '0-1' => userWhite ? 0 : 1,
        '1/2-1/2' => 0.5,
        _ => null,
      };

  Map<String, dynamic> toJson() => {
        'id': id, 'date': date.toIso8601String(), 'sans': sans, 'startFen': startFen,
        'userWhite': userWhite, 'level': level, 'result': result, 'source': source,
        'white': white, 'black': black, 'url': url, 'review': review,
        if (userRating != null) 'rating': userRating,
        if (clock != null) 'clock': clock,
      };

  static SavedGame fromJson(Map<String, dynamic> j) => SavedGame(
        id: j['id'] as String,
        date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime(2000),
        sans: (j['sans'] as List).cast<String>(),
        startFen: j['startFen'] as String?,
        userWhite: j['userWhite'] as bool? ?? true,
        level: j['level'] as int? ?? 0,
        result: j['result'] as String? ?? '*',
        source: j['source'] as String? ?? 'bot',
        white: j['white'] as String? ?? '',
        black: j['black'] as String? ?? '',
        url: j['url'] as String?,
        review: (j['review'] as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        userRating: j['rating'] as int?,
        clock: (j['clock'] as Map?)?.map((k, v) => MapEntry(k as String, v as int)),
      );
}

class ThemeStat {
  int attempts = 0;
  int solved = 0;
  Map<String, dynamic> toJson() => {'a': attempts, 's': solved};
  static ThemeStat fromJson(Map j) => ThemeStat()
    ..attempts = j['a'] as int? ?? 0
    ..solved = j['s'] as int? ?? 0;
}

/// Всё состояние приложения в двух JSON-файлах во внутренней папке.
class Store extends ChangeNotifier {
  Store._();
  static final Store instance = Store._();
  static const _channel = MethodChannel('gmsigma/engine');

  /// Папку можно подменить в тестах.
  static String? overrideDir;
  late String _dir;
  bool loaded = false;

  // Профиль
  String lichessNick = 'Atambek07';
  String chesscomNick = 'Atambek07';
  int boardStyle = 0;
  bool lightTheme = false;
  int pieceSet = 0; // 0 — рисунки, 1 — шрифтовые символы
  bool animations = true;
  bool moveSound = false;
  bool haptics = false;
  int gameRating = 900;
  int puzzleRating = 900;
  List<int> gameRatingHistory = [];
  List<int> puzzleRatingHistory = [];
  Set<String> activeDays = {};

  // Партии с ботом
  List<SavedGame> games = [];
  // Загруженные партии
  List<SavedGame> imported = [];

  // Дебюты
  List<RepLine> customLines = [];
  Map<String, SrsCard> cards = {};
  Map<String, String> linePracticed = {}; // lineId -> день последней тренировки без ошибок
  Map<String, int> lineErrors = {};

  // Задачи
  Map<String, ThemeStat> themeStats = {};
  Set<String> solvedPuzzles = {};
  String? dailySolvedDay;
  String? dailyAttemptDay;
  String? dailyId;
  String? dailyPinDay;
  Map<String, PuzzleRepeat> puzzleRepeats = {};
  /// Датированные ответы на задачи (с 1.8.0): {d, id, ok, f — первая попытка, r — повторение, h — с подсказкой}.
  List<Map<String, dynamic>> puzzleEvents = [];
  /// Ежедневный план (JSON DailyPlan) и день, когда он выполнен: напоминание в этот день молчит.
  Map<String, dynamic>? plan;
  String? planDoneDay;
  int sprintBest = 0;
  int streakBest = 0;

  // Ошибки из разборов: категория -> количество
  Map<String, int> mistakeTags = {};

  // Тренировочные позиции из моих партий уже созданы для этих id
  Set<String> analyzedImported = {};

  Set<String> lessonsRead = {};
  /// Уроки, все задания которых выполнены на доске (отдельно от «прочитано»).
  Set<String> lessonsDone = {};

  /// Задачи из моих ошибок (строки в формате PuzzleItem.parse), новые первыми.
  List<String> myPuzzles = [];

  /// Ошибки в дебютах из загруженных партий (JSON OpeningIssue).
  List<Map<String, dynamic>> openingIssues = [];

  List<RepLine> get allLines => [...builtinLines, ...customLines];

  Future<void> load() async {
    if (loaded) return;
    _dir = overrideDir ?? (await _channel.invokeMethod<String>('filesDir'))!;
    final f = File('$_dir/state.json');
    if (f.existsSync()) {
      try {
        _fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>);
      } catch (e) {
        // Повреждённый файл не затираем: сохраняем копию и стартуем с нуля.
        f.copySync('$_dir/state.broken.${DateTime.now().millisecondsSinceEpoch}.json');
        debugPrint('state.json повреждён: $e');
      }
    }
    final fi = File('$_dir/imported.json');
    if (fi.existsSync()) {
      try {
        imported = [for (final g in jsonDecode(fi.readAsStringSync()) as List) SavedGame.fromJson(g as Map<String, dynamic>)];
      } catch (e) {
        fi.copySync('$_dir/imported.broken.${DateTime.now().millisecondsSinceEpoch}.json');
        debugPrint('imported.json повреждён: $e');
      }
    }
    loaded = true;
  }

  void _fromJson(Map<String, dynamic> j) {
    lichessNick = j['lichessNick'] as String? ?? lichessNick;
    chesscomNick = j['chesscomNick'] as String? ?? chesscomNick;
    boardStyle = j['boardStyle'] as int? ?? 0;
    lightTheme = j['lightTheme'] as bool? ?? false;
    pieceSet = j['pieceSet'] as int? ?? 0;
    animations = j['animations'] as bool? ?? true;
    moveSound = j['moveSound'] as bool? ?? false;
    haptics = j['haptics'] as bool? ?? false;
    gameRating = j['gameRating'] as int? ?? gameRating;
    puzzleRating = j['puzzleRating'] as int? ?? puzzleRating;
    gameRatingHistory = (j['gameRatingHistory'] as List? ?? []).cast<int>();
    puzzleRatingHistory = (j['puzzleRatingHistory'] as List? ?? []).cast<int>();
    activeDays = (j['activeDays'] as List? ?? []).cast<String>().toSet();
    games = [for (final g in (j['games'] as List? ?? [])) SavedGame.fromJson(g as Map<String, dynamic>)];
    customLines = [for (final l in (j['customLines'] as List? ?? [])) RepLine.fromJson(l as Map<String, dynamic>)];
    cards = {
      for (final c in (j['cards'] as List? ?? []).map((e) => SrsCard.fromJson(e as Map<String, dynamic>))) c.id: c
    };
    linePracticed = Map<String, String>.from(j['linePracticed'] as Map? ?? {});
    lineErrors = Map<String, int>.from(j['lineErrors'] as Map? ?? {});
    themeStats = {
      for (final e in (j['themeStats'] as Map? ?? {}).entries) e.key as String: ThemeStat.fromJson(e.value as Map)
    };
    solvedPuzzles = (j['solvedPuzzles'] as List? ?? []).cast<String>().toSet();
    dailySolvedDay = j['dailySolvedDay'] as String?;
    dailyAttemptDay = j['dailyAttemptDay'] as String?;
    dailyId = j['dailyId'] as String?;
    dailyPinDay = j['dailyPinDay'] as String?;
    sprintBest = j['sprintBest'] as int? ?? 0;
    puzzleEvents = [for (final e in (j['puzzleEvents'] as List? ?? [])) Map<String, dynamic>.from(e as Map)];
    plan = j['plan'] is Map ? Map<String, dynamic>.from(j['plan'] as Map) : null;
    planDoneDay = j['planDoneDay'] as String?;
    streakBest = j['streakBest'] as int? ?? 0;
    puzzleRepeats = {
      for (final e in (j['puzzleRepeats'] as Map? ?? {}).entries)
        e.key as String: PuzzleRepeat((e.value['stage'] as int).clamp(0, srsIntervals.length - 1), e.value['due'] as String),
    };
    mistakeTags = Map<String, int>.from(j['mistakeTags'] as Map? ?? {});
    analyzedImported = (j['analyzedImported'] as List? ?? []).cast<String>().toSet();
    lessonsRead = (j['lessonsRead'] as List? ?? []).cast<String>().toSet();
    lessonsDone = (j['lessonsDone'] as List? ?? []).cast<String>().toSet();
    myPuzzles = (j['myPuzzles'] as List? ?? []).cast<String>();
    openingIssues = [for (final e in (j['openingIssues'] as List? ?? [])) Map<String, dynamic>.from(e as Map)];
  }

  Map<String, dynamic> _toJson() => {
        'boardStyle': boardStyle,
        'lightTheme': lightTheme,
        'pieceSet': pieceSet,
        'animations': animations,
        'moveSound': moveSound,
        'haptics': haptics,
        'lichessNick': lichessNick,
        'chesscomNick': chesscomNick,
        'gameRating': gameRating,
        'puzzleRating': puzzleRating,
        'gameRatingHistory': gameRatingHistory,
        'puzzleRatingHistory': puzzleRatingHistory,
        'activeDays': activeDays.toList(),
        'games': [for (final g in games) g.toJson()],
        'customLines': [for (final l in customLines) l.toJson()],
        'cards': [for (final c in cards.values) c.toJson()],
        'linePracticed': linePracticed,
        'lineErrors': lineErrors,
        'themeStats': {for (final e in themeStats.entries) e.key: e.value.toJson()},
        'solvedPuzzles': solvedPuzzles.toList(),
        'dailySolvedDay': dailySolvedDay,
        'dailyAttemptDay': dailyAttemptDay,
        'dailyId': dailyId,
        'dailyPinDay': dailyPinDay,
        'sprintBest': sprintBest,
        'puzzleEvents': puzzleEvents,
        'plan': plan,
        'planDoneDay': planDoneDay,
        'streakBest': streakBest,
        'puzzleRepeats': {
          for (final e in puzzleRepeats.entries) e.key: {'stage': e.value.stage, 'due': e.value.due},
        },
        'mistakeTags': mistakeTags,
        'analyzedImported': analyzedImported.toList(),
        'lessonsRead': lessonsRead.toList(),
        'lessonsDone': lessonsDone.toList(),
        'myPuzzles': myPuzzles,
        'openingIssues': openingIssues,
      };

  Future<void> _writing = Future.value();

  /// Атомарная запись: во временный файл, затем rename.
  Future<void> save({bool importedToo = false}) {
    notifyListeners();
    if (!loaded) return Future.value();
    final state = jsonEncode(_toJson());
    final imp = importedToo ? jsonEncode([for (final g in imported) g.toJson()]) : null;
    _writing = _writing.then((_) async {
      await _atomicWrite('$_dir/state.json', state);
      if (imp != null) await _atomicWrite('$_dir/imported.json', imp);
    }).catchError((Object e) => debugPrint('Ошибка сохранения: $e'));
    return _writing;
  }

  static Future<void> _atomicWrite(String path, String data) async {
    final tmp = File('$path.tmp');
    await tmp.writeAsString(data, flush: true);
    await tmp.rename(path);
  }

  /// Резервная копия: весь прогресс и загруженные партии в одном JSON.
  String exportBackup() => jsonEncode({
        'app': 'gmsigma',
        'version': 1,
        'state': _toJson(),
        'imported': [for (final g in imported) g.toJson()],
      });

  /// Восстановление из копии. Бросает FormatException на чужой или битый файл — текущие данные не трогаем.
  Future<void> restoreBackup(String text) async {
    final j = jsonDecode(text);
    if (j is! Map || j['app'] != 'gmsigma' || j['state'] is! Map) {
      throw const FormatException('Это не резервная копия GMSigma');
    }
    final state = Map<String, dynamic>.from(j['state'] as Map);
    final imp = [for (final g in (j['imported'] as List? ?? [])) SavedGame.fromJson(Map<String, dynamic>.from(g as Map))];
    final before = _toJson();
    try {
      _fromJson(state);
    } catch (e) {
      _fromJson(before); // битый файл не должен оставить полуприменённое состояние
      throw FormatException('Файл копии повреждён: $e');
    }
    imported = imp;
    await save(importedToo: true);
  }

  @visibleForTesting
  void resetState() {
    _fromJson({});
    imported = [];
  }

  void markActive() => activeDays.add(dayKey(DateTime.now()));

  int get streak => currentStreak(activeDays, DateTime.now());

  List<SrsCard> dueCards() {
    final now = DateTime.now();
    return cards.values.where((c) => c.isDue(now)).toList()..sort((a, b) => a.due.compareTo(b.due));
  }

  void addMistakeCard(SrsCard c) {
    final old = cards[c.id];
    if (old != null) {
      old.answer(false, DateTime.now());
    } else {
      cards[c.id] = c;
    }
  }

  int get duePuzzles => puzzleRepeats.values.where((r) => r.ready(DateTime.now())).length;

  void recordPuzzle(PuzzleItem p, bool solved, {bool rated = true, bool hint = false, DateTime? today}) {
    final now = today ?? DateTime.now();
    final previous = puzzleRepeats[p.id];
    final next = PuzzleRepeat.answer(previous, solved, now);
    if (next == null) {
      puzzleRepeats.remove(p.id);
    } else {
      puzzleRepeats[p.id] = next;
    }
    markActive();
    final first = previous == null && !solvedPuzzles.contains(p.id);
    puzzleEvents.add({'d': dayKey(now), 'id': p.id, 'ok': solved, 'f': first, 'r': previous != null, 'h': hint});
    if (puzzleEvents.length > 5000) puzzleEvents.removeRange(0, puzzleEvents.length - 5000);
    if (solved) solvedPuzzles.add(p.id);
    if (!first || p.rating <= 0) return;
    for (final t in p.themes) {
      final s = themeStats.putIfAbsent(t, ThemeStat.new);
      s.attempts++;
      if (solved) s.solved++;
    }
    if (!rated) return;
    puzzleRating = eloUpdate(puzzleRating, p.rating, solved ? 1 : 0, k: 24).clamp(100, 3000);
    puzzleRatingHistory.add(puzzleRating);
  }

  /// Результат разбора партии: теги ошибок (один раз на партию), задачи из ошибок, кэш.
  void applyReview(SavedGame g, List<Position> positions, List<PlyReview> r) {
    if (g.source == 'local') {
      g.review = r.map((e) => e.toJson()).toList();
      return;
    }
    final userSide = g.userWhite ? Side.white : Side.black;
    if (g.review == null) {
      for (var i = 0; i < r.length; i++) {
        if (positions[i].turn != userSide || !r[i].cls.trainable) continue;
        for (final t in r[i].tags) {
          mistakeTags[t] = (mistakeTags[t] ?? 0) + 1;
        }
      }
    }
    g.review = r.map((e) => e.toJson()).toList();
    final known = myPuzzles.map((l) => l.split(',').first).toSet();
    final fresh = mistakePuzzleLines(g.id, positions, g.sans, r, userSide).where((l) => !known.contains(l.split(',').first));
    myPuzzles.insertAll(0, fresh);
    markActive();
  }

  void recordGame(SavedGame g) {
    final s = g.userScore;
    if (s != null && g.source == 'bot' && g.startFen == null) {
      gameRating = eloUpdate(gameRating, levelElo[g.level], s, k: 40).clamp(100, 3000);
      gameRatingHistory.add(gameRating);
    }
    markActive();
  }
}
