import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../engine.dart';
import '../ui.dart';

/// Свободная доска анализа: ходы за обе стороны, оценка движка, ввод FEN/PGN, расстановка.
class AnalysisBoardScreen extends StatefulWidget {
  final String? fen;
  const AnalysisBoardScreen({super.key, this.fen});
  @override
  State<AnalysisBoardScreen> createState() => _AnalysisBoardScreenState();
}

class _AnalysisBoardScreenState extends State<AnalysisBoardScreen> {
  late List<Position> positions;
  final sans = <String>[];
  final ucis = <String>[];
  int ply = 0; // индекс текущей позиции в positions
  bool flipped = false;
  bool engineOn = true;
  EngineResult? eval;
  String? evalFen;
  String? error;

  Position get pos => positions[ply];

  @override
  void initState() {
    super.initState();
    _reset(widget.fen == null ? Chess.initial : posFromFen(widget.fen));
  }

  void _reset(Position start, [List<String> moves = const []]) {
    positions = [start];
    sans.clear();
    ucis.clear();
    for (final san in moves) {
      final m = positions.last.parseSan(san);
      if (m is! NormalMove) break;
      ucis.add(standardUci(positions.last, m));
      sans.add(san);
      positions.add(positions.last.play(m));
    }
    ply = positions.length - 1;
    flipped = start.turn == Side.black && moves.isEmpty;
    if (mounted) setState(() {});
    _analyse();
  }

  Future<void> _analyse() async {
    if (!engineOn) return;
    final fen = pos.fen;
    evalFen = fen;
    if (mounted) {
      setState(() {
        eval = null;
        error = null;
      });
    }
    if (pos.isGameOver) return;
    try {
      final r = await Stockfish.instance.search(fen, const SearchLimits(depth: 14, multiPv: 3));
      // Пока считали, позицию могли сменить.
      if (mounted && evalFen == fen) setState(() => eval = r);
    } catch (e) {
      if (mounted) setState(() => error = 'Движок недоступен: $e');
    }
  }

  void _onMove(String uci) {
    final m = parseUci(uci);
    if (m == null || !pos.isLegal(m)) return;
    final (next, san) = pos.makeSan(m);
    setState(() {
      // Новый ход отрезает продолжение после текущей позиции.
      positions = positions.sublist(0, ply + 1)..add(next);
      sans.removeRange(ply, sans.length);
      ucis.removeRange(ply, ucis.length);
      sans.add(san);
      ucis.add(uci);
      ply++;
    });
    _analyse();
  }

  void _go(int p) {
    if (p < 0 || p >= positions.length || p == ply) return;
    setState(() => ply = p);
    _analyse();
  }

  /// Оценка движка — за сторону, которая ходит; показываем за белых, как принято.
  String _score(EngineLine l) {
    final sign = pos.turn == Side.white ? 1 : -1;
    if (l.mate != null) return 'M${l.mate! * sign}';
    final v = (l.cp ?? 0) * sign / 100;
    return '${v >= 0 ? '+' : ''}${v.toStringAsFixed(1)}';
  }

  String _pvSan(List<String> pv) {
    var p = pos;
    final out = <String>[];
    for (final u in pv.take(6)) {
      final san = sanOf(p, u);
      if (san == null) break;
      out.add(ruSan(san));
      p = p.play(parseUci(u)!);
    }
    return out.join(' ');
  }

