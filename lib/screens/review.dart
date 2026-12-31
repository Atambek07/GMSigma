import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../analysis.dart';
import '../board.dart';
import '../chess.dart';
import '../data/assets_db.dart';
import '../logic.dart';
import '../import.dart' show posKey, repertoireMoves;
import '../store.dart';
import '../ui.dart';
import '../opening_tree.dart';
import 'analysis_board.dart';
import 'opening_tree.dart';
import 'play.dart';

Color _color(MoveClass c) => switch (c) {
  MoveClass.brilliant => const Color(0xFF36DFCC),
  MoveClass.great => const Color(0xFF63ADFF),
  MoveClass.best => const Color(0xFF81D444),
  MoveClass.excellent => const Color(0xFF67C98B),
  MoveClass.good => const Color(0xFFABD58E),
  MoveClass.book => const Color(0xFFD0AE85),
  MoveClass.tricky => const Color(0xFFC59CFF),
  MoveClass.inaccuracy => const Color(0xFFFFD354),
  MoveClass.mistake => const Color(0xFFFF973F),
  MoveClass.miss => const Color(0xFFFF818F),
  MoveClass.blunder => const Color(0xFFFF5252),
};

class ReviewScreen extends StatefulWidget {
  final SavedGame game;
  final int? initialPly;
  const ReviewScreen({super.key, required this.game, this.initialPly});
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final List<Position> positions = replaySans(widget.game.startFen, widget.game.sans);
  late List<String> sans = widget.game.sans.take(positions.length - 1).toList();
  late int ply = positions.length - 1;
  late bool flipped = !widget.game.userWhite;
  List<PlyReview>? review;
  double progress = 0;
  bool running = false;
  bool cancelled = false;
  String? error;

  Side get userSide => widget.game.userWhite ? Side.white : Side.black;

  late final repertoire = repertoireMoves(Store.instance.allLines, widget.game.userWhite);

  String _repertoireHint(int i) {
    if (positions[i].turn != userSide) return '';
    final choices = repertoire[posKey(positions[i])];
    if (choices == null || choices.contains(uciOfSan(positions[i], sans[i]))) return '';
    final moves = choices.map((uci) => sanOf(positions[i], uci)).whereType<String>().map(ruSan);
    return moves.isEmpty ? '' : '\nВ вашем репертуаре здесь — ${moves.join(' или ')}.';
  }

  void _focusReview(List<PlyReview> result) {
    review = result;
    int? worst;
    for (var i = 0; i < result.length; i++) {
      if (positions[i].turn != userSide || !result[i].cls.isError) continue;
      if (worst == null || (result[i].accuracy ?? 100) < (result[worst].accuracy ?? 100)) worst = i;
    }
    if (widget.initialPly != null) {
      ply = widget.initialPly!.clamp(0, positions.length - 1);
    } else if (worst != null) {
      ply = worst + 1;
    }
  }

  @override
  void initState() {
    super.initState();
    final cached = widget.game.review;
    if (cached != null && cached.length == sans.length) {
      _focusReview(cached.map(PlyReview.fromJson).toList());
    }
  }

  @override
  void dispose() {
    cancelled = true;
    super.dispose();
  }

  Future<void> _analyse() async {
    setState(() {
      running = true;
      error = null;
      progress = 0;
    });
    try {
      await AssetsDb.instance.load();
      final r = await analyseGame(
        positions,
        sans,
        stockfishEvaluator(depth: 11, multiPv: 2),
        onProgress: (d, t) {
          if (mounted) setState(() => progress = d / t);
        },
        cancelled: () => cancelled,
        isBook: widget.game.startFen == null ? (i) => AssetsDb.instance.isBook(sans, i + 1) : null,
      );
      final g = widget.game;
      final s = Store.instance;
      s.applyReview(g, positions, r);
      s.markActive();
      await s.save(importedToo: g.source != 'bot');
      if (!mounted) return;
      setState(() {
        _focusReview(r);
        running = false;
      });
    } catch (e) {
      if (!mounted || cancelled) return;
      setState(() {
        running = false;
        error = 'Не удалось разобрать партию: $e';
      });
    }
  }

