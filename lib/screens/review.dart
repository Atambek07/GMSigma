import 'package:material_ui/material_ui.dart';

import '../analysis.dart';
import '../board.dart';
import '../chess.dart';
import '../data/assets_db.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';

/// Разбор партии: движок отмечает неточности, ошибки и зевки и показывает лучший ход.
class ReviewScreen extends StatefulWidget {
  final SavedGame game;
  const ReviewScreen({super.key, required this.game});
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

  @override
  void initState() {
    super.initState();
    final cached = widget.game.review;
    if (cached != null && cached.length == sans.length) {
      review = cached.map(PlyReview.fromJson).toList();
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
        stockfishEvaluator(depth: 11),
        onProgress: (d, t) {
          if (mounted) setState(() => progress = d / t);
        },
        cancelled: () => cancelled,
        isBook: widget.game.startFen == null ? (i) => AssetsDb.instance.isBook(sans, i + 1) : null,
      );
      final g = widget.game;
      final s = Store.instance;
      // Теги ошибок для «слабых тем» считаем один раз на партию.
      if (g.review == null) {
        for (var i = 0; i < r.length; i++) {
          if (positions[i].turn != userSide || r[i].cls.index < MoveClass.mistake.index) continue;
          for (final t in r[i].tags) {
            s.mistakeTags[t] = (s.mistakeTags[t] ?? 0) + 1;
          }
        }
      }
      g.review = r.map((e) => e.toJson()).toList();
      s.markActive();
      await s.save(importedToo: g.source != 'bot');
      if (!mounted) return;
      setState(() {
        review = r;
        running = false;
        final firstBad = _nextMistake(0);
        if (firstBad != null) ply = firstBad + 1;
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
      if (positions[i].turn == userSide && r[i].cls != MoveClass.good) return i;
    }
    return null;
  }

  Future<void> _trainMistakes() async {
    final r = review!;
    final s = Store.instance;
    var n = 0;
    for (var i = 0; i < r.length; i++) {
      if (positions[i].turn != userSide || r[i].cls.index < MoveClass.mistake.index || r[i].bestUci == null) continue;
      final best = r[i].bestUci!;
      final san = sanOf(positions[i], best);
      if (san == null) continue;
      s.addMistakeCard(newMistakeCard(
        fen: positions[i].fen,
        uci: best,
        san: san,
        label: 'Партия ${widget.game.date.day}.${widget.game.date.month}',
        why: r[i].text,
        src: 'games',
        today: DateTime.now(),
      ));
      n++;
    }
    await s.save();
    if (mounted) toast(context, n == 0 ? 'Ошибок для тренировки нет' : 'Добавлено позиций в повторение: $n (первое — завтра)');
  }

  Color? _color(MoveClass c) => switch (c) {
        MoveClass.inaccuracy => Palette.inaccuracy,
        MoveClass.mistake => Palette.mistake,
        MoveClass.blunder => Palette.blunder,
        MoveClass.good => null,
      };

  @override
  Widget build(BuildContext context) {
    final r = review;
    NormalMove? last;
    if (ply > 0) last = positions[ply - 1].parseSan(sans[ply - 1]) as NormalMove?;
    final cur = (r != null && ply > 0) ? r[ply - 1] : null;
    BoardArrow? bestArrow;
    if (cur != null && cur.cls != MoveClass.good && cur.bestUci != null) {
      final m = parseUci(cur.bestUci!);
      if (m != null) bestArrow = BoardArrow(m.from, m.to);
    }
    final labels = [
      for (var i = 0; i < sans.length; i++) '${ruSan(sans[i])}${r == null ? '' : moveClassMark[r[i].cls]}',
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Разбор партии'),
        actions: [IconButton(icon: const Icon(Icons.swap_vert), onPressed: () => setState(() => flipped = !flipped))],
      ),
      body: ListView(children: [
        if (r != null) _EvalGraph(review: r, current: ply - 1, onTap: (i) => setState(() => ply = i + 1)),
        ChessBoard(
          position: positions[ply],
          flipped: flipped,
          lastMove: last == null ? null : (last.from, last.to),
          arrows: [?bestArrow],
        ),
        MoveStrip(
          labels: labels,
          current: ply - 1,
          startPly: positions.first.ply,
          colors: r == null ? null : [for (final x in r) _color(x.cls)],
          onTap: (i) => setState(() => ply = i + 1),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.first_page), onPressed: () => setState(() => ply = 0)),
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: ply > 0 ? () => setState(() => ply--) : null),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: ply < positions.length - 1 ? () => setState(() => ply++) : null),
          IconButton(icon: const Icon(Icons.last_page), onPressed: () => setState(() => ply = positions.length - 1)),
          if (r != null)
            TextButton(
              onPressed: () {
                final n = _nextMistake(ply) ?? _nextMistake(0);
                if (n != null) setState(() => ply = n + 1);
              },
              child: const Text('След. ошибка'),
            ),
        ]),
        if (error != null) InfoBox(error!, color: Palette.bad),
        if (r == null && !running)
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(onPressed: _analyse, icon: const Icon(Icons.analytics_outlined), label: const Text('Разобрать движком')),
          ),
        if (running)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 8),
              Text('Анализ: ${(progress * 100).round()}%', style: const TextStyle(color: Palette.dim)),
            ]),
          ),
        if (cur != null) _plyInfo(cur, ply - 1),
        if (r != null) _summary(r),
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
          child: SelectableText(movesToPgn(sans, startPly: positions.first.ply, russian: true),
              style: const TextStyle(height: 1.5, color: Palette.dim)),
        ),
      ]),
    );
  }

  Widget _plyInfo(PlyReview p, int i) {
    final mover = positions[i].turn;
    final who = mover == userSide ? 'Ваш ход' : 'Ход соперника';
    final ev = p.evalWhite.abs() >= 9000
        ? 'мат'
        : '${p.evalWhite >= 0 ? '+' : ''}${(p.evalWhite / 100).toStringAsFixed(1)}';
    if (p.cls == MoveClass.good) {
      return InfoBox('$who ${ruSan(sans[i])} · оценка $ev', color: Palette.good);
    }
    final color = _color(p.cls)!;
    return InfoBox('${moveClassRu[p.cls]}: ${ruSan(sans[i])} (${who.toLowerCase()}) · оценка $ev\n${p.text}', color: color);
  }

  Widget _summary(List<PlyReview> r) {
    int count(MoveClass c, bool user) =>
        [for (var i = 0; i < r.length; i++) if ((positions[i].turn == userSide) == user && r[i].cls == c) 1].length;
    Widget row(String who, bool user) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            SizedBox(width: 90, child: Text(who)),
            _chip('неточн.: ${count(MoveClass.inaccuracy, user)}', Palette.inaccuracy),
            _chip('ошибки: ${count(MoveClass.mistake, user)}', Palette.mistake),
            _chip('зевки: ${count(MoveClass.blunder, user)}', Palette.blunder),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(children: [row('Вы', true), row('Соперник', false)]),
    );
  }

  Widget _chip(String t, Color c) => Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Text(t, style: TextStyle(color: c, fontWeight: FontWeight.w600)),
      );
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
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), Paint()..color = const Color(0x66888888));
    for (var i = 0; i < review.length; i++) {
      final c = switch (review[i].cls) {
        MoveClass.inaccuracy => Palette.inaccuracy,
        MoveClass.mistake => Palette.mistake,
        MoveClass.blunder => Palette.blunder,
        MoveClass.good => null,
      };
      if (c != null) canvas.drawCircle(Offset((i + 1) * w, y(review[i].evalWhite)), 3, Paint()..color = c);
    }
    if (current >= 0) {
      final x = (current + 1) * w;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), Paint()..color = Palette.accent..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_GraphPainter old) => old.current != current || old.review != review;
}