  Future<void> _import() async {
    final ctl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('FEN или PGN'),
        content: TextField(
          controller: ctl,
          maxLines: 6,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Вставьте позицию или партию'),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Открыть'))],
      ),
    );
    ctl.dispose();
    if (text == null || text.trim().isEmpty) return;
    final r = parseFenOrPgn(text);
    if (r == null) {
      if (mounted) toast(context, 'Не удалось разобрать FEN или PGN');
      return;
    }
    _reset(r.$1, r.$2);
  }

  Future<void> _editor() async {
    final fen = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => BoardEditorScreen(fen: pos.fen)));
    if (fen != null && mounted) _reset(posFromFen(fen));
  }

  @override
  Widget build(BuildContext context) {
    final r = eval;
    final best = r?.bestMove == null ? null : parseUci(r!.bestMove!);
    final last = ply == 0 ? null : parseUci(ucis[ply - 1]);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Анализ'),
        actions: [
          IconButton(tooltip: 'FEN / PGN', icon: const Icon(Icons.content_paste), onPressed: _import),
          IconButton(tooltip: 'Расстановка', icon: const Icon(Icons.edit_outlined), onPressed: _editor),
          IconButton(tooltip: 'Перевернуть', icon: const Icon(Icons.swap_vert), onPressed: () => setState(() => flipped = !flipped)),
        ],
      ),
      body: BoardLayout(
        board: ChessBoard(
          position: pos,
          flipped: flipped,
          movableSide: pos.isGameOver ? null : pos.turn,
          onMove: _onMove,
          lastMove: last == null ? null : (last.from, last.to),
          arrows: [if (engineOn && best != null) BoardArrow(best.from, best.to, const Color(0x993692E7))],
        ),
        children: [
        MoveStrip(labels: sans.map(ruSan).toList(), current: ply - 1, startPly: positions.first.ply, onTap: (i) => _go(i + 1)),
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
          IconButton(icon: const Icon(Icons.first_page), onPressed: () => _go(0)),
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: ply > 0 ? () => _go(ply - 1) : null),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: ply < positions.length - 1 ? () => _go(ply + 1) : null),
          IconButton(icon: const Icon(Icons.last_page), onPressed: () => _go(positions.length - 1)),
          Switch(
            value: engineOn,
            onChanged: (v) {
              setState(() => engineOn = v);
              _analyse();
            },
          ),
          const Text('Движок'),
        ]),
        if (error != null) InfoBox(error!, color: Palette.bad),
        // База мастеров привязана к ходам от начальной позиции.
        if (positions.first.fen == Chess.initial.fen) MastersPanel(sans: sans.take(ply).toList()),
        if (pos.isCheckmate) const InfoBox('Мат', color: Palette.accent),
        if (pos.isStalemate) const InfoBox('Пат', color: Palette.accent),
        if (engineOn && !pos.isGameOver)
          r == null
              ? const InfoBox('Считаю…', color: Palette.dim)
              : Column(children: [
                  for (final l in r.lines)
                    ListTile(
                      dense: true,
                      leading: SizedBox(
                        width: 60,
                        child: Text(_score(l),
                            style: const TextStyle(fontSize: 16, color: Palette.textStrong, fontWeight: FontWeight.w600)),
                      ),
                      title: Text(_pvSan(l.pv), maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('глубина ${l.depth}'),
                    ),
                ]),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SelectableText('FEN: ${pos.fen}', style: const TextStyle(color: Palette.dim, fontSize: 12)),
        ),
      ]),
    );
  }
}

/// FEN или PGN → стартовая позиция и ходы. null, если не разобрать.
(Position, List<String>)? parseFenOrPgn(String text) {
  final t = text.trim();
  if (t.split('/').length == 8 && !t.contains('.')) {
    try {
      return (posFromFen(t), const []);
    } catch (_) {
      return null;
    }
  }
  try {
    final g = PgnGame.parsePgn(t);
    final start = PgnGame.startingPosition(g.headers);
    final moves = [for (final m in g.moves.mainline()) m.san];
    if (moves.isEmpty && !g.headers.containsKey('FEN')) return null;
    return (start, moves);
  } catch (_) {
    return null;
  }
}

/// Простая расстановка: выбрать фигуру и ставить её тапом; тап той же фигурой — убрать.
class BoardEditorScreen extends StatefulWidget {
  final String fen;
  const BoardEditorScreen({super.key, required this.fen});
  @override
  State<BoardEditorScreen> createState() => _BoardEditorScreenState();
}

class _BoardEditorScreenState extends State<BoardEditorScreen> {
  late Map<Square, Piece> pieces;
  Piece? brush = const Piece(color: Side.white, role: Role.pawn); // null — ластик
  Side turn = Side.white;

