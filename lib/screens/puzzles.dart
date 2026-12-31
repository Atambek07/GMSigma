import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../engine.dart';
import 'review.dart';
import '../data/assets_db.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';
import '../training.dart';

export '../training.dart';

class PuzzlesScreen extends StatefulWidget {
  const PuzzlesScreen({super.key});
  @override
  State<PuzzlesScreen> createState() => _PuzzlesScreenState();
}

class _PuzzlesScreenState extends State<PuzzlesScreen> {
  @override
  void initState() {
    super.initState();
    AssetsDb.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.instance;
    final db = AssetsDb.instance;
    const themeIcons = {
      'fork': Icons.call_split,
      'pin': Icons.link,
      'mateIn1': Icons.looks_one_outlined,
      'mateIn2': Icons.looks_two_outlined,
      'hangingPiece': Icons.warning_amber,
      'skewer': Icons.trending_flat,
      'discoveredAttack': Icons.open_in_full,
      'backRankMate': Icons.view_week_outlined,
    };
    final themes = puzzleThemesRu.keys.toList();
    final focus = s.focusThemes.map((t) => puzzleThemesRu[t]!).join(', ');
    final fresh = s.myPuzzles.where((l) {
      final id = l.split(',').first;
      return !s.solvedPuzzles.contains(id) && !s.puzzleRepeats.containsKey(id);
    }).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Задачи')),
      body: db.puzzles.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : PageList(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Рейтинг задач · ${s.puzzleRating}',
                            style: const TextStyle(color: Palette.accent, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          const Text('Тренировка для вас', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (fresh > 0) 'Новых позиций из партий · $fresh',
                              if (s.duePuzzles > 0) 'Пора повторить · ${s.duePuzzles}',
                              if (focus.isNotEmpty) 'В фокусе — $focus',
                              if (focus.isEmpty) 'Сложность меняется после каждого ответа.',
                            ].join('\n'),
                            style: const TextStyle(color: Palette.dim),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Начать · 10 задач'),
                              onPressed: () => _open(PuzzleSession(null, mode: TrainingMode.personal)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (s.duePuzzles > 0)
                  ListTile(
                    leading: const Icon(Icons.replay),
                    title: Text('Повторить ошибки · ${s.duePuzzles}'),
                    subtitle: const Text('На сегодня · без изменения рейтинга'),
                    onTap: () => _open(PuzzleSession(null, mode: TrainingMode.review)),
                  ),
                ListTile(
                  leading: const Icon(Icons.shuffle),
                  title: const Text('Решать по рейтингу'),
                  subtitle: Text('Без ограничения · решено ${s.solvedPuzzles.length}'),
                  onTap: () => _open(PuzzleSession(null)),
                ),
                ListTile(
                  leading: const Icon(Icons.today),
                  title: const Text('Задача дня'),
                  subtitle: Text(s.dailySolvedDay == dayKey(clock()) ? 'Решена сегодня' : 'Не решена'),
                  onTap: () => _open(PuzzleSession.daily()),
                ),
                ListTile(
                  leading: const Icon(Icons.person_search_outlined),
                  title: const Text('Мои ошибки'),
                  subtitle: Text(_myLine()),
                  onTap: () => _open(PuzzleSession(myMistakeTheme)),
                ),
                const SectionLabel('БЕЗ ИЗМЕНЕНИЯ РЕЙТИНГА'),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Спринт · 3 минуты'),
                  subtitle: Text('Сколько успеете решить · рекорд ${s.sprintBest}'),
                  onTap: () => _open(PuzzleSession(null, mode: TrainingMode.sprint)),
                ),
                ListTile(
                  leading: const Icon(Icons.local_fire_department, color: Palette.warn),
                  title: const Text('До первой ошибки'),
                  subtitle: Text('Лучшая серия · ${s.streakBest}'),
                  onTap: () => _open(PuzzleSession(null, mode: TrainingMode.streak)),
                ),
                const SectionLabel('ПО ТЕМАМ'),
                for (final t in themes)
                  ListTile(
                    leading: Icon(themeIcons[t] ?? Icons.extension_outlined),
                    title: Text(puzzleThemesRu[t]!),
                    subtitle: Text(_themeLine(t)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(PuzzleSession(t)),
                  ),
              ],
            ),
    );
  }

