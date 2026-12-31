import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../data/assets_db.dart';
import '../data/repertoire.dart';
import '../import.dart' show posKey;
import '../logic.dart';
import '../opening_tree.dart';
import '../store.dart';
import '../ui.dart';
import 'opening_tree.dart';

/// Список дебютов и вариантов.
class OpeningsScreen extends StatefulWidget {
  const OpeningsScreen({super.key});
  @override
  State<OpeningsScreen> createState() => _OpeningsScreenState();
}

class _OpeningsScreenState extends State<OpeningsScreen> {
  String filter = 'Все';

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final groups = <String, List<RepLine>>{};
    for (final l in store.allLines) {
      if (filter == 'Чёрные' && l.white) continue;
      if (filter == 'Свои' && !l.custom) continue;
      if (filter.startsWith('1.') && (!l.white || l.moves.isEmpty || l.moves.first.san != filter.substring(2))) continue;
      groups.putIfAbsent('${l.opening} · ${l.white ? 'белыми' : 'чёрными'}', () => []).add(l);
    }
    // Сначала варианты, которые чаще встречаются в своих партиях и где больше ошибок.
    final freqW = gameFrequency(store.imported.followedBy(store.games), true);
    final freqB = gameFrequency(store.imported.followedBy(store.games), false);
    for (final lines in groups.values) {
      lines.sort((a, b) => _priority(b, b.white ? freqW : freqB).compareTo(_priority(a, a.white ? freqW : freqB)));
    }
    final due = store.dueCards().length;
    return Scaffold(
      appBar: AppBar(title: const Text('Дебюты'), actions: [
        IconButton(tooltip: 'Дерево дебютов', icon: const Icon(Icons.account_tree_outlined),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OpeningTreeScreen(white: filter != 'Чёрные')))),
        IconButton(tooltip: 'Добавить дебют', icon: const Icon(Icons.add_rounded),
          onPressed: () async {
            final count = store.customLines.length;
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const AddOpeningScreen()));
            if (mounted && count < store.customLines.length) setState(() => filter = 'Свои');
          }),
      ]),
      body: PageList(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReviewSessionScreen())).then((_) => setState(() {})),
              child: Text(due > 0 ? 'Повторить позиции · $due' : 'Повторение (10 минут)'),
            ),
          ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Wrap(spacing: 6, children: [
              for (final label in ['Все','1.e4','1.d4','Чёрные','Свои'])
                ChoiceChip(label: Text(label), showCheckmark: false, labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                  selected: label == filter, onSelected: (_) => setState(() => filter = label)),
            ])),
          if (groups.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Нажмите «+», чтобы добавить вариант из каталога или на доске.')),
          for (final e in groups.entries) ...[
            SectionLabel(e.key.toUpperCase()),
            for (final l in e.value)
              ListTile(
                leading: Icon(store.linePracticed.containsKey(l.id) ? Icons.check_circle : Icons.play_circle_outline,
                    color: store.linePracticed.containsKey(l.id) ? Palette.good : Palette.dim),
                title: Text(l.name),
                subtitle: Text([
                  _status(l),
                  if (_played(l, l.white ? freqW : freqB) > 0) 'в ваших партиях · ${_played(l, l.white ? freqW : freqB)}',
                ].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LineTrainerScreen(line: l))).then((_) => setState(() {})),
                onLongPress: l.custom ? () => _delete(l) : null,
              ),
          ],
        ],
      ),
    );
  }

  /// Сколько своих партий дошло до позиции после первых шести полуходов варианта.
  int _played(RepLine l, Map<String, int> freq) {
    final sans = [for (final m in l.moves.take(6)) m.san];
    final positions = replaySans(null, sans);
    return positions.length == sans.length + 1 ? freq[posKey(positions.last)] ?? 0 : 0;
  }

  int _priority(RepLine l, Map<String, int> freq) => _played(l, freq) + 2 * (Store.instance.lineErrors[l.id] ?? 0);

  String _status(RepLine l) {
    final s = Store.instance;
    final day = s.linePracticed[l.id];
    final errs = s.lineErrors[l.id] ?? 0;
    final moves = (l.moves.length + 1) ~/ 2;
    if (day == null) return '$moves ход. · ещё не пройден';
    return '$moves ход. · пройден без ошибок $day${errs > 0 ? ' · ошибок всего: $errs' : ''}';
  }

  Future<void> _delete(RepLine l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('Удалить «${l.name}»?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return;
    final s = Store.instance;
    s.customLines.removeWhere((x) => x.id == l.id);
    s.cards.removeWhere((_, c) => c.label == l.name && c.src == 'rep');
    await s.save();
    setState(() {});
  }
}