  /// Индекс следующего плохого хода пользователя начиная с [from].
  int? _nextMistake(int from) {
    final r = review;
    if (r == null) return null;
    for (var i = from; i < r.length; i++) {
      if (positions[i].turn == userSide && r[i].cls.isError) return i;
    }
    return null;
  }

  Future<void> _trainMistakes() async {
    final r = review!;
    final s = Store.instance;
    var n = 0;
    for (var i = 0; i < r.length; i++) {
      if (positions[i].turn != userSide || !r[i].cls.trainable || r[i].bestUci == null) continue;
      final best = r[i].bestUci!;
      final san = sanOf(positions[i], best);
      if (san == null) continue;
      s.addMistakeCard(
        newMistakeCard(
          fen: positions[i].fen,
          uci: best,
          san: san,
          label: 'Партия ${widget.game.date.day}.${widget.game.date.month}',
          why: r[i].text,
          src: 'games',
          today: DateTime.now(),
        ),
      );
      n++;
    }
    await s.save();
    if (mounted) {
      toast(context, n == 0 ? 'Ошибок для тренировки нет' : 'Добавлено позиций в повторение: $n (первое — завтра)');
    }
  }

  /// Где партия вышла из репертуара: открыть эту позицию в дереве и повторить вариант.
  Widget? _deviation() {
    final g = widget.game;
    final d = firstDeviation(g, buildTree(Store.instance.allLines, g.userWhite));
    if (d == null) return null;
    final text = 'Ход ${d.ply ~/ 2 + 1}: в партии ${ruSan(d.played)}, по репертуару '
        '${d.expected.map(ruSan).join(' или ')}. ${d.verdict}';
    return ListTile(
      leading: Icon(Icons.account_tree_outlined, color: Palette.accent),
      title: const Text('Выход из репертуара'),
      subtitle: Text(text),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OpeningTreeScreen(white: g.userWhite, startSans: g.sans.take(d.ply).toList(), note: text),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = review;
    NormalMove? last;
    if (ply > 0) last = parseUci(uciOfSan(positions[ply - 1], sans[ply - 1]) ?? '');
    final cur = (r != null && ply > 0) ? r[ply - 1] : null;
    BoardArrow? bestArrow;
    if (cur != null && cur.cls.isError && cur.bestUci != null) {
      final m = parseUci(cur.bestUci!);
      if (m != null) bestArrow = BoardArrow(m.from, m.to);
    }
    final labels = [
      for (var i = 0; i < sans.length; i++) '${ruSan(sans[i])}${r == null ? '' : moveClassMark[r[i].cls]}',
    ];
    final square = last?.to;
    final board = Row(
      children: [
        if (cur != null)
          SizedBox(
            width: 12,
            child: Column(
              children: [
                for (final white in [flipped, !flipped])
                  Expanded(
                    flex: (100 + (white ? 1 : -1) * 100 * winningChances(cur.evalWhite)).round(),
                    child: ColoredBox(color: white ? Colors.white : Colors.black, child: const SizedBox.expand()),
                  ),
              ],
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              ChessBoard(
                position: positions[ply],
                flipped: flipped,
                lastMove: last == null ? null : (last.from, last.to),
                arrows: [?bestArrow],
              ),
              if (cur != null && square != null)
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (_, box) {
                      final cell = box.maxWidth / 8;
                      final x = flipped ? 7 - square.file.value : square.file.value;
                      final y = flipped ? square.rank.value : 7 - square.rank.value;
                      return Stack(
                        children: [
                          Positioned(left: (x + 0.46) * cell, top: y * cell, child: _badge(cur.cls, cell * 0.54)),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    final details = <Widget>[
        if (r != null && r.isNotEmpty)
          _EvalGraph(review: r, current: ply - 1, onTap: (i) => setState(() => ply = i + 1)),
        MoveStrip(
          labels: labels,
          current: ply - 1,
          startPly: positions.first.ply,
          colors: r == null ? null : [for (final x in r) _color(x.cls)],
          onTap: (i) => setState(() => ply = i + 1),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(icon: const Icon(Icons.first_page), onPressed: () => setState(() => ply = 0)),
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: ply > 0 ? () => setState(() => ply--) : null),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: ply < positions.length - 1 ? () => setState(() => ply++) : null,
            ),
            IconButton(icon: const Icon(Icons.last_page), onPressed: () => setState(() => ply = positions.length - 1)),
            IconButton(
              tooltip: 'Анализировать эту позицию',
              icon: const Icon(Icons.biotech_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AnalysisBoardScreen(fen: positions[ply].fen)),
              ),
            ),
            if (r != null)
              TextButton(
                onPressed: () {
                  final n = _nextMistake(ply) ?? _nextMistake(0);
                  if (n != null) setState(() => ply = n + 1);
                },
                child: const Text('След. ошибка'),
              ),
          ],
        ),
        if (error != null) InfoBox(error!, color: Palette.bad),
        if (!running && sans.isNotEmpty && (r == null || r.any((p) => p.accuracy == null)))
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: _analyse,
              icon: const Icon(Icons.analytics_outlined),
              label: Text(r == null ? 'Разобрать движком' : 'Обновить разбор и точность'),
            ),
          ),
        if (running)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 8),
                Text('Анализ: ${(progress * 100).round()}%', style: TextStyle(color: Palette.dim)),
              ],
            ),
          ),
        if (cur != null) _plyInfo(cur, ply - 1),
        if (cur != null && cur.cls.isError && cur.bestUci != null)
          TextButton.icon(
            onPressed: () => _retry(cur, ply - 1),
            icon: const Icon(Icons.replay),
            label: const Text('Переиграть ход'),
          ),
        if (ply > 0 && ply < positions.length && !positions[ply - 1].isGameOver)
          TextButton.icon(
            // Разыгрываем позицию до хода: можно сыграть иначе, чем в партии.
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GameScreen(
                  level: levelForRating(Store.instance.gameRating),
                  userWhite: widget.game.userWhite,
                  checkMode: true,
                  startFen: positions[ply - 1].fen,
                  title: 'Розыгрыш с ${(ply - 1) ~/ 2 + 1}-го хода',
                ),
              ),
            ),
            icon: const Icon(Icons.sports_esports_outlined),
            label: const Text('Разыграть с этого хода'),
          ),
        if (r != null) _summary(r),
        ?_deviation(),
        if (r != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: _trainMistakes,
              icon: const Icon(Icons.replay),
              label: const Text('Тренировать мои ошибки из этой партии'),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            movesToPgn(sans, startPly: positions.first.ply, russian: true),
            style: TextStyle(height: 1.5, color: Palette.dim),
          ),
        ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Разбор партии'),
        actions: [
          IconButton(
            tooltip: 'Перевернуть доску',
            icon: const Icon(Icons.swap_vert),
            onPressed: () => setState(() => flipped = !flipped),
          ),
        ],
      ),
      body: BoardLayout(board: board, barWidth: cur == null ? 0 : 12, children: details),
    );
  }

  Widget _badge(MoveClass c, double size) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: _color(c),
      shape: BoxShape.circle,
      border: Border.all(color: Palette.bg, width: 1.2),
    ),
    child: FittedBox(
      child: Text(
        moveClassMark[c]!,
        style: TextStyle(fontSize: size * 0.62, fontWeight: FontWeight.w900, color: Palette.bg),
      ),
    ),
  );

  Future<void> _retry(PlyReview p, int i) async {
    final before = positions[i];
    var message = 'Найдите первый выбор движка.';
    var solved = false;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          constraints: BoxConstraints(maxWidth: math.max(220.0, MediaQuery.sizeOf(context).height - 145)),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InfoBox(message, color: solved ? Palette.good : Palette.accent),
                ChessBoard(
                  position: solved ? before.play(parseUci(p.bestUci!)!) : before,
                  flipped: before.turn == Side.black,
                  movableSide: solved ? null : before.turn,
                  onMove: (uci) => update(() {
                    solved = uci == p.bestUci;
                    message = solved
                        ? 'Верно! ${ruSan(sanOf(before, uci)!)}'
                        : 'Движок выбрал другой ход. Попробуйте ещё.';
                  }),
                ),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('К разбору')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _plyInfo(PlyReview p, int i) {
    final who = positions[i].turn == userSide ? 'Ваш ход' : 'Ход соперника';
    final ev = p.evalWhite.abs() >= 9000
        ? (p.evalWhite > 0 ? 'мат чёрным' : 'мат белым')
        : '${p.evalWhite >= 0 ? '+' : ''}${(p.evalWhite / 100).toStringAsFixed(1)}';
    return InfoBox(
      '${moveClassRu[p.cls]} · ${ruSan(sans[i])} · $ev\n$who. ${p.text}${_repertoireHint(i)}',
      color: _color(p.cls),
      trailing: _badge(p.cls, 30),
    );
  }

  Widget _summary(List<PlyReview> r) {
    final sides = [Side.white, Side.black];
    List<PlyReview> moves(Side side) => [
      for (var i = 0; i < r.length; i++)
        if (positions[i].turn == side) r[i],
    ];
    final bySide = sides.map(moves).toList();
    String accuracy(List<PlyReview> moves) {
      if (moves.isEmpty || moves.any((p) => p.accuracy == null)) return '—';
      final mean = moves.fold<double>(0, (sum, p) => sum + p.accuracy!) / moves.length;
      return '${mean.toStringAsFixed(1)}%';
    }

    Widget row(Widget title, List<String> cells, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(flex: 3, child: title),
          for (final cell in cells)
            Expanded(
              child: Text(
                cell,
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          row(const Text('Точность'), ['Белые', 'Чёрные']),
          row(
            Text(widget.game.userWhite ? 'Вы играли белыми' : 'Вы играли чёрными'),
            bySide.map(accuracy).toList(),
            color: Palette.textStrong,
          ),
          const Divider(),
          for (final c in const [
            MoveClass.brilliant,
            MoveClass.great,
            MoveClass.best,
            MoveClass.excellent,
            MoveClass.good,
            MoveClass.tricky,
            MoveClass.book,
            MoveClass.inaccuracy,
            MoveClass.mistake,
            MoveClass.miss,
            MoveClass.blunder,
          ])
            row(
              Row(
                children: [
                  _badge(c, 23),
                  const SizedBox(width: 8),
                  Expanded(child: Text(moveClassRu[c]!)),
                ],
              ),
              [for (final list in bySide) list.where((p) => p.cls == c).length.toString()],
              color: _color(c),
            ),
        ],
      ),
    );
  }
}

