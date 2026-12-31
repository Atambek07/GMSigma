import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'chess.dart';
import 'store.dart';

const boardStyles = [
  ('Лес', Color(0xFFE8EBD2), Color(0xFF75976B)),
  ('Орех', Color(0xFFF0D9B5), Color(0xFFB58863)),
  ('Сланец', Color(0xFFE0E9F0), Color(0xFF718BA3)),
];
const _lastMove = Color(0x99EDDF53);
const _selected = Color(0x8014551E);
const _check = Color(0xCCE53935);

class BoardArrow {
  final Square from;
  final Square to;
  final Color color;
  const BoardArrow(this.from, this.to, [this.color = const Color(0xCC15781B)]);
}

/// Шахматная доска. Ходы передаются в [onMove] в стандартном UCI (рокировка e1g1).
class ChessBoard extends StatefulWidget {
  final Position position;
  final bool flipped;
  final Side? movableSide; // null — доска только для просмотра
  final void Function(String uci)? onMove;
  final (Square, Square)? lastMove;
  final Map<Square, Color> highlights;
  final List<BoardArrow> arrows;

  const ChessBoard({
    super.key,
    required this.position,
    this.flipped = false,
    this.movableSide,
    this.onMove,
    this.lastMove,
    this.highlights = const {},
    this.arrows = const [],
  });

  @override
  State<ChessBoard> createState() => _ChessBoardState();
}

class _ChessBoardState extends State<ChessBoard> {
  Square? _selectedSq;
  Map<Square, Set<Square>> _dests = {};
  Square? _dragFrom;
  Offset? _dragPos;

  @override
  void initState() {
    super.initState();
    _computeDests();
  }