/// Прохождение варианта: «Изучение» — с подсказкой хода, «Проверка» — без неё.
class LineTrainerScreen extends StatefulWidget {
  final RepLine line;
  const LineTrainerScreen({super.key, required this.line});
  @override
  State<LineTrainerScreen> createState() => _LineTrainerScreenState();
}

class _LineTrainerScreenState extends State<LineTrainerScreen> {
  late List<Position> positions;
  int idx = 0; // сколько ходов варианта сыграно
  bool learn = true;
  String message = '';
  Color msgColor = Palette.accent;
  int mistakes = 0;
  bool awaitingRetry = false;

  RepLine get line => widget.line;
  Side get userSide => line.white ? Side.white : Side.black;

  @override
  void initState() {
    super.initState();
    learn = Store.instance.linePracticed[line.id] == null;
    _restart();
  }

  void _restart() {
    positions = [Chess.initial];
    idx = 0;
    mistakes = 0;
    awaitingRetry = false;
    message = learn ? 'Изучение: повторяйте ходы по стрелке и читайте, зачем они.' : 'Проверка: сыграйте вариант по памяти.';
    msgColor = Palette.accent;
    _autoplay();
  }

  bool get done => idx >= line.moves.length;

  void _autoplay() {
    // Ходы соперника играем сами.
    Future.doWhile(() async {
      if (!mounted || done || positions.last.turn == userSide) return false;
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted) return false;
      final m = line.moves[idx];
      final mv = positions.last.parseSan(m.san);
      if (mv == null) {
        setState(() => message = 'Ошибка в данных варианта: ход ${m.san} нелегален.');
        return false;
      }
      setState(() {
        positions.add(positions.last.play(mv));
        idx++;
        final reply = m.why.isEmpty ? 'Соперник: ${ruSan(m.san)}' : '${ruSan(m.san)}: ${m.why}';
        // Объяснение своего хода не затираем: показываем его вместе с ответом соперника.
        message = msgColor == Palette.good ? '$message\n$reply' : reply;
        msgColor = Palette.dim;
      });
      if (done) _finish();
      return true;
    });
  }

  void _onMove(String uci) {
    if (done) return;
    final pos = positions.last;
    final expected = line.moves[idx];
    final expUci = uciOfSan(pos, expected.san);
    if (uci == expUci) {
      final next = pos.play(parseUci(uci)!);
      setState(() {
        positions.add(next);
        idx++;
        message = '${ruSan(expected.san)} — верно. ${expected.why}';
        msgColor = Palette.good;
        awaitingRetry = false;
      });
      if (done) {
        _finish();
      } else {
        _autoplay();
      }
      return;
    }
    // Ошибка: показываем правильный ход и ставим карточку на повторение завтра.
    final played = sanOf(pos, uci) ?? uci;
    setState(() {
      mistakes++;
      awaitingRetry = true;
      message = 'Не ${ruSan(played)}. Правильно: ${ruSan(expected.san)}. ${expected.why}';
      msgColor = Palette.bad;
    });
    if (!learn && expUci != null) {
      final s = Store.instance;
      s.addMistakeCard(newMistakeCard(
        fen: pos.fen,
        uci: expUci,
        san: expected.san,
        label: line.name,
        why: expected.why,
        today: DateTime.now(),
      ));
      s.lineErrors[line.id] = (s.lineErrors[line.id] ?? 0) + 1;
      s.save();
    }
  }

  void _finish() {
    final s = Store.instance;
    s.markActive();
    if (!learn && mistakes == 0) s.linePracticed[line.id] = dayKey(DateTime.now());
    s.save();
    setState(() {
      message = learn
          ? 'Вариант пройден. Теперь переключитесь на «Проверку» и сыграйте его по памяти.'
          : mistakes == 0
              ? 'Без ошибок! Вариант засчитан.'
              : 'Готово. Ошибок: $mistakes — эти позиции попадут в повторение завтра.';
      msgColor = mistakes == 0 ? Palette.good : Palette.warn;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pos = positions.last;
    final userTurn = !done && pos.turn == userSide;
    BoardArrow? arrow;
    if (userTurn && (learn || awaitingRetry)) {
      final u = uciOfSan(pos, line.moves[idx].san);
      final m = u == null ? null : parseUci(u);
      if (m != null) arrow = BoardArrow(m.from, m.to);
    }
    NormalMove? last;
    if (positions.length > 1) {
      last = positions[positions.length - 2].parseSan(line.moves[idx - 1].san) as NormalMove?;
    }
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: Tooltip(message: line.name, child: Text(line.name,
          maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.15)))),
      body: BoardLayout(
        board: ChessBoard(
          position: pos,
          flipped: !line.white,
          movableSide: userTurn ? userSide : null,
          onMove: _onMove,
          lastMove: last == null ? null : (last.from, last.to),
          arrows: [?arrow],
        ),
        children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Изучение')),
              ButtonSegment(value: false, label: Text('Проверка')),
            ],
            selected: {learn},
            onSelectionChanged: (v) => setState(() {
              learn = v.first;
              _restart();
            }),
          ),
        ),
        if (idx > 0) MoveStrip(labels: [for (final m in line.moves.take(idx)) ruSan(m.san)], current: idx - 1),
        InfoBox(message, color: msgColor),
        MastersPanel(sans: [for (final m in line.moves.take(idx)) m.san]),
        if (done)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(alignment: WrapAlignment.spaceBetween, children: [
              OutlinedButton(onPressed: () => setState(_restart), child: const Text('Ещё раз')),
              const SizedBox(width: 8),
              if (learn)
                FilledButton(
                  onPressed: () => setState(() {
                    learn = false;
                    _restart();
                  }),
                  child: const Text('К проверке'),
                ),
            ]),
          ),
      ]),
    );
  }
}

