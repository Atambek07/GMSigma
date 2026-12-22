import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../store.dart';
import '../ui.dart';

/// Просмотр сохранённой партии.
class ReviewScreen extends StatefulWidget {
  final SavedGame game;
  const ReviewScreen({super.key, required this.game});
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final List<Position> positions = replaySans(widget.game.startFen, widget.game.sans);
  late int ply = positions.length - 1;
  late bool flipped = !widget.game.userWhite;

  @override
  Widget build(BuildContext context) {
    final sans = widget.game.sans.take(positions.length - 1).toList();
    NormalMove? last;
    if (ply > 0) last = positions[ply - 1].parseSan(sans[ply - 1]) as NormalMove?;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Партия'),
        actions: [IconButton(icon: const Icon(Icons.swap_vert), onPressed: () => setState(() => flipped = !flipped))],
      ),
      body: ListView(children: [
        ChessBoard(position: positions[ply], flipped: flipped, lastMove: last == null ? null : (last.from, last.to)),
        MoveStrip(labels: sans.map(ruSan).toList(), current: ply - 1, startPly: positions.first.ply, onTap: (i) => setState(() => ply = i + 1)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.first_page), onPressed: () => setState(() => ply = 0)),
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: ply > 0 ? () => setState(() => ply--) : null),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: ply < positions.length - 1 ? () => setState(() => ply++) : null),
          IconButton(icon: const Icon(Icons.last_page), onPressed: () => setState(() => ply = positions.length - 1)),
        ]),
      ]),
    );
  }
}