  @override
  void initState() {
    super.initState();
    final p = posFromFen(widget.fen);
    pieces = {for (final (sq, pc) in p.board.pieces) sq: pc};
    turn = p.turn;
  }

  String get fen {
    final b = StringBuffer();
    for (var r = 7; r >= 0; r--) {
      var empty = 0;
      for (var f = 0; f < 8; f++) {
        final pc = pieces[Square.fromCoords(File(f), Rank(r))];
        if (pc == null) {
          empty++;
          continue;
        }
        if (empty > 0) b.write(empty);
        empty = 0;
        b.write(pc.color == Side.white ? pc.role.uppercaseLetter : pc.role.letter);
      }
      if (empty > 0) b.write(empty);
      if (r > 0) b.write('/');
    }
    // shortcut: рокировка и взятие на проходе не задаются; если нужны — ввести FEN вручную.
    return '$b ${turn == Side.white ? 'w' : 'b'} - - 0 1';
  }

  bool get valid {
    try {
      Chess.fromSetup(Setup.parseFen(fen));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _tap(Offset local, double size) {
    final sqSize = size / 8;
    final f = (local.dx / sqSize).floor().clamp(0, 7), r = 7 - (local.dy / sqSize).floor().clamp(0, 7);
    final sq = Square.fromCoords(File(f), Rank(r));
    setState(() {
      final cur = pieces[sq];
      if (brush == null || (cur != null && cur.color == brush!.color && cur.role == brush!.role)) {
        pieces.remove(sq);
      } else {
        pieces[sq] = brush!;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    var b = Board.empty;
    for (final e in pieces.entries) {
      b = b.setPieceAt(e.key, e.value);
    }
    final shown = Chess.initial.copyWith(board: b);
    final ok = valid;
    return Scaffold(
      appBar: AppBar(title: const Text('Расстановка')),
      body: BoardLayout(
        board: LayoutBuilder(
          builder: (context, c) => GestureDetector(
            onTapUp: (d) => _tap(d.localPosition, c.maxWidth),
            child: AbsorbPointer(child: ChessBoard(position: shown)),
          ),
        ),
        children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.center, children: [
            for (final side in Side.values)
              for (final role in [Role.king, Role.queen, Role.rook, Role.bishop, Role.knight, Role.pawn])
                _brushButton(Piece(color: side, role: role)),
            IconButton.outlined(
              isSelected: brush == null,
              onPressed: () => setState(() => brush = null),
              icon: const Icon(Icons.backspace_outlined),
              tooltip: 'Стирать',
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            SegmentedButton<Side>(
              segments: const [
                ButtonSegment(value: Side.white, label: Text('Ход белых')),
                ButtonSegment(value: Side.black, label: Text('Ход чёрных')),
              ],
              selected: {turn},
              onSelectionChanged: (v) => setState(() => turn = v.first),
            ),
            OutlinedButton(onPressed: () => setState(() => pieces.clear()), child: const Text('Очистить')),
            OutlinedButton(
              onPressed: () => setState(() => pieces = {for (final (sq, pc) in Chess.initial.board.pieces) sq: pc}),
              child: const Text('Начальная'),
            ),
          ]),
        ),
        if (!ok)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: InfoBox('Позиция невозможна: нужен ровно один король каждого цвета, пешки не на 1-й и 8-й горизонталях, '
                'и не должно быть шаха стороне, которая не ходит.', color: Palette.warn),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(onPressed: ok ? () => Navigator.pop(context, fen) : null, child: const Text('Анализировать')),
        ),
      ]),
    );
  }

  Widget _brushButton(Piece p) {
    final sel = brush != null && brush!.color == p.color && brush!.role == p.role;
    return InkWell(
      onTap: () => setState(() => brush = p),
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: sel ? Palette.accent.withValues(alpha: 0.4) : Palette.surface,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Image.asset(pieceAsset(p)),
      ),
    );
  }
}