  @override
  void didUpdateWidget(ChessBoard old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position || old.movableSide != widget.movableSide) {
      _selectedSq = null;
      _computeDests();
    }
    // Звук и вибрация только на один новый ход, а не на перемотку разбора.
    if (old.position != widget.position && widget.position.ply == old.position.ply + 1) {
      final s = Store.instance;
      if (s.moveSound) SystemSound.play(SystemSoundType.click);
      if (s.haptics) HapticFeedback.selectionClick();
    }
  }

  void _computeDests() {
    final pos = widget.position;
    if (widget.movableSide == null || pos.turn != widget.movableSide || pos.isGameOver) {
      _dests = {};
      return;
    }
    // Рокировку показываем только ходом короля на g/c, без «короля на ладью».
    final own = pos.board.bySide(pos.turn);
    _dests = {
      for (final e in makeLegalMoves(pos).entries) e.key: e.value.where((s) => !own.has(s)).toSet(),
    };
  }

  Square _squareAt(Offset local, double size) {
    final sq = size / 8;
    var file = (local.dx / sq).floor().clamp(0, 7);
    var rank = 7 - (local.dy / sq).floor().clamp(0, 7);
    if (widget.flipped) {
      file = 7 - file;
      rank = 7 - rank;
    }
    return Square.fromCoords(File(file), Rank(rank));
  }

  Offset _squareOrigin(Square s, double size) {
    final sq = size / 8;
    final f = widget.flipped ? 7 - s.file.value : s.file.value;
    final r = widget.flipped ? s.rank.value : 7 - s.rank.value;
    return Offset(f * sq, r * sq);
  }

  Future<void> _tryMove(Square from, Square to) async {
    if (!(_dests[from]?.contains(to) ?? false)) return;
    final piece = widget.position.board.pieceAt(from);
    Role? promo;
    if (piece?.role == Role.pawn && (to.rank == Rank.eighth || to.rank == Rank.first)) {
      promo = await _askPromotion(piece!.color);
      if (promo == null) return;
    }
    setState(() => _selectedSq = null);
    widget.onMove?.call(NormalMove(from: from, to: to, promotion: promo).uci);
  }

  Future<Role?> _askPromotion(Side color) => showDialog<Role>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Превращение'),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final r in [Role.queen, Role.rook, Role.bishop, Role.knight])
                  InkWell(
                    onTap: () => Navigator.pop(ctx, r),
                    child: SizedBox.square(dimension: 56, child: PieceView(Piece(color: color, role: r))),
                  ),
              ],
            ),
          ],
        ),
      );

  void _onTap(Square sq) {
    final own = widget.position.board.pieceAt(sq)?.color == widget.movableSide;
    if (_selectedSq != null && _selectedSq != sq && (_dests[_selectedSq!]?.contains(sq) ?? false)) {
      _tryMove(_selectedSq!, sq);
      return;
    }
    setState(() => _selectedSq = (own && _selectedSq != sq && _dests.containsKey(sq)) ? sq : null);
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(builder: (context, c) {
        final size = c.maxWidth;
        final sq = size / 8;
        final pos = widget.position;
        final interactive = _dests.isNotEmpty;
        final checkSq = pos.isCheck ? pos.board.kingOf(pos.turn) : null;
        final hl = <Square, Color>{
          if (widget.lastMove != null) widget.lastMove!.$1: _lastMove,
          if (widget.lastMove != null) widget.lastMove!.$2: _lastMove,
          ...widget.highlights,
          ?_selectedSq: _selected,
          ?checkSq: _check,
        };
        final targets = _selectedSq != null ? _dests[_selectedSq!] ?? const <Square>{} : const <Square>{};
        return GestureDetector(
          onTapUp: interactive ? (d) => _onTap(_squareAt(d.localPosition, size)) : null,
          onPanStart: interactive
              ? (d) {
                  final s = _squareAt(d.localPosition, size);
                  if (_dests.containsKey(s)) {
                    setState(() {
                      _dragFrom = s;
                      _selectedSq = s;
                      _dragPos = d.localPosition;
                    });
                  }
                }
              : null,
          onPanUpdate: interactive ? (d) => setState(() => _dragPos = d.localPosition) : null,
          onPanEnd: interactive
              ? (_) {
                  final from = _dragFrom;
                  final p = _dragPos;
                  setState(() {
                    _dragFrom = null;
                    _dragPos = null;
                  });
                  if (from != null && p != null) {
                    final to = _squareAt(p, size);
                    if (to != from) _tryMove(from, to);
                  }
                }
              : null,
          child: Stack(children: [
            CustomPaint(
              size: Size(size, size),
              painter: _BoardPainter(widget.flipped, hl, targets, pos.board.occupied),
            ),
            for (final (s, piece) in pos.board.pieces)
              if (s != _dragFrom)
                if (Store.instance.animations && widget.lastMove?.$2 == s && widget.lastMove?.$1 != s)
                  // Короткий проезд фигуры с поля хода; новый ключ — новая анимация только для новой позиции.
                  TweenAnimationBuilder<Offset>(
                    key: ValueKey('${pos.fen}|$s'),
                    tween: Tween(begin: _squareOrigin(widget.lastMove!.$1, size), end: _squareOrigin(s, size)),
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    builder: (_, o, child) => Positioned(left: o.dx, top: o.dy, width: sq, height: sq, child: child!),
                    child: IgnorePointer(child: PieceView(piece)),
                  )
                else
                  Positioned(
                    left: _squareOrigin(s, size).dx,
                    top: _squareOrigin(s, size).dy,
                    width: sq,
                    height: sq,
                    child: IgnorePointer(child: PieceView(piece)),
                  ),
            if (widget.arrows.isNotEmpty)
              IgnorePointer(
                child: CustomPaint(
                  size: Size(size, size),
                  painter: _ArrowPainter(widget.arrows, (s) => _squareOrigin(s, size) + Offset(sq / 2, sq / 2), sq),
                ),
              ),
            if (_dragFrom != null && _dragPos != null && pos.board.pieceAt(_dragFrom!) != null)
              Positioned(
                left: _dragPos!.dx - sq * 0.75,
                top: _dragPos!.dy - sq * 1.25,
                width: sq * 1.5,
                height: sq * 1.5,
                child: IgnorePointer(child: PieceView(pos.board.pieceAt(_dragFrom!)!)),
              ),
          ]),
        );
      }),
    );
  }
}

String pieceAsset(Piece p) => 'assets/pieces/${p.color == Side.white ? 'w' : 'b'}${p.role.uppercaseLetter}.png';

const _glyphs = {
  Role.king: '\u265A',
  Role.queen: '\u265B',
  Role.rook: '\u265C',
  Role.bishop: '\u265D',
  Role.knight: '\u265E',
  Role.pawn: '\u265F',
};

/// Фигура выбранного набора: рисунок из assets или символ шрифта (без дополнительных файлов).
class PieceView extends StatelessWidget {
  final Piece piece;
  final int? set; // null — набор из настроек
  const PieceView(this.piece, {super.key, this.set});

  @override
  Widget build(BuildContext context) {
    if ((set ?? Store.instance.pieceSet) != 1) return Image.asset(pieceAsset(piece), gaplessPlayback: true);
    final white = piece.color == Side.white;
    final edge = white ? Colors.black : Colors.white70;
    // Символ пешки Android показывает цветным эмодзи даже с U+FE0E, поэтому пешку рисуем сами.
    if (piece.role == Role.pawn) return CustomPaint(painter: _PawnPainter(white ? Colors.white : Colors.black, edge));
    return FittedBox(
      child: Text(
        // U+FE0E просит текстовое начертание, иначе пешка может стать эмодзи.
        '${_glyphs[piece.role]}\uFE0E',
        style: TextStyle(
          color: white ? Colors.white : Colors.black,
          height: 1.1,
          shadows: [for (final o in const [Offset(1, 1), Offset(-1, -1), Offset(1, -1), Offset(-1, 1)]) Shadow(color: edge, offset: o)],
        ),
      ),
    );
  }
}