/// График оценки по ходам, как у Lichess.
class _EvalGraph extends StatelessWidget {
  final List<PlyReview> review;
  final int current;
  final void Function(int) onTap;
  const _EvalGraph({required this.review, required this.current, required this.onTap});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => GestureDetector(
      onTapDown: (d) {
        final i = (d.localPosition.dx / c.maxWidth * review.length).floor().clamp(0, review.length - 1);
        onTap(i);
      },
      child: CustomPaint(size: Size(c.maxWidth, 60), painter: _GraphPainter(review, current)),
    ),
  );
}

class _GraphPainter extends CustomPainter {
  final List<PlyReview> review;
  final int current;
  _GraphPainter(this.review, this.current);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2E2C29));
    if (review.isEmpty) return;
    final w = size.width / review.length;
    double y(int e) => size.height / 2 * (1 - winningChances(e));
    final path = Path()..moveTo(0, size.height / 2);
    for (var i = 0; i < review.length; i++) {
      path.lineTo((i + 1) * w, y(review[i].evalWhite));
    }
    path
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFD0D0D0));
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()..color = const Color(0x66888888),
    );
    for (var i = 0; i < review.length; i++) {
      final c = _color(review[i].cls);
      if (review[i].cls != MoveClass.good) {
        canvas.drawCircle(Offset((i + 1) * w, y(review[i].evalWhite)), 3, Paint()..color = c);
      }
    }
    if (current >= 0) {
      final x = (current + 1) * w;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = Palette.accent
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_GraphPainter old) => old.current != current || old.review != review;
}