/// «10 минут повторения»: сначала карточки к повторению, потом проверка вариантов.
class ReviewSessionScreen extends StatefulWidget {
  /// Свой набор карточек (например, ошибки из моих партий); по умолчанию — карточки к повторению.
  final List<SrsCard>? cards;
  final String title;
  const ReviewSessionScreen({super.key, this.cards, this.title = 'Повторение дебютов'});
  @override
  State<ReviewSessionScreen> createState() => _ReviewSessionScreenState();
}

class _ReviewSessionScreenState extends State<ReviewSessionScreen> {
  static const sessionSeconds = 600;
  late final List<SrsCard> queue = widget.cards ?? Store.instance.dueCards();
  int i = 0;
  int correct = 0;
  int wrong = 0;
  int secondsLeft = sessionSeconds;
  Timer? timer;
  SrsCard? answered; // после ответа показываем результат
  bool lastCorrect = false;
  String? playedUci;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => secondsLeft = math.max(0, secondsLeft - 1));
      if (secondsLeft == 0) timer?.cancel();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  bool get finished => i >= queue.length || secondsLeft == 0;

  void _onMove(String uci) {
    final c = queue[i];
    final ok = uci == c.uci;
    c.answer(ok, DateTime.now());
    final s = Store.instance;
    s.markActive();
    s.save();
    setState(() {
      answered = c;
      lastCorrect = ok;
      playedUci = uci;
      ok ? correct++ : wrong++;
    });
  }

  void _next() => setState(() {
        answered = null;
        playedUci = null;
        i++;
      });

  @override
  Widget build(BuildContext context) {
    final mm = (secondsLeft ~/ 60).toString().padLeft(2, '0');
    final ss = (secondsLeft % 60).toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [Padding(padding: const EdgeInsets.only(right: 16), child: Center(child: Text('$mm:$ss')))],
      ),
      body: finished ? _summary() : _card(queue[i]),
    );
  }

  Widget _summary() {
    final lines = Store.instance.allLines;
    final s = Store.instance;
    // Варианты для проверки: сначала не пройденные и с ошибками.
    final toTest = [...lines]..sort((a, b) {
        final pa = s.linePracticed[a.id] ?? '', pb = s.linePracticed[b.id] ?? '';
        return pa.compareTo(pb);
      });
    return ListView(padding: const EdgeInsets.all(16), children: [
      InfoBox(
        queue.isEmpty
            ? 'Карточек к повторению нет. Пройдите варианты в режиме проверки — ошибки попадут в повторение.'
            : 'Сессия окончена: верно $correct, ошибок $wrong. Следующие повторения — по расписанию (1 → 3 → 7 дней).',
        color: Palette.good,
      ),
      const SectionLabel('ПРОВЕРИТЬ ВАРИАНТЫ'),
      for (final l in toTest.take(6))
        ListTile(
          title: Text(l.name),
          subtitle: Text('${l.opening} · ${s.linePracticed[l.id] == null ? 'не пройден' : 'пройден ${s.linePracticed[l.id]}'}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LineTrainerScreen(line: l))),
        ),
    ]);
  }

  Widget _card(SrsCard c) {
    final pos = posFromFen(c.fen);
    final side = pos.turn;
    BoardArrow? arrow;
    if (answered != null) {
      final m = parseUci(c.uci)!;
      arrow = BoardArrow(m.from, m.to, lastCorrect ? const Color(0xCC15781B) : const Color(0xCC3692E7));
    }
    final src = c.src == 'games' ? 'Из ваших партий' : c.label;
    return BoardLayout(
        board: ChessBoard(
        position: pos,
        flipped: side == Side.black,
        movableSide: answered == null ? side : null,
        onMove: _onMove,
        arrows: [?arrow],
      ),
        children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Text('${i + 1} из ${queue.length} · $src', style: const TextStyle(color: Palette.dim)),
      ),
      if (answered == null)
        InfoBox('Ход ${side == Side.white ? 'белых' : 'чёрных'}. Какой ход по вашему репертуару?')
      else
        InfoBox(
          lastCorrect
              ? 'Верно: ${ruSan(c.san)}. ${c.why}\nСледующее повторение: ${c.due}.'
              : 'Правильно: ${ruSan(c.san)}${playedUci != null ? ' (вы сыграли ${ruSan(sanOf(pos, playedUci!) ?? playedUci!)})' : ''}. ${c.why}\nПовторим завтра.',
          color: lastCorrect ? Palette.good : Palette.bad,
        ),
      if (answered != null)
        Padding(padding: const EdgeInsets.all(12), child: FilledButton(onPressed: _next, child: const Text('Дальше'))),
    ]);
  }
}

