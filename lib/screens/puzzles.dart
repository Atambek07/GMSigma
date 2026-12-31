import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../engine.dart';
import '../data/assets_db.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';

PuzzleItem? dailyPuzzle() {
  final db = AssetsDb.instance;
  if (db.puzzles.isEmpty) return null;
  // Задача дня не зависит от уже решённых: одна и та же весь день.
  return pickPuzzle(db.puzzles, Store.instance.puzzleRating, seed: daySeed(DateTime.now()));
}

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
      'fork': Icons.call_split, 'pin': Icons.link, 'mateIn1': Icons.looks_one_outlined,
      'mateIn2': Icons.looks_two_outlined, 'hangingPiece': Icons.warning_amber,
      'skewer': Icons.trending_flat, 'discoveredAttack': Icons.open_in_full, 'backRankMate': Icons.view_week_outlined,
    };
    final themes = puzzleThemesRu.keys.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Задачи')),
      body: db.puzzles.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : PageList(padding: const EdgeInsets.only(bottom: 24), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Ваш рейтинг', style: TextStyle(color: Palette.dim)),
                    Text('${s.puzzleRating}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
                    Text('Решено задач · ${s.solvedPuzzles.length}', style: const TextStyle(color: Palette.dim)),
                    const SizedBox(height: 10),
                    FilledButton.icon(icon: const Icon(Icons.shuffle), label: const Text('Решать по рейтингу'),
                      onPressed: () => _open(PuzzleSession(null))),
                  ]))),
              ),
              ListTile(
                leading: const Icon(Icons.today),
                title: const Text('Задача дня'),
                subtitle: Text(s.dailySolvedDay == dayKey(DateTime.now()) ? 'Решена сегодня' : 'Не решена'),
                onTap: () => _open(PuzzleSession.daily()),
              ),
              ListTile(
                leading: const Icon(Icons.person_search_outlined),
                title: const Text('Мои ошибки'),
                subtitle: Text(_myLine()),
                onTap: () => _open(PuzzleSession(myMistakeTheme)),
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
            ]),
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

  void _open(PuzzleSession session) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => PuzzleScreen(session: session))).then((_) => setState(() {}));
}

/// Источник задач: задача дня или поток по теме.
/// Тема-маркер задач из собственных партий.
const myMistakeTheme = 'myMistake';

class PuzzleSession {
  final String? theme;
  final bool daily;
  final Set<String> seen = {};
  final _rnd = math.Random();
  PuzzleSession(this.theme) : daily = false;
  PuzzleSession.daily()
      : theme = null,
        daily = true;

  PuzzleItem? next() {
    if (daily) return seen.isEmpty ? dailyPuzzle() : null;
    final s = Store.instance;
    if (theme == myMistakeTheme) {
      // Сначала нерешённые (новые первыми), потом повтор уже решённых.
      final all = [for (final l in s.myPuzzles) ?PuzzleItem.parse(l)].where((x) => !seen.contains(x.id)).toList();
      final fresh = all.where((x) => !s.solvedPuzzles.contains(x.id)).toList();
      return fresh.isNotEmpty ? fresh.first : (all.isEmpty ? null : all[_rnd.nextInt(all.length)]);
    }
    return pickPuzzle(AssetsDb.instance.puzzles, s.puzzleRating,
        theme: theme, exclude: {...s.solvedPuzzles, ...seen}, seed: _rnd.nextInt(1 << 30));
  }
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
  int sessionSolved = 0, sessionFailed = 0;

  @override
  void initState() {
    super.initState();
    AssetsDb.instance.load().then((_) => _load());
  }

  void _load() {
    final next = widget.session.next();
    if (!mounted) return;
    setState(() {
      p = next;
      if (next == null) return;
      widget.session.seen.add(next.id);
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
    if (next != null) _opponentMove(delayMs: 600);
  }

  Side get userSide => positions.first.turn.opposite;

  void _opponentMove({int delayMs = 400}) {
    Future<void>.delayed(Duration(milliseconds: delayMs), () {
      if (!mounted || p == null || step >= p!.moves.length) return;
      final m = parseUci(p!.moves[step])!;
      setState(() {
        positions.add(positions.last.play(m));
        last = (m.from, m.to);
        step++;
      });
    });
  }

  void _record(bool ok) {
    if (recorded || p == null) return;
    recorded = true;
    final s = Store.instance;
    // Повторное решение задачи дня рейтинг не меняет.
    if (widget.session.daily && s.dailySolvedDay == dayKey(DateTime.now())) return;
    if (_mine) {
      // Свои задачи без рейтинга: он у них условный.
      if (ok) s.solvedPuzzles.add(p!.id);
      s.markActive();
      ok ? sessionSolved++ : sessionFailed++;
      s.save();
      return;
    }
    s.recordPuzzle(p!, ok);
    if (widget.session.daily && ok) s.dailySolvedDay = dayKey(DateTime.now());
    ok ? sessionSolved++ : sessionFailed++;
    s.save();
  }

  bool get _mine => widget.session.theme == myMistakeTheme;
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
      if (!mounted) return;
      setState(() => checking = false);
    }
    if (!ok) {
      _record(false);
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
      setState(() {
        solved = true;
        message = failed
            ? 'Решено со второй попытки.'
            : _mine
                ? 'Отлично! Так и надо было сыграть в партии.'
                : 'Отлично! Задача решена. Рейтинг: ${Store.instance.puzzleRating}.';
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
    _record(false);
    final m = parseUci(p!.moves[step])!;
    setState(() {
      arrow = BoardArrow(m.from, m.to);
      message = 'Решение: ${ruSan(sanOf(positions.last, p!.moves[step]) ?? '')}. Сыграйте этот ход.';
      msgColor = Palette.warn;
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.session.daily
        ? 'Задача дня'
        : widget.session.theme == null
            ? 'Задачи'
            : _mine
                ? 'Мои ошибки'
                : puzzleThemesRu[widget.session.theme]!;
    if (p == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(widget.session.seen.isEmpty ? 'Загрузка…' : 'Задачи закончились.', textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final puzzle = p!;
    final userTurn = !solved && !checking && positions.last.turn == userSide && step < puzzle.moves.length && step % 2 == 1;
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            _mine
                ? 'Позиция из вашей партии: найдите ход лучше сыгранного'
                : 'Рейтинг задачи ${solved || failed ? puzzle.rating : '?'} · ваш ${Store.instance.puzzleRating}'
            '${widget.session.daily ? '' : ' · сессия: +$sessionSolved / −$sessionFailed'}',
            style: const TextStyle(color: Palette.dim),
          ),
        ),
        InfoBox(message, color: msgColor),
        if (solved || failed)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(_mine ? 'Найдено при разборе вашей партии' : 'Темы: ${puzzle.themes.map((t) => puzzleThemesRu[t] ?? t).join(', ')}', style: const TextStyle(color: Palette.dim)),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            if (!solved) OutlinedButton(onPressed: userTurn ? _showSolution : null, child: const Text('Решение')),
            if (!widget.session.daily && (solved || failed)) FilledButton(onPressed: _load, child: const Text('Следующая')),
          ]),
        ),
      ]),
    );
  }
}
