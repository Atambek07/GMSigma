import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../engine.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';
import 'review.dart';

/// Уровень бота. Слабые уровни дополнительно иногда делают случайный ход.
class BotLevel {
  final int n;
  final int skill;
  final int? depth;
  final int? movetimeMs;
  final int? elo;
  final double randomP;
  const BotLevel(this.n, {this.skill = 20, this.depth, this.movetimeMs, this.elo, this.randomP = 0});

  bool get easy => n <= 5;
  int get approxElo => levelElo[n];
  SearchLimits get limits => SearchLimits(skill: skill, depth: depth, movetimeMs: movetimeMs, elo: elo);
}

const botLevels = <BotLevel>[
  BotLevel(1, skill: 0, depth: 1, randomP: 0.45),
  BotLevel(2, skill: 0, depth: 1, randomP: 0.25),
  BotLevel(3, skill: 1, depth: 2, randomP: 0.15),
  BotLevel(4, skill: 3, depth: 3, randomP: 0.08),
  BotLevel(5, skill: 5, depth: 5, randomP: 0.03),
  BotLevel(6, skill: 8, depth: 6),
  BotLevel(7, skill: 11, depth: 8),
  BotLevel(8, elo: 1600, movetimeMs: 400),
  BotLevel(9, elo: 2000, movetimeMs: 600),
  BotLevel(10, movetimeMs: 1000),
];

/// Экран выбора параметров партии и история сыгранных партий.
class PlaySetupScreen extends StatefulWidget {
  const PlaySetupScreen({super.key});
  @override
  State<PlaySetupScreen> createState() => _PlaySetupScreenState();
}

class _PlaySetupScreenState extends State<PlaySetupScreen> {
  int level = 3;
  String color = 'white';
  bool check = true;

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final lv = botLevels[level - 1];
    return Scaffold(
      appBar: AppBar(title: const Text('Игра с компьютером')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SectionLabel('УРОВЕНЬ'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final l in botLevels)
                ChoiceChip(
                  label: SizedBox(width: 22, child: Text('${l.n}', textAlign: TextAlign.center)),
                  selected: l.n == level,
                  onSelected: (_) => setState(() => level = l.n),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              'Примерно ${lv.approxElo} Эло${lv.easy ? ' · доступны подсказка и отмена хода' : ''}',
              style: const TextStyle(color: Palette.dim),
            ),
          ),
          const SectionLabel('ЦВЕТ'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'white', label: Text('Белые')),
                ButtonSegment(value: 'random', label: Text('Случайно')),
                ButtonSegment(value: 'black', label: Text('Чёрные')),
              ],
              selected: {color},
              onSelectionChanged: (s) => setState(() => color = s.first),
            ),
          ),
          SwitchListTile(
            value: check,
            onChanged: (v) => setState(() => check = v),
            title: const Text('Проверка перед ходом'),
            subtitle: const Text('Подсвечивать, что атакует соперник и что у вас висит'),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: () {
                final white = color == 'random' ? math.Random().nextBool() : color == 'white';
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => GameScreen(level: level, userWhite: white, checkMode: check)),
                ).then((_) => setState(() {}));
              },
              child: const Text('Начать партию', style: TextStyle(fontSize: 17)),
            ),
          ),
          if (store.games.isNotEmpty) const SectionLabel('СЫГРАННЫЕ ПАРТИИ'),
          for (final g in store.games.take(50)) GameTile(game: g, onChanged: () => setState(() {})),
        ],
      ),
    );
  }
}

/// Строка партии в списке: открывает разбор.
class GameTile extends StatelessWidget {
  final SavedGame game;
  final VoidCallback? onChanged;
  const GameTile({super.key, required this.game, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final s = game.userScore;
    final (label, color) = switch (s) {
      1.0 => ('Победа', Palette.good),
      0.0 => ('Поражение', Palette.bad),
      0.5 => ('Ничья', Palette.dim),
      _ => ('Не закончена', Palette.dim),
    };
    final who = game.source == 'bot'
        ? 'Компьютер, уровень ${game.level} · ${game.userWhite ? 'белыми' : 'чёрными'}'
        : '${game.white} — ${game.black}';
    final d = game.date;
    return ListTile(
      title: Text(who, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year} · ${(game.sans.length + 1) ~/ 2} ход.'
          '${game.review != null ? ' · разобрана' : ''}'),
      trailing: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReviewScreen(game: game))).then((_) => onChanged?.call()),
    );
  }
}

/// Партия против Stockfish. [startFen] — для розыгрыша позиций из уроков.
class GameScreen extends StatefulWidget {
  final int level;
  final bool userWhite;
  final bool checkMode;
  final String? startFen;
  final String? title;
  final String? hintText;
  const GameScreen({super.key, required this.level, required this.userWhite, this.checkMode = false, this.startFen, this.title, this.hintText});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late List<Position> positions;
  final sans = <String>[];
  final ucis = <String>[];
  String result = '*';
  String? endReason;
  bool thinking = false;
  bool checkMode = false;
  bool flipped = false;
  BoardArrow? hint;
  String? engineError;
  bool saved = false;
  final _rnd = math.Random();
  late final String _id = DateTime.now().millisecondsSinceEpoch.toString();

