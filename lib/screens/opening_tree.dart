import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../data/assets_db.dart';
import '../data/repertoire.dart';
import '../import.dart' show posKey;
import '../opening_tree.dart';
import '../store.dart';
import '../ui.dart';
import 'openings.dart';
import 'play.dart';

/// Дерево репертуара: продолжения из всех вариантов, «зачем», частота в своих партиях и статистика мастеров.
class OpeningTreeScreen extends StatefulWidget {
  final bool white;
  final List<String> startSans;
  final String? note;
  const OpeningTreeScreen({super.key, this.white = true, this.startSans = const [], this.note});
  @override
  State<OpeningTreeScreen> createState() => _OpeningTreeScreenState();
}

class _OpeningTreeScreenState extends State<OpeningTreeScreen> {
  late bool white = widget.white;
  late List<String> sans = [...widget.startSans];
  late Map<String, List<TreeMove>> tree;
  late Map<String, int> freq;
  String? note;

  @override
  void initState() {
    super.initState();
    note = widget.note;
    _rebuild();
    AssetsDb.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _rebuild() {
    final s = Store.instance;
    tree = buildTree(s.allLines, white);
    freq = gameFrequency(s.imported.followedBy(s.games), white);
  }

  void _play(String san) => setState(() {
    sans.add(san);
    note = null;
  });

  int _games(Position pos, TreeMove m) => freq[posKey(pos.play(parseUci(m.uci)!))] ?? 0;

  @override
  Widget build(BuildContext context) {
    final positions = replaySans(null, sans);
    final pos = positions.last;
    // Чаще встречавшиеся в своих партиях продолжения — первыми.
    final moves = [...?tree[posKey(pos)]]
      ..sort((a, b) {
        final byGames = _games(pos, b).compareTo(_games(pos, a));
        return byGames != 0 ? byGames : b.lines.length.compareTo(a.lines.length);
      });
    final last = sans.isEmpty ? null : parseUci(uciOfSan(positions[positions.length - 2], sans.last) ?? '');
    final line = _lineHere(moves);
    final number = '${pos.ply ~/ 2 + 1}${pos.turn == Side.white ? '.' : '...'}';
    return Scaffold(
      appBar: AppBar(title: const Text('Дерево дебютов')),
      body: BoardLayout(
        board: ChessBoard(
          position: pos,
          flipped: !white,
          movableSide: pos.turn,
          onMove: (uci) {
            final san = sanOf(pos, uci);
            if (san != null) _play(san);
          },
          lastMove: last == null ? null : (last.from, last.to),
          arrows: [
            for (final m in moves.take(3))
              if (parseUci(m.uci) case final mv?) BoardArrow(mv.from, mv.to),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(spacing: 6, children: [
              for (final w in [true, false])
                ChoiceChip(
                  label: Text(w ? 'Белыми' : 'Чёрными'),
                  showCheckmark: false,
                  selected: white == w,
                  onSelected: (_) => setState(() {
                    white = w;
                    sans = [];
                    note = null;
                    _rebuild();
                  }),
                ),
            ]),
          ),
          if (note != null) InfoBox(note!, color: Palette.warn),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              sans.isEmpty ? 'Начальная позиция' : movesToPgn(sans, russian: true),
              style: TextStyle(color: Palette.dim),
            ),
          ),
          Row(children: [
            IconButton(
              tooltip: 'В начало',
              onPressed: sans.isEmpty ? null : () => setState(() => sans = []),
              icon: const Icon(Icons.first_page),
            ),
            IconButton(
              tooltip: 'Ход назад',
              onPressed: sans.isEmpty ? null : () => setState(() => sans.removeLast()),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Разыграть с компьютером',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GameScreen(
                    level: levelForRating(Store.instance.gameRating),
                    userWhite: white,
                    checkMode: true,
                    startFen: sans.isEmpty ? null : pos.fen,
                    title: 'Розыгрыш дебюта',
                  ),
                ),
              ),
              icon: const Icon(Icons.sports_esports_outlined),
            ),
            if (line != null)
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => LineTrainerScreen(line: line)),
                    ).then((_) => setState(() {})),
                    icon: const Icon(Icons.psychology_alt_outlined),
                    label: const Text('Проверить по памяти'),
                  ),
                ),
              ),
          ]),
          if (moves.isEmpty)
            InfoBox(
              tree.containsKey(posKey(pos))
                  ? 'Здесь вариант заканчивается.'
                  : 'Позиции нет в вашем репертуаре за ${white ? 'белых' : 'чёрных'}. Свой вариант можно добавить кнопкой «+» в разделе «Дебюты».',
            ),
          for (final m in moves)
            ListTile(
              title: Text('$number ${ruSan(m.san)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                [
                  if (m.why.isNotEmpty) m.why,
                  [
                    'вариантов · ${m.lines.length}',
                    if (_games(pos, m) > 0) 'в ваших партиях · ${_games(pos, m)}',
                  ].join('  ·  '),
                ].join('\n'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _play(m.san),
            ),
          MastersPanel(sans: sans),
        ],
      ),
    );
  }

  /// Вариант для проверки по памяти: первый из проходящих через эту позицию.
  RepLine? _lineHere(List<TreeMove> moves) {
    final ids = {for (final m in moves) ...m.lines};
    return Store.instance.allLines.where((l) => ids.contains(l.id)).firstOrNull;
  }
}