  String _myLine() {
    final s = Store.instance;
    final left = s.myPuzzles.where((l) => !s.solvedPuzzles.contains(l.split(',').first)).length;
    if (s.myPuzzles.isEmpty) return 'Появятся после разбора ваших партий движком';
    return 'Позиции из ваших партий, где вы ошиблись · осталось $left из ${s.myPuzzles.length}';
  }

  String _themeLine(String t) {
    final st = Store.instance.themeStats[t];
    final count = AssetsDb.instance.puzzles.where((p) => p.themes.contains(t)).length;
    if (st == null || st.attempts == 0) return '$count задач';
    return '$count задач · решено ${st.solved} из ${st.attempts} (${(100 * st.solved / st.attempts).round()}%)';
  }

  void _open(PuzzleSession session) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => PuzzleScreen(session: session)),
  ).then((_) => setState(() {}));
}

class PuzzleScreen extends StatefulWidget {
  final PuzzleSession session;
  const PuzzleScreen({super.key, required this.session});
  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  PuzzleItem? p;
  late List<Position> positions;
  int step = 0; // индекс следующего хода в p.moves
  bool failed = false;
  bool solved = false;
  bool recorded = false;
  String message = '';
  Color msgColor = Palette.accent;
  (Square, Square)? last;
  BoardArrow? arrow;
  PuzzleSession get session => widget.session;
  bool loaded = false;
  bool finished = false;
  Timer? ticker;
  DateTime? deadline;
  int seconds = 180;
  int delta = 0;
  bool get expired => deadline != null && !clock().isBefore(deadline!);

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  void _finish() {
    ticker?.cancel();
    if (mounted) setState(() => finished = true);
  }