/// Добавление своего дебюта: из каталога Lichess или вручную на доске.
class AddOpeningScreen extends StatefulWidget {
  const AddOpeningScreen({super.key});
  @override
  State<AddOpeningScreen> createState() => _AddOpeningScreenState();
}

class _AddOpeningScreenState extends State<AddOpeningScreen> {
  String query = '';
  // Ручной ввод
  final positions = <Position>[Chess.initial];
  final sans = <String>[];
  final comments = <String>[];
  bool white = true;
  final nameCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    AssetsDb.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    nameCtl.dispose();
    super.dispose();
  }

  Future<void> _addFromCatalog(OpeningName o) async {
    final side = await showDialog<bool>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(o.name),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(c, true), child: const Text('Учить за белых')),
          SimpleDialogOption(onPressed: () => Navigator.pop(c, false), child: const Text('Учить за чёрных')),
        ],
      ),
    );
    if (side == null) return;
    final line = RepLine(
      'custom-${DateTime.now().millisecondsSinceEpoch}',
      o.name.split(':').first,
      o.name,
      side,
      [for (final s in o.sans) RepMove(s, '')],
      custom: true,
    );
    await _save(line);
  }

  Future<void> _save(RepLine line) async {
    final s = Store.instance;
    s.customLines.add(line);
    await s.save();
    if (mounted) {
      toast(context, 'Добавлено: ${line.name}');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Новый дебют'),
          bottom: const TabBar(tabs: [Tab(text: 'Из каталога'), Tab(text: 'Вручную')]),
        ),
        body: TabBarView(children: [_catalog(), _manual()]),
      ),
    );
  }

  Widget _catalog() {
    final db = AssetsDb.instance;
    final results = db.search(query);
    return ListView(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          decoration: const InputDecoration(hintText: 'Название (англ.) или ECO, напр. «Caro-Kann» или «B12»', prefixIcon: Icon(Icons.search)),
          onChanged: (v) => setState(() => query = v),
        ),
      ),
      if (db.openings.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
      for (final o in results)
        ListTile(
          title: Text(o.name),
          subtitle: Text('${o.eco} · ${movesToPgn(o.sans, russian: true)}', maxLines: 2, overflow: TextOverflow.ellipsis),
          onTap: () => _addFromCatalog(o),
        ),
    ]);
  }

  Widget _manual() {
    final pos = positions.last;
    return BoardLayout(
        board: ChessBoard(
        position: pos,
        movableSide: pos.turn,
        onMove: (uci) {
          final (next, san) = pos.makeSan(parseUci(uci)!);
          setState(() {
            positions.add(next);
            sans.add(san);
            comments.add('');
          });
        },
      ),
        children: [
      MoveStrip(labels: sans.map(ruSan).toList(), current: sans.length - 1),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(alignment: WrapAlignment.spaceBetween, children: [
          OutlinedButton.icon(
            onPressed: sans.isEmpty
                ? null
                : () => setState(() {
                      positions.removeLast();
                      sans.removeLast();
                      comments.removeLast();
                    }),
            icon: const Icon(Icons.undo),
            label: const Text('Назад'),
          ),
          if (sans.isNotEmpty)
            TextButton(
              onPressed: () async {
                final ctl = TextEditingController(text: comments.last);
                final t = await showDialog<String>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: Text('Зачем ${ruSan(sans.last)}?'),
                    content: TextField(controller: ctl, maxLines: 3, autofocus: true),
                    actions: [TextButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Готово'))],
                  ),
                );
                ctl.dispose();
                if (t != null) setState(() => comments[comments.length - 1] = t.trim());
              },
              child: const Text('Пояснение к ходу'),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: nameCtl,
          decoration: const InputDecoration(labelText: 'Название варианта'),
          onChanged: (_) => setState(() {}),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SegmentedButton<bool>(
          segments: const [ButtonSegment(value: true, label: Text('За белых')), ButtonSegment(value: false, label: Text('За чёрных'))],
          selected: {white},
          onSelectionChanged: (v) => setState(() => white = v.first),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: FilledButton(
          onPressed: sans.length < 2 || nameCtl.text.trim().isEmpty
              ? null
              : () => _save(RepLine(
                    'custom-${DateTime.now().millisecondsSinceEpoch}',
                    'Мои дебюты',
                    nameCtl.text.trim(),
                    white,
                    [for (var k = 0; k < sans.length; k++) RepMove(sans[k], comments[k])],
                    custom: true,
                  )),
          child: const Text('Сохранить вариант'),
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, 24),
        child: Text('Сыграйте ходы за обе стороны. Для своих ходов можно добавить пояснение «зачем».', style: TextStyle(color: Palette.dim)),
      ),
    ]);
  }
}
