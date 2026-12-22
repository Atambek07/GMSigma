import 'package:dartchess/dartchess.dart';

export 'package:dartchess/dartchess.dart';

/// Хелперы поверх dartchess.

Position posFromFen(String? fen) => fen == null ? Chess.initial : Chess.fromSetup(Setup.parseFen(fen));

NormalMove? parseUci(String uci) {
  final m = Move.parse(uci);
  return m is NormalMove ? m : null;
}

/// SAN по UCI; null, если ход нелегален.
String? sanOf(Position pos, String uci) {
  final m = parseUci(uci);
  if (m == null || !pos.isLegal(m)) return null;
  return pos.makeSan(m).$2;
}

/// UCI по SAN; рокировка всегда в виде e1g1/e1c1.
String? uciOfSan(Position pos, String san) {
  final m = pos.parseSan(san);
  if (m is! NormalMove) return null;
  return standardUci(pos, m);
}

String standardUci(Position pos, NormalMove m) {
  final piece = pos.board.pieceAt(m.from);
  if (piece?.role == Role.king && pos.board.bySide(pos.turn).has(m.to)) {
    // Рокировка в формате «король на ладью» → стандартный.
    final kingSide = m.to.file > m.from.file;
    final to = Square.fromCoords(kingSide ? File.g : File.c, m.from.rank);
    return NormalMove(from: m.from, to: to).uci;
  }
  return m.uci;
}

/// Все позиции партии: [старт, после 1-го полухода, ...]. Обрывается на первом нелегальном ходе.
List<Position> replaySans(String? startFen, List<String> sans) {
  final out = <Position>[posFromFen(startFen)];
  for (final s in sans) {
    final m = out.last.parseSan(s);
    if (m == null) break;
    out.add(out.last.play(m));
  }
  return out;
}

/// SAN с русскими буквами фигур: Кр, Ф, Л, С, К.
String ruSan(String san) {
  if (san.startsWith('O-O')) return san.replaceAll('O', '0');
  const map = {'K': 'Кр', 'Q': 'Ф', 'R': 'Л', 'B': 'С', 'N': 'К'};
  final b = StringBuffer();
  for (var i = 0; i < san.length; i++) {
    b.write(map[san[i]] ?? san[i]);
  }
  return b.toString();
}

const pieceValue = {Role.pawn: 1, Role.knight: 3, Role.bishop: 3, Role.rook: 5, Role.queen: 9, Role.king: 100};

const roleRu = {
  Role.pawn: 'пешка',
  Role.knight: 'конь',
  Role.bishop: 'слон',
  Role.rook: 'ладья',
  Role.queen: 'ферзь',
  Role.king: 'король',
};

const roleRuAcc = {
  Role.pawn: 'пешку',
  Role.knight: 'коня',
  Role.bishop: 'слона',
  Role.rook: 'ладью',
  Role.queen: 'ферзя',
  Role.king: 'короля',
};

/// Фигуры стороны [side], которые висят: атакованы и не защищены,
/// или атакованы более дешёвой фигурой.
List<Square> hangingPieces(Position pos, Side side) {
  final board = pos.board;
  final out = <Square>[];
  for (final sq in board.bySide(side).squares) {
    final piece = board.pieceAt(sq)!;
    if (piece.role == Role.king) continue;
    final attackers = board.attacksTo(sq, side.opposite);
    if (attackers.isEmpty) continue;
    final defenders = board.attacksTo(sq, side);
    final cheapest = attackers.squares.map((s) => pieceValue[board.roleAt(s)!]!).reduce((a, b) => a < b ? a : b);
    if (defenders.isEmpty || cheapest < pieceValue[piece.role]!) out.add(sq);
  }
  return out;
}

/// Что атакует фигура, стоящая на [sq]: поля с фигурами соперника.
List<Square> attackedBy(Position pos, Square sq) {
  final piece = pos.board.pieceAt(sq);
  if (piece == null) return const [];
  final targets = attacks(piece, sq, pos.board.occupied) & pos.board.bySide(piece.color.opposite);
  return targets.squares.toList();
}

/// Материал стороны в пешках (без короля).
int material(Position pos, Side side) {
  var sum = 0;
  for (final sq in pos.board.bySide(side).squares) {
    final r = pos.board.roleAt(sq)!;
    if (r != Role.king) sum += pieceValue[r]!;
  }
  return sum;
}

/// PGN-строка ходов: «1. d4 d5 2. c4 ...».
String movesToPgn(List<String> sans, {int startPly = 0, bool russian = false}) {
  final b = StringBuffer();
  for (var i = 0; i < sans.length; i++) {
    final ply = startPly + i;
    if (ply.isEven) b.write('${ply ~/ 2 + 1}. ');
    if (i == 0 && ply.isOdd) b.write('${ply ~/ 2 + 1}... ');
    b.write('${russian ? ruSan(sans[i]) : sans[i]} ');
  }
  return b.toString().trim();
}