  void _startSprint() {
    deadline = clock().add(const Duration(minutes: 3));
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (expired) {
        _finish();
      } else {
        setState(() => seconds = (deadline!.difference(clock()).inMilliseconds / 1000).ceil().clamp(0, 180));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    AssetsDb.instance.load().then((_) => _load());
  }

  void _load() {
    if (!mounted || finished) return;
    if (expired) return _finish();
    final next = session.next();
    loaded = true;
    if (next == null) return _finish();
    if (session.mode == TrainingMode.sprint && ticker == null) _startSprint();
    setState(() {
      p = next;
      delta = 0;
      positions = [posFromFen(next.fen)];
      step = 0;
      failed = false;
      solved = false;
      recorded = false;
      arrow = null;
      last = null;
      final side = positions.first.turn.opposite;
      message = 'Ход ${side == Side.white ? 'белых' : 'чёрных'}. Найдите лучший ход.';
      msgColor = Palette.accent;
    });
    _opponentMove(delayMs: session.competitive ? 120 : 500);
  }

  Side get userSide => positions.first.turn.opposite;

  void _opponentMove({int delayMs = 400}) {
    final current = p;
    Future<void>.delayed(Duration(milliseconds: delayMs), () {
      if (!mounted || finished || current != p || p == null || step >= p!.moves.length || step.isOdd) return;
      final m = parseUci(p!.moves[step])!;
      setState(() {
        positions.add(positions.last.play(m));
        last = (m.from, m.to);
        step++;
      });
    });
  }

  void _record(bool ok, {bool hint = false}) {
    if (recorded || p == null) return;
    recorded = true;
    final s = Store.instance;
    final today = dayKey(clock());
    session.answer(p!, ok);
    if (session.daily) {
      if (s.dailySolvedDay == today || s.dailyAttemptDay == today) {
        if (ok) {
          s.dailySolvedDay = today;
          s.save();
        }
        return;
      }
      s.dailyAttemptDay = today;
      s.dailyId = p!.id;
      if (ok) s.dailySolvedDay = today;
    }
    final old = s.puzzleRating;
    s.recordPuzzle(p!, ok, rated: session.rated, hint: hint);
    delta = s.puzzleRating - old;
    session.ratingDelta += delta;
    if (session.mode == TrainingMode.streak && session.solved > s.streakBest) s.streakBest = session.solved;
    if (session.mode == TrainingMode.sprint && session.solved > s.sprintBest) s.sprintBest = session.solved;
    s.save();
  }

  bool get _mine => p?.themes.contains(myMistakeTheme) ?? false;
  bool checking = false;

  /// В своих задачах решение одно по движку, но равноценный ход (до 30 сантипешек хуже) тоже засчитываем.
  Future<bool> _goodEnough(Position pos, String uci, String best) async {
    try {
      const lim = SearchLimits(depth: 10);
      final a = await Stockfish.instance.search(pos.play(parseUci(uci)!).fen, lim);
      final b = await Stockfish.instance.search(pos.play(parseUci(best)!).fen, lim);
      final sa = a.top?.score, sb = b.top?.score;
      // Оценки — за соперника, поэтому меньше = лучше для нас.
      return sa != null && sb != null && sa <= sb + 30;
    } catch (_) {
      return false;
    }
  }

  Future<void> _onMove(String uci) async {
    if (finished || checking || solved || step.isEven) return;
    if (expired) return _finish();
    final puzzle = p!;
    final pos = positions.last;
    final expected = puzzle.moves[step];
    final m = parseUci(uci)!;
    final next = pos.play(m);
    // На последнем ходу засчитываем любой мат.
    var ok = uci == expected || (next.isCheckmate && step == puzzle.moves.length - 1);
    if (!ok && _mine && !checking) {
      setState(() {
        checking = true;
        message = 'Проверяю ход…';
        msgColor = Palette.dim;
      });
      ok = await _goodEnough(pos, uci, expected);
      if (!mounted || finished || p != puzzle) return;
      setState(() => checking = false);
    }
    if (!ok) {
      _record(false);
      if (session.mode == TrainingMode.streak) return _finish();
      if (session.mode == TrainingMode.sprint) return _load();
      setState(() {
        failed = true;
        message = 'Неверно. Попробуйте ещё раз или посмотрите решение.';
        msgColor = Palette.bad;
      });
      return;
    }
    setState(() {
      positions.add(next);
      last = (m.from, m.to);
      step++;
      arrow = null;
    });
    if (step >= puzzle.moves.length) {
      _record(true);
      // После подсказки задача дня считается пройденной, но рейтинг уже учтён как ошибка.
      if (session.daily && Store.instance.dailySolvedDay != dayKey(clock())) {
        Store.instance.dailySolvedDay = dayKey(clock());
        Store.instance.save();
      }
      if (session.competitive) return _load();
      setState(() {
        solved = true;
        message = failed
            ? 'Решено с повторной попытки.'
            : _mine
            ? 'Отлично! Так и надо было сыграть в партии.'
            : 'Верно! Задача решена.';
        msgColor = Palette.good;
      });
    } else {
      setState(() {
        message = 'Верно! Продолжайте.';
        msgColor = Palette.good;
      });
      _opponentMove();
    }
  }

  void _showSolution() {
    _record(false, hint: true);
    final m = parseUci(p!.moves[step])!;
    setState(() {
      failed = true;
      arrow = BoardArrow(m.from, m.to);
      message = 'Решение: ${ruSan(sanOf(positions.last, p!.moves[step]) ?? '')}. Сыграйте этот ход.';
      msgColor = Palette.warn;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (session.mode) {
      TrainingMode.personal => 'Для вас · ${session.seen.length}/10',
      TrainingMode.daily => 'Задача дня',
      TrainingMode.review => 'Повторение',
      TrainingMode.sprint => 'Спринт · ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
      TrainingMode.streak => 'Серия · ${session.solved}',
      TrainingMode.retry => 'Работа над ошибками',
      TrainingMode.practice =>
        session.theme == myMistakeTheme ? 'Мои ошибки' : puzzleThemesRu[session.theme] ?? 'Задачи',
    };
    if (finished) return _summary();
    if (!loaded || p == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final puzzle = p!;
    final userTurn =
        !solved && !checking && positions.last.turn == userSide && step < puzzle.moves.length && step % 2 == 1;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: BoardLayout(
        board: ChessBoard(
          position: positions.last,
          flipped: userSide == Side.black,
          movableSide: userTurn ? userSide : null,
          onMove: _onMove,
          lastMove: last,
          arrows: [?arrow],
        ),
        children: [
          if (!session.daily)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text('Верно ${session.solved}   ·   Ошибок ${session.missed.length}'),
                  if (session.reason.isNotEmpty) Text(session.reason, style: const TextStyle(color: Palette.dim)),
                ],
              ),
            ),
          if (session.mode == TrainingMode.personal) LinearProgressIndicator(value: session.answered / 10),
          InfoBox(message, color: msgColor),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!session.competitive && !solved)
                  OutlinedButton(onPressed: userTurn ? _showSolution : null, child: const Text('Решение')),
                if (!session.daily && !session.competitive && (solved || failed))
                  FilledButton(
                    onPressed: checking ? null : _load,
                    child: Text(session.answered == session.limit ? 'Итоги' : 'Следующая'),
                  ),
                if (!session.daily && session.answered > 0)
                  TextButton(onPressed: checking ? null : _finish, child: const Text('Завершить')),
              ],
            ),
          ),
          if (recorded) _feedback(puzzle),
        ],
      ),
    );
  }

  Widget _feedback(PuzzleItem puzzle) {
    final s = Store.instance;
    final source = s.puzzleSource(puzzle.id);
    final next = s.puzzleRepeats[puzzle.id];
    final best = sanOf(positions[1], puzzle.moves[1]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (source != null) ...[
            Text(
              'В партии вы сыграли ${ruSan(source.game.sans[source.ply])}. Выбор движка — ${ruSan(best ?? puzzle.moves[1])}.',
            ),
            if (source.review?.text.isNotEmpty ?? false)
              Text(source.review!.text, style: const TextStyle(color: Palette.dim)),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ReviewScreen(game: source.game, initialPly: source.ply + 1),
                ),
              ),
              child: const Text('Открыть ход в партии'),
            ),
          ] else if (!_mine) ...[
            Text(
              'Задача ${puzzle.rating} · ваш рейтинг ${s.puzzleRating}${delta == 0 ? '' : ' (${delta > 0 ? '+' : ''}$delta)'}',
            ),
            Text(
              puzzle.themes.map((t) => puzzleThemesRu[t] ?? t).join(' · '),
              style: const TextStyle(color: Palette.dim),
            ),
          ],
          if (next != null) Text('Повторение · ${next.due}', style: const TextStyle(color: Palette.accent)),
        ],
      ),
    );
  }

  Widget _summary() {
    final n = session.answered;
    return Scaffold(
      appBar: AppBar(title: const Text('Итоги тренировки')),
      body: PageList(
        padding: const EdgeInsets.all(18),
        children: [
          if (n == 0)
            Text(
              session.theme == myMistakeTheme
                  ? 'Пока нет позиций. Разберите свою партию движком, чтобы потренировать ошибки.'
                  : session.mode == TrainingMode.sprint
                  ? 'Время вышло, ответов нет. Попробуйте ещё раз: в спринте ошибка не останавливает серию.'
                  : session.mode == TrainingMode.streak
                  ? 'Серия закончилась на первой задаче. Рекорд · ${Store.instance.streakBest}'
                  : 'Сейчас нет задач для этого режима.',
            )
          else ...[
            Text('${session.solved} из $n', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
            const Text('Решено с первой попытки'),
            if (session.own > 0 || session.repeats > 0)
              Text(
                [
                  if (session.own > 0) 'Из ваших партий · ${session.own}',
                  if (session.repeats > 0) 'Повторений · ${session.repeats}',
                ].join('   ·   '),
                style: const TextStyle(color: Palette.dim),
              ),
            const SizedBox(height: 14),
            LinearProgressIndicator(value: session.solved / n, minHeight: 8),
            const SizedBox(height: 18),
            if (session.rated && session.theme != myMistakeTheme)
              Text(
                'Рейтинг ${Store.instance.puzzleRating} · ${session.ratingDelta > 0 ? '+' : ''}${session.ratingDelta}',
              ),
            if (session.competitive)
              Text(
                'Рекорд · ${session.mode == TrainingMode.sprint ? Store.instance.sprintBest : Store.instance.streakBest}',
              ),
            if (session.missed.isNotEmpty) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PuzzleScreen(
                      session: PuzzleSession(null, mode: TrainingMode.retry, retry: session.missed),
                    ),
                  ),
                ),
                child: Text('Разобрать ошибки · ${session.missed.length}'),
              ),
              const SizedBox(height: 10),
              const Text('Пропущенные позиции вернутся в повторение завтра.', style: TextStyle(color: Palette.dim)),
            ],
          ],
          const SizedBox(height: 18),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Готово')),
        ],
      ),
    );
  }
}