  BotLevel get lv => botLevels[widget.level - 1];
  Side get userSide => widget.userWhite ? Side.white : Side.black;
  Position get pos => positions.last;
  bool get over => result != '*';

  @override
  void initState() {
    super.initState();
    positions = [posFromFen(widget.startFen)];
    checkMode = widget.checkMode;
    flipped = !widget.userWhite;
    if (pos.turn != userSide) _engineMove();
  }

  @override
  void dispose() {
    // Не уведомляем слушателей прямо во время dispose — дерево виджетов заблокировано.
    Future.microtask(_save);
    super.dispose();
  }

  void _save() {
    if (sans.isEmpty) return;
    final store = Store.instance;
    final g = SavedGame(
      id: _id,
      date: DateTime.now(),
      sans: List.of(sans),
      startFen: widget.startFen,
      userWhite: widget.userWhite,
      level: widget.level,
      result: result,
      white: widget.userWhite ? 'Я' : 'Компьютер ${widget.level}',
      black: widget.userWhite ? 'Компьютер ${widget.level}' : 'Я',
    );
    final existed = store.games.indexWhere((x) => x.id == _id);
    if (existed >= 0) {
      // Разбор, если уже был, сохраняем только для неизменённой партии.
      final old = store.games[existed];
      if (old.sans.length == g.sans.length) g.review = old.review;
      store.games.removeAt(existed);
    }
    store.games.insert(0, g);
    if (over && !saved) {
      store.recordGame(g);
      saved = true;
    }
    store.save();
  }

  void _apply(String uci) {
    final m = parseUci(uci);
    if (m == null || !pos.isLegal(m)) return;
    final (next, san) = pos.makeSan(m);
    setState(() {
      positions.add(next);
      sans.add(san);
      ucis.add(uci);
      hint = null;
    });
    _checkEnd();
  }

  void _checkEnd() {
    final p = pos;
    String? r, why;
    if (p.isCheckmate) {
      r = p.turn == Side.white ? '0-1' : '1-0';
      why = 'Мат';
    } else if (p.isStalemate) {
      r = '1/2-1/2';
      why = 'Пат';
    } else if (p.isInsufficientMaterial) {
      r = '1/2-1/2';
      why = 'Недостаточно материала';
    } else if (p.halfmoves >= 100) {
      r = '1/2-1/2';
      why = 'Правило 50 ходов';
    } else {
      String key(Position x) => x.fen.split(' ').take(4).join(' ');
      final k = key(p);
      if (positions.where((x) => key(x) == k).length >= 3) {
        r = '1/2-1/2';
        why = 'Троекратное повторение';
      }
    }
    if (r != null) _finish(r, why!);
  }

  void _finish(String r, String why) {
    setState(() {
      result = r;
      endReason = why;
    });
    _save();
  }

  void onUserMove(String uci) {
    if (over || thinking || pos.turn != userSide) return;
    _apply(uci);
    if (!over) _engineMove();
  }

  List<String> _legalUcis() => [
        for (final e in makeLegalMoves(pos, includeAlternateCastlingMoves: false).entries)
          for (final to in e.value) standardUci(pos, NormalMove(from: e.key, to: to)),
      ];

  Future<void> _engineMove() async {
    if (over) return;
    setState(() => thinking = true);
    final startLen = positions.length;
    String? mv;
    final legal = _legalUcis();
    if (lv.randomP > 0 && _rnd.nextDouble() < lv.randomP && legal.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      mv = legal[_rnd.nextInt(legal.length)];
    } else {
      try {
        final res = await Stockfish.instance.search(pos.fen, lv.limits);
        mv = res.bestMove;
        engineError = null;
      } catch (e) {
        engineError = 'Движок недоступен ($e). Компьютер ходит случайно.';
        if (legal.isNotEmpty) mv = legal[_rnd.nextInt(legal.length)];
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    if (!mounted) return;
    setState(() => thinking = false);
    // Пока движок думал, ход могли отменить.
    if (positions.length != startLen || mv == null) return;
    if (mv.length == 4) {
      final m = parseUci(mv);
      if (m != null && pos.board.roleAt(m.from) == Role.pawn && (m.to.rank == Rank.eighth || m.to.rank == Rank.first)) {
        mv = '${mv}q';
      }
    }
    _apply(mv);
  }

  void _undo() {
    if (thinking || sans.isEmpty) return;
    setState(() {
      // Убираем свой последний ход и ответ компьютера.
      final n = math.min(pos.turn == userSide ? 2 : 1, sans.length);
      for (var i = 0; i < n; i++) {
        positions.removeLast();
        sans.removeLast();
        ucis.removeLast();
      }
      result = '*';
      endReason = null;
      hint = null;
    });
    if (pos.turn != userSide) _engineMove();
  }

  Future<void> _hint() async {
    if (thinking || over || pos.turn != userSide) return;
    setState(() => thinking = true);
    try {
      final r = await Stockfish.instance.search(pos.fen, const SearchLimits(depth: 12));
      final m = r.bestMove == null ? null : parseUci(r.bestMove!);
      if (m != null && mounted) setState(() => hint = BoardArrow(m.from, m.to));
    } catch (e) {
      if (mounted) toast(context, 'Движок недоступен: $e');
    } finally {
      if (mounted) setState(() => thinking = false);
    }
  }

  Future<void> _resign() async {
    if (over || sans.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: const Text('Сдаться?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Нет')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Сдаться')),
        ],
      ),
    );
    if (ok == true) _finish(widget.userWhite ? '0-1' : '1-0', 'Вы сдались');
  }

