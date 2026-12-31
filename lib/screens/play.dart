import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../analysis.dart';
import '../bot_style.dart';
import '../board.dart';
import '../chess.dart';
import '../data/assets_db.dart';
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

/// Контроль времени: минуты на партию + добавка в секундах за ход.
class TimeControl {
  final int minutes;
  final int increment;
  const TimeControl(this.minutes, this.increment);
  String get label => '$minutes+$increment';
}

const timeControls = <TimeControl?>[null, TimeControl(5, 3), TimeControl(10, 0), TimeControl(15, 10)];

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

/// Уровень бота, ближайший к внутреннему рейтингу партий: для розыгрыша позиций.
int levelForRating(int rating) {
  var best = 1;
  for (var n = 1; n <= 10; n++) {
    if ((levelElo[n] - rating).abs() < (levelElo[best] - rating).abs()) best = n;
  }
  return best;
}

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
  int tcIndex = 2; // 10+0
  BotStyle style = BotStyle.balanced;

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final lv = botLevels[level - 1];
    return Scaffold(
      appBar: AppBar(title: const Text('Игра с компьютером')),
      bottomNavigationBar: SafeArea(top: false, child: Center(heightFactor: 1,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: SizedBox(
          width: double.infinity, child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: () {
                final white = color == 'random' ? math.Random().nextBool() : color == 'white';
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => GameScreen(level: level, userWhite: white, checkMode: check, clock: timeControls[tcIndex], style: style)),
                ).then((_) => setState(() {}));
              },
              child: const Text('Начать партию', style: TextStyle(fontSize: 17)),
            ),
          ))))),
      body: PageList(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Card(child: ListTile(
              leading: CircleAvatar(backgroundColor: Palette.accent, child: Image.asset('assets/pieces/bN.png', width: 34)),
              title: Text('Уровень $level · ≈${lv.approxElo} Эло'),
              subtitle: Text(lv.easy ? 'Подсказки и отмена хода' : 'Без подсказок и отмены'),
            )),
          ),
          const SectionLabel('СИЛА СОПЕРНИКА'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: LayoutBuilder(builder: (context, box) {
              final count = box.maxWidth >= 540 ? 10 : 5;
              return Wrap(runSpacing: 6, children: [
                for (final l in botLevels)
                  SizedBox(width: box.maxWidth / count, child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      labelPadding: EdgeInsets.zero, showCheckmark: false,
                      label: Center(child: Text('${l.n}', style: const TextStyle(fontWeight: FontWeight.w700))),
                      selected: l.n == level,
                      onSelected: (_) => setState(() => level = l.n),
                    ),
                  )),
              ]);
            }),
          ),
          const SectionLabel('СТИЛЬ'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<BotStyle>(
              showSelectedIcon: false,
              segments: [for (final b in BotStyle.values) ButtonSegment(value: b, label: Text(b.label))],
              selected: {style},
              onSelectionChanged: (v) => setState(() => style = v.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(style.about, style: TextStyle(color: Palette.dim)),
          ),
          const SectionLabel('ЦВЕТ'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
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
            subtitle: const Text('Подсвечивать угрозы и предупреждать о зевке до хода'),
          ),
          const SectionLabel('ЧАСЫ'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (var i = 0; i < timeControls.length; i++)
                  ButtonSegment(value: i, label: Text(timeControls[i]?.label ?? 'Нет')),
              ],
              selected: {tcIndex},
              onSelectionChanged: (s) => setState(() => tcIndex = s.first),
            ),
          ),
          const SectionLabel('ВДВОЁМ'),
          ListTile(
            leading: const Icon(Icons.people_alt_outlined),
            title: const Text('Игра вдвоём на одном телефоне'),
            subtitle: Text('Часы ${timeControls[tcIndex]?.label ?? 'выключены'} · не влияет на рейтинг и ваши ошибки'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => GameScreen(level: 0, userWhite: true, twoPlayer: true, clock: timeControls[tcIndex])),
            ).then((_) => setState(() {})),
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
    final who = game.source == 'local'
        ? 'Вдвоём на телефоне'
        : game.source == 'bot'
        ? 'Уровень ${game.level} · ${game.userWhite ? 'белыми' : 'чёрными'}'
        : '${game.white} — ${game.black}';
    final c = game.clock;
    final d = game.date;
    return ListTile(
      title: Text(who, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year} · ${(game.sans.length + 1) ~/ 2} ход.'
          '${game.review != null ? ' · разобрана' : ''}'),
      trailing: (game.source == 'bot' || game.source == 'local') && game.result == '*'
          ? TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GameScreen(
                    level: game.level,
                    userWhite: game.userWhite,
                    checkMode: game.source == 'bot',
                    startFen: game.startFen,
                    resume: game,
                    twoPlayer: game.source == 'local',
                    clock: c == null ? null : TimeControl(c['m'] ?? 0, c['i'] ?? 0),
                  ),
                ),
              ).then((_) => onChanged?.call()),
              child: const Text('Продолжить'),
            )
          : Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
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
  final TimeControl? clock;
  /// Незаконченная партия, которую продолжаем; остаток часов берётся из неё.
  final SavedGame? resume;
  final BotStyle style;
  /// Игра вдвоём на одном телефоне: без движка, ходят обе стороны, не влияет на статистику.
  final bool twoPlayer;
  const GameScreen({
    super.key,
    required this.level,
    required this.userWhite,
    this.checkMode = false,
    this.startFen,
    this.title,
    this.hintText,
    this.clock,
    this.resume,
    this.style = BotStyle.balanced,
    this.twoPlayer = false,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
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
  bool checkingMove = false;
  final _rnd = math.Random();
  // Часы: остаток в миллисекундах, тикают у стороны, которая ходит, после первого хода.
  int whiteMs = 0, blackMs = 0;
  Timer? _timer;
  DateTime _lastTick = DateTime.now();
  late final String _id = widget.resume?.id ?? DateTime.now().millisecondsSinceEpoch.toString();
  // Пока приложение свёрнуто, часы стоят: время в фоне не списывается.
  bool _paused = false;
  bool autoFlip = true;

  BotLevel get lv => botLevels[(widget.twoPlayer ? 1 : widget.level) - 1];
  bool get local => widget.twoPlayer;
  Side get userSide => widget.userWhite ? Side.white : Side.black;
  Position get pos => positions.last;
  bool get over => result != '*';

  @override
  void initState() {
    super.initState();
    positions = [posFromFen(widget.startFen)];
    for (final san in widget.resume?.sans ?? const <String>[]) {
      final m = positions.last.parseSan(san);
      if (m is! NormalMove) break;
      ucis.add(standardUci(positions.last, m));
      sans.add(san);
      positions.add(positions.last.play(m));
    }
    checkMode = widget.checkMode;
    flipped = !widget.userWhite;
    final c = widget.clock;
    if (c != null) {
      whiteMs = blackMs = c.minutes * 60000;
      final saved = widget.resume?.clock;
      if (saved != null) {
        whiteMs = saved['w'] ?? whiteMs;
        blackMs = saved['b'] ?? blackMs;
      }
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
    }
    if (local) flipped = autoFlip && pos.turn == Side.black;
    WidgetsBinding.instance.addObserver(this);
    if (!local && pos.turn != userSide) _engineMove();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _lastTick = DateTime.now();
      _paused = false;
    } else if (!_paused) {
      _tick(); // списать время до сворачивания один раз
      _paused = true;
      _save();
    }
  }

  void _tick() {
    final now = DateTime.now();
    final d = now.difference(_lastTick).inMilliseconds;
    _lastTick = now;
    if (_paused || widget.clock == null || over || sans.isEmpty || !mounted) return;
    setState(() => pos.turn == Side.white ? whiteMs -= d : blackMs -= d);
    if (whiteMs <= 0 || blackMs <= 0) {
      // shortcut: флаг всегда поражение, без проверки «у соперника не хватает материала для мата».
      _finish(whiteMs <= 0 ? '0-1' : '1-0', 'Время вышло');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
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
      source: local ? 'local' : 'bot',
      white: local ? 'Белые' : widget.userWhite ? 'Я' : 'Компьютер ${widget.level}',
      black: local ? 'Чёрные' : widget.userWhite ? 'Компьютер ${widget.level}' : 'Я',
      clock: widget.clock == null || over
          ? null
          : {'m': widget.clock!.minutes, 'i': widget.clock!.increment, 'w': whiteMs, 'b': blackMs},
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
    _tick(); // списать время до хода, затем добавка
    final inc = (widget.clock?.increment ?? 0) * 1000;
    setState(() {
      pos.turn == Side.white ? whiteMs += inc : blackMs += inc;
      positions.add(next);
      sans.add(san);
      ucis.add(uci);
      hint = null;
      if (local && autoFlip) flipped = next.turn == Side.black;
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

  Future<void> onUserMove(String uci) async {
    if (local) {
      if (!over) _apply(uci);
      return;
    }
    if (over || thinking || checkingMove || pos.turn != userSide) return;
    if (checkMode && !await _confirmMove(uci)) return;
    if (over || pos.turn != userSide) return;
    _apply(uci);
    if (!over) _engineMove();
  }

  /// «Проверка перед ходом»: движок оценивает ход до того, как он сделан.
  /// Возвращает false, если пользователь решил подумать ещё.
  Future<bool> _confirmMove(String uci) async {
    final m = parseUci(uci);
    if (m == null || !pos.isLegal(m)) return false;
    final before = pos;
    final (after, san) = before.makeSan(m);
    if (after.isCheckmate) return true;
    setState(() => checkingMove = true);
    PlyReview? r;
    try {
      final eval = stockfishEvaluator(depth: 10);
      final e0 = await eval(before);
      final e1 = await eval(after);
      final ply = positions.length - 1;
      final book = widget.startFen == null && AssetsDb.instance.isBook([...sans, san], sans.length + 1);
      r = reviewPly(before, after, san, e0, e1, ply, book: book);
    } catch (_) {
      // Движок недоступен — не мешаем ходить.
    } finally {
      if (mounted) setState(() => checkingMove = false);
    }
    if (!mounted || r == null || !r.cls.trainable) return mounted;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${moveClassRu[r!.cls]}? ${ruSan(san)}'),
        content: Text(r.text.isEmpty ? 'Движок считает этот ход ошибкой.' : r.text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Подумать ещё')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Всё равно сходить')),
        ],
      ),
    );
    return go ?? false;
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
        final styled = widget.style != BotStyle.balanced;
        final l = lv.limits;
        final res = await Stockfish.instance.search(
          pos.fen,
          styled ? SearchLimits(skill: l.skill, depth: l.depth, movetimeMs: l.movetimeMs, elo: l.elo, multiPv: 4) : l,
        );
        mv = styled ? pickStyled(pos, res.lines, widget.style, styleTolerance(widget.level)) ?? res.bestMove : res.bestMove;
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
      // Убираем свой последний ход и ответ компьютера; вдвоём — один ход.
      final n = local ? 1 : math.min(pos.turn == userSide ? 2 : 1, sans.length);
      for (var i = 0; i < n; i++) {
        positions.removeLast();
        sans.removeLast();
        ucis.removeLast();
      }
      result = '*';
      endReason = null;
      hint = null;
      if (local && autoFlip) flipped = pos.turn == Side.black;
    });
    if (!local && pos.turn != userSide) _engineMove();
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
    if (ok != true) return;
    if (local) {
      _finish(pos.turn == Side.white ? '0-1' : '1-0', '${pos.turn == Side.white ? 'Белые' : 'Чёрные'} сдались');
    } else {
      _finish(widget.userWhite ? '0-1' : '1-0', 'Вы сдались');
    }
  }

  /// Подсветка для режима «проверка перед ходом».
  (Map<Square, Color>, String?) _safety() {
    if (local || !checkMode || over || pos.turn != userSide) return (const {}, null);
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

  /// Часы над доской — того, кто сверху; под доской — того, кто снизу.
  Widget _clockRow({required bool top}) {
    final side = (top != flipped) ? Side.black : Side.white;
    final ms = side == Side.white ? whiteMs : blackMs;
    final running = !over && sans.isNotEmpty && pos.turn == side;
    final t = ms < 0 ? 0 : ms;
    final m = t ~/ 60000, sec = (t % 60000) ~/ 1000, tenth = (t % 1000) ~/ 100;
    final text = t < 20000 ? '$m:${sec.toString().padLeft(2, '0')}.$tenth' : '$m:${sec.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      color: running ? (t < 20000 ? Palette.bad : Palette.accent) : Palette.surface,
      child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
        Image.asset(side == Side.white ? 'assets/pieces/wK.png' : 'assets/pieces/bK.png', width: 25),
        const SizedBox(width: 6),
        Text(
          '${local ? (side == Side.white ? 'Белые' : 'Чёрные') : side == userSide ? 'Вы' : 'Компьютер'}  $text',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()],
              color: running ? Palette.bg : Palette.textStrong),
        ),
      ])),
    );
  }

  String _resultText() {
    if (local) return '${switch (result) { '1-0' => 'Победа белых', '0-1' => 'Победа чёрных', _ => 'Ничья' }} · $endReason';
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
        titleSpacing: 0,
        title: Text(widget.title ?? (local ? 'Вдвоём на телефоне' : 'Уровень ${widget.level} · ${widget.userWhite ? 'белые' : 'чёрные'}'),
          maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.15)),
        actions: [
          if (local)
            IconButton(
              tooltip: autoFlip ? 'Автоповорот включён' : 'Автоповорот выключен',
              icon: Icon(autoFlip ? Icons.screen_rotation_alt : Icons.stay_current_portrait),
              onPressed: () => setState(() {
                autoFlip = !autoFlip;
                if (autoFlip) flipped = pos.turn == Side.black;
              }),
            ),
          if (!local)
          IconButton(
            tooltip: 'Проверка перед ходом',
            icon: Icon(checkMode ? Icons.visibility : Icons.visibility_off_outlined),
            onPressed: () => setState(() => checkMode = !checkMode),
          ),
          IconButton(tooltip: 'Перевернуть', icon: const Icon(Icons.swap_vert), onPressed: () => setState(() => flipped = !flipped)),
        ],
      ),
      body: BoardLayout(
        clocks: widget.clock == null ? null : Row(children: [
          Expanded(child: _clockRow(top: true)),
          Expanded(child: _clockRow(top: false)),
        ]),
        board: ChessBoard(
            position: pos,
            flipped: flipped,
            movableSide: over || thinking || checkingMove ? null : local ? pos.turn : userSide,
            onMove: onUserMove,
            lastMove: last == null ? null : (last.from, last.to),
            highlights: hl,
            arrows: [?hint],
          ),
        children: [
          if (widget.hintText != null) InfoBox(widget.hintText!),
          if (widget.clock != null && !over)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('Часы стоят, пока приложение свёрнуто; партия сохраняется и продолжается с тем же временем.',
                  style: TextStyle(color: Palette.dim, fontSize: 13)),
            ),
          if (sans.isNotEmpty) MoveStrip(labels: sans.map(ruSan).toList(), current: sans.length - 1, startPly: positions.first.ply),
          if (!over && !checkingMove && !thinking && safetyText == null && engineError == null)
            InfoBox(local ? 'Ход ${pos.turn == Side.white ? 'белых' : 'чёрных'}' : 'Ваш ход'),
          if (engineError != null) InfoBox(engineError!, color: Palette.bad),
          if (over)
            InfoBox(_resultText(), color: Palette.accent)
          else if (checkingMove)
            InfoBox('Проверяю ход…', color: Palette.dim)
          else if (thinking)
            InfoBox('Компьютер думает…', color: Palette.dim)
          else if (safetyText != null)
            InfoBox(safetyText, color: Palette.warn),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              if (lv.easy && !over && !local)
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
                        clock: widget.clock,
                        style: widget.style,
                        twoPlayer: local,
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