class _PawnPainter extends CustomPainter {
  final Color fill, edge;
  _PawnPainter(this.fill, this.edge);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..addOval(Rect.fromCircle(center: Offset(w * .5, h * .33), radius: w * .13))
      ..addPath(
        Path()
          ..moveTo(w * .4, h * .44)
          ..lineTo(w * .6, h * .44)
          ..lineTo(w * .68, h * .72)
          ..lineTo(w * .32, h * .72)
          ..close(),
        Offset.zero,
      )
      ..addRRect(RRect.fromLTRBR(w * .24, h * .72, w * .76, h * .82, Radius.circular(w * .04)));
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(path, Paint()
      ..color = edge
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .035);
  }

  @override
  bool shouldRepaint(_PawnPainter old) => old.fill != fill || old.edge != edge;
}

class _BoardPainter extends CustomPainter {
  final bool flipped;
  final Map<Square, Color> hl;
  final Set<Square> targets;
  final SquareSet occupied;
  _BoardPainter(this.flipped, this.hl, this.targets, this.occupied);

  @override
  void paint(Canvas canvas, Size size) {
    final (_, light, dark) = boardStyles[Store.instance.boardStyle.clamp(0, boardStyles.length - 1)];
    final sq = size.width / 8;
    final paint = Paint();
    for (var f = 0; f < 8; f++) {
      for (var r = 0; r < 8; r++) {
        final file = flipped ? 7 - f : f;
        final rank = flipped ? r : 7 - r;
        final s = Square.fromCoords(File(file), Rank(rank));
        final rect = Rect.fromLTWH(f * sq, r * sq, sq, sq);
        paint.color = (file + rank).isOdd ? light : dark;
        canvas.drawRect(rect, paint);
        final h = hl[s];
        if (h != null) {
          paint.color = h;
          canvas.drawRect(rect, paint);
        }
        if (targets.contains(s)) {
          paint.color = const Color(0x6614551E);
          if (occupied.has(s)) {
            canvas.drawCircle(rect.center, sq * 0.47, paint..style = PaintingStyle.stroke..strokeWidth = sq * 0.08);
            paint.style = PaintingStyle.fill;
          } else {
            canvas.drawCircle(rect.center, sq * 0.15, paint);
          }
        }
      }
    }
    // Координаты в углах, как у Lichess.
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < 8; i++) {
      final file = flipped ? 7 - i : i;
      final rank = flipped ? i + 1 : 8 - i;
      tp.text = TextSpan(
        text: 'abcdefgh'[file],
        style: TextStyle(fontSize: sq * 0.2, fontWeight: FontWeight.w600, color: (file + (flipped ? 7 : 0)).isEven ? light : dark),
      );
      tp.layout();
      tp.paint(canvas, Offset((i + 1) * sq - tp.width - 2, size.height - tp.height));
      tp.text = TextSpan(
        text: '$rank',
        style: TextStyle(fontSize: sq * 0.2, fontWeight: FontWeight.w600, color: i.isEven ? dark : light),
      );
      tp.layout();
      tp.paint(canvas, Offset(2, i * sq + 1));
    }
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}

class _ArrowPainter extends CustomPainter {
  final List<BoardArrow> arrows;
  final Offset Function(Square) center;
  final double sq;
  _ArrowPainter(this.arrows, this.center, this.sq);

  @override
  void paint(Canvas canvas, Size size) {
    for (final a in arrows) {
      final p1 = center(a.from), p2 = center(a.to);
      final dir = (p2 - p1);
      final len = dir.distance;
      if (len == 0) continue;
      final u = dir / len;
      final head = sq * 0.45;
      final end = p2 - u * head;
      final paint = Paint()
        ..color = a.color
        ..strokeWidth = sq * 0.18
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p1 + u * sq * 0.2, end, paint);
      final n = Offset(-u.dy, u.dx);
      final path = Path()
        ..moveTo(p2.dx, p2.dy)
        ..lineTo((end + n * head * 0.7).dx, (end + n * head * 0.7).dy)
        ..lineTo((end - n * head * 0.7).dx, (end - n * head * 0.7).dy)
        ..close();
      canvas.drawPath(path, Paint()..color = a.color);
    }
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => true;
}