  /// Подсветка для режима «проверка перед ходом».
  (Map<Square, Color>, String?) _safety() {
    if (!checkMode || over || pos.turn != userSide) return (const {}, null);
    final hl = <Square, Color>{};
    final notes = <String>[];
    if (ucis.isNotEmpty) {
      final last = parseUci(ucis.last)!;
      final targets = attackedBy(pos, last.to);
      for (final t in targets) {
        hl[t] = const Color(0x99E69F00);
      }
      final named = [for (final t in targets) roleRuAcc[pos.board.roleAt(t)]!];
      if (named.isNotEmpty) notes.add('Ход ${ruSan(sans.last)} атакует: ${named.join(', ')}.');
    }
    final hanging = hangingPieces(pos, userSide);
    for (final h in hanging) {
      hl[h] = const Color(0xAADF5353);
    }
    if (hanging.isNotEmpty) {
      notes.add('Под ударом без защиты: ${hanging.map((s) => '${roleRu[pos.board.roleAt(s)]} ${s.name}').join(', ')}.');
    }
    if (pos.isCheck) notes.insert(0, 'Вам шах!');
    return (hl, notes.isEmpty ? 'Угроз не видно. Перед ходом проверьте шахи и взятия соперника.' : notes.join(' '));
  }

  String _resultText() {
    final s = switch (result) {
      '1-0' => widget.userWhite ? 'Победа' : 'Поражение',
      '0-1' => widget.userWhite ? 'Поражение' : 'Победа',
      _ => 'Ничья',
    };
    return '$s · $endReason';
  }

  @override
  Widget build(BuildContext context) {
    final (hl, safetyText) = _safety();
    final last = ucis.isEmpty ? null : parseUci(ucis.last);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? 'Уровень ${widget.level} · ${widget.userWhite ? 'белые' : 'чёрные'}'),
        actions: [
          IconButton(
            tooltip: 'Проверка перед ходом',
            icon: Icon(checkMode ? Icons.visibility : Icons.visibility_off_outlined),
            onPressed: () => setState(() => checkMode = !checkMode),
          ),
          IconButton(tooltip: 'Перевернуть', icon: const Icon(Icons.swap_vert), onPressed: () => setState(() => flipped = !flipped)),
        ],
      ),
      body: ListView(
        children: [
          if (widget.hintText != null) InfoBox(widget.hintText!),
          ChessBoard(
            position: pos,
            flipped: flipped,
            movableSide: over || thinking ? null : userSide,
            onMove: onUserMove,
            lastMove: last == null ? null : (last.from, last.to),
            highlights: hl,
            arrows: [?hint],
          ),
          MoveStrip(labels: sans.map(ruSan).toList(), current: sans.length - 1, startPly: positions.first.ply),
          if (engineError != null) InfoBox(engineError!, color: Palette.bad),
          if (over)
            InfoBox(_resultText(), color: Palette.accent)
          else if (thinking)
            const InfoBox('Компьютер думает…', color: Palette.dim)
          else if (safetyText != null)
            InfoBox(safetyText, color: Palette.warn),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              if (lv.easy && !over)
                OutlinedButton.icon(onPressed: _hint, icon: const Icon(Icons.lightbulb_outline), label: const Text('Подсказка')),
              if (lv.easy)
                OutlinedButton.icon(onPressed: sans.isEmpty ? null : _undo, icon: const Icon(Icons.undo), label: const Text('Отменить')),
              if (!over) OutlinedButton.icon(onPressed: _resign, icon: const Icon(Icons.flag_outlined), label: const Text('Сдаться')),
              if (over && sans.isNotEmpty)
                FilledButton.icon(
                  onPressed: () {
                    _save();
                    final g = Store.instance.games.firstWhere((x) => x.id == _id);
                    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ReviewScreen(game: g)));
                  },
                  icon: const Icon(Icons.analytics_outlined),
                  label: const Text('Разбор партии'),
                ),
              if (over)
                OutlinedButton(
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GameScreen(
                        level: widget.level,
                        userWhite: widget.userWhite,
                        checkMode: checkMode,
                        startFen: widget.startFen,
                        title: widget.title,
                        hintText: widget.hintText,
                      ),
                    ),
                  ),
                  child: const Text('Ещё раз'),
                ),
            ]),
          ),
        ],
      ),
    );
  }
}
