import 'package:material_ui/material_ui.dart';

import '../analysis.dart';
import '../board.dart';
import '../chess.dart';
import '../data/assets_db.dart';
import '../import.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';
import 'openings.dart';
import 'play.dart';

/// Мои партии с Lichess и Chess.com: загрузка, статистика дебютов, ошибки и тренировка.
class MyGamesScreen extends StatefulWidget {
  const MyGamesScreen({super.key});
  @override
  State<MyGamesScreen> createState() => _MyGamesScreenState();
}

class _MyGamesScreenState extends State<MyGamesScreen> {
  bool history = true;
  String? status;
  bool busy = false;
  double? progress;
  bool cancel = false;

  @override
  void initState() {
    super.initState();
    AssetsDb.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    cancel = true;
    super.dispose();
  }

  Future<void> _import(String site) async {
    final s = Store.instance;
    setState(() {
      busy = true;
      status = 'Загрузка с ${site == 'lichess' ? 'Lichess' : 'Chess.com'}…';
      progress = null;
    });
    final imp = GameImporter();
    try {
      final games = site == 'lichess' ? await imp.lichess(s.lichessNick) : await imp.chesscom(s.chesscomNick);
      final added = mergeImported(s, games);
      await s.save(importedToo: true);
      status = 'Загружено партий: ${games.length}, новых: $added.';
    } catch (e) {
      status = importErrorText(e);
    } finally {
      imp.close();
      if (mounted) setState(() => busy = false);
    }
  }

  String _openingOf(SavedGame g) {
    final n = AssetsDb.instance.nameFor(g.sans);
    return n == null ? 'Неизвестный дебют' : n.name.split(':').first;
  }

  Future<void> _analyse() async {
    final s = Store.instance;
    final todo = s.imported.where((g) => !s.analyzedImported.contains(g.id)).take(30).toList();
    if (todo.isEmpty) {
      setState(() => status = 'Все загруженные партии уже проверены.');
      return;
    }
    setState(() {
      busy = true;
      cancel = false;
      progress = 0;
      status = 'Ищу ошибки в дебютах: 0 из ${todo.length}';
    });
    final repW = repertoireMoves(s.allLines, true);
    final repB = repertoireMoves(s.allLines, false);
    final eval = stockfishEvaluator(depth: 9);
    var found = 0;
    try {
      for (var i = 0; i < todo.length; i++) {
        if (cancel) break;
        final g = todo[i];
        final issues = await findOpeningIssues(g, g.userWhite ? repW : repB, eval, _openingOf(g));
        for (final o in issues) {
          s.openingIssues.add(o.toJson());
          // Автоматическая тренировка: каждая позиция становится карточкой повторения.
          s.addMistakeCard(newMistakeCard(
            fen: o.fen,
            uci: o.bestUci,
            san: o.bestSan,
            label: o.opening,
            why: o.kind == 'rep'
                ? 'По вашему репертуару здесь играют ${ruSan(o.bestSan)}, а в партии было ${ruSan(o.played)}.'
                : 'В партии было ${ruSan(o.played)} — это ошибка по оценке движка. Лучше ${ruSan(o.bestSan)}.',
            src: 'games',
            today: DateTime.now(),
          ));
        }
        found += issues.length;
        s.analyzedImported.add(g.id);
        if (mounted) {
          setState(() {
            progress = (i + 1) / todo.length;
            status = 'Ищу ошибки в дебютах: ${i + 1} из ${todo.length} · найдено $found';
          });
        }
        if (i % 5 == 4) await s.save();
      }
      s.markActive();
      await s.save();
      status = 'Готово. Найдено ошибок в дебютах: $found. Позиции добавлены в повторение.';
    } catch (e) {
      status = 'Анализ прерван: $e';
      await s.save();
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  /// Разбор последних партий целиком: ошибки идут в «Задачи → Мои ошибки» и в слабые темы.
  Future<void> _reviewWhole() async {
    final s = Store.instance;
    final todo = s.imported.where((g) => g.review == null).take(20).toList();
    if (todo.isEmpty) {
      setState(() => status = 'Все последние партии уже разобраны.');
      return;
    }
    final before = s.myPuzzles.length;
    setState(() {
      busy = true;
      cancel = false;
      progress = 0;
      status = 'Разбираю партии целиком: 0 из ${todo.length}';
    });
    final eval = stockfishEvaluator(depth: 9, multiPv: 2);
    try {
      for (var i = 0; i < todo.length; i++) {
        if (cancel) break;
        final g = todo[i];
        final positions = replaySans(null, g.sans);
        final sans = g.sans.take(positions.length - 1).toList();
        final r = await analyseGame(positions, sans, eval,
            cancelled: () => cancel, isBook: (k) => AssetsDb.instance.isBook(sans, k + 1));
        s.applyReview(g, positions, r);
        if (mounted) {
          setState(() {
            progress = (i + 1) / todo.length;
            status = 'Разбираю партии целиком: ${i + 1} из ${todo.length} · задач из ошибок: ${s.myPuzzles.length - before}';
          });
        }
        if (i % 3 == 2) await s.save(importedToo: true);
      }
      status = 'Готово. Новых задач из ваших ошибок: ${s.myPuzzles.length - before} (Задачи → Мои ошибки).';
    } catch (e) {
      status = cancel ? 'Остановлено. Новых задач: ${s.myPuzzles.length - before}.' : 'Разбор прерван: $e';
    } finally {
      await s.save(importedToo: true);
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  Future<void> _editNick(bool lichess) async {
    final s = Store.instance;
    final ctl = TextEditingController(text: lichess ? s.lichessNick : s.chesscomNick);
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(lichess ? 'Ник на Lichess' : 'Ник на Chess.com'),
        content: TextField(controller: ctl, autofocus: true),
        actions: [TextButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('Сохранить'))],
      ),
    );
    ctl.dispose();
    if (v == null || v.isEmpty || !RegExp(r'^[A-Za-z0-9_-]{2,30}$').hasMatch(v)) return;
    setState(() => lichess ? s.lichessNick = v : s.chesscomNick = v);
    await s.save();
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.instance;
    final issues = s.openingIssues.map(OpeningIssue.fromJson).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Мои партии')),
      body: PageList(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: SegmentedButton<bool>(
            showSelectedIcon: false, selected: {history},
            segments: const [
              ButtonSegment(value: true, label: Text('История')),
              ButtonSegment(value: false, label: Text('Статистика')),
            ],
            onSelectionChanged: (v) => setState(() => history = v.first),
          )),
        ExpansionTile(
          leading: const Icon(Icons.cloud_download_outlined),
          title: const Text('Загрузить партии'),
          subtitle: const Text('Chess.com и Lichess'),
          initiallyExpanded: s.imported.isEmpty && s.games.isEmpty,
          children: [
        ListTile(
          title: Text('Lichess: ${s.lichessNick}'),
          trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: busy ? null : () => _editNick(true)),
        ),
        ListTile(
          title: Text('Chess.com: ${s.chesscomNick}'),
          trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: busy ? null : () => _editNick(false)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: busy ? null : () => _import('chesscom'), child: const Text('Загрузить с Chess.com')),
            OutlinedButton(onPressed: busy ? null : () => _import('lichess'), child: const Text('Загрузить с Lichess')),
          ]),
        ),
        ]),
        if (status != null) Padding(padding: const EdgeInsets.fromLTRB(0, 12, 0, 0), child: InfoBox(status!, color: Palette.dim)),
        if (progress != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(child: LinearProgressIndicator(value: progress)),
              TextButton(onPressed: () => setState(() => cancel = true), child: const Text('Стоп')),
            ]),
          ),
        if (history && s.games.isNotEmpty) ...[
          const SectionLabel('С КОМПЬЮТЕРОМ'),
          for (final g in s.games.take(10)) GameTile(game: g, onChanged: () => setState(() {})),
        ],
        if (!history && s.imported.isNotEmpty) ...[
          const SectionLabel('МОИ ДЕБЮТЫ'),
          ..._openingStats(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: busy ? null : _analyse,
              child: Text('Найти ошибки в дебютах (${s.imported.where((g) => !s.analyzedImported.contains(g.id)).length} не проверено)'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton(
              onPressed: busy ? null : _reviewWhole,
              child: const Text('Разобрать 20 последних партий целиком → задачи из моих ошибок'),
            ),
          ),
        ],
        if (!history && issues.isNotEmpty) ..._issueSection(issues),
        if (history && s.imported.isNotEmpty) SectionLabel('ЗАГРУЖЕННЫЕ (${s.imported.length})'),
        if (history) for (final g in s.imported.take(100)) GameTile(game: g, onChanged: () => setState(() {})),
        if (s.imported.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Загрузите партии, чтобы увидеть статистику дебютов и потренировать позиции, где вы ошибаетесь.',
                style: TextStyle(color: Palette.dim)),
          ),
      ]),
    );
  }

  List<Widget> _openingStats() {
    final s = Store.instance;
    final stats = <String, List<double>>{}; // ключ → [партий, очков]
    for (final g in s.imported) {
      final key = '${_openingOf(g)} · ${g.userWhite ? 'белыми' : 'чёрными'}';
      final st = stats.putIfAbsent(key, () => [0, 0]);
      st[0]++;
      st[1] += g.userScore ?? 0;
    }
    final sorted = stats.entries.toList()..sort((a, b) => b.value[0].compareTo(a.value[0]));
    return [
      for (final e in sorted.take(8))
        ListTile(
          dense: true,
          title: Text(e.key),
          trailing: Text('${e.value[0].toInt()} парт. · ${(100 * e.value[1] / e.value[0]).round()}%',
              style: TextStyle(color: e.value[1] / e.value[0] < 0.45 ? Palette.bad : Palette.text)),
        ),
    ];
  }

  List<Widget> _issueSection(List<OpeningIssue> issues) {
    final byFen = <String, List<OpeningIssue>>{};
    for (final o in issues) {
      byFen.putIfAbsent(o.fen, () => []).add(o);
    }
    final groups = byFen.values.toList()..sort((a, b) => b.length.compareTo(a.length));
    final cards = [
      for (final g in groups)
        ?Store.instance.cards['${g.first.fen}|${g.first.bestUci}'],
    ];
    return [
      const SectionLabel('ГДЕ Я ЧАЩЕ ОШИБАЮСЬ'),
      for (final g in groups.take(10))
        ListTile(
          title: Text(g.first.opening),
          subtitle: Text(
            '${g.length} раз · ход ${g.first.ply ~/ 2 + 1}: играл ${g.map((o) => ruSan(o.played)).toSet().join(', ')}, '
            'нужно ${ruSan(g.first.bestSan)}${g.first.kind == 'rep' ? ' (репертуар)' : ''}',
          ),
          onTap: () => _showPosition(g.first),
        ),
      if (cards.isNotEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ReviewSessionScreen(cards: cards, title: 'Мои ошибки в дебютах')),
            ).then((_) => setState(() {})),
            icon: const Icon(Icons.fitness_center),
            label: Text('Тренировать эти позиции (${cards.length})'),
          ),
        ),
    ];
  }

  void _showPosition(OpeningIssue o) {
    final pos = posFromFen(o.fen);
    final m = parseUci(o.bestUci);
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        contentPadding: const EdgeInsets.all(12),
        content: SizedBox(
          width: 320,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ChessBoard(position: pos, flipped: pos.turn == Side.black, arrows: [if (m != null) BoardArrow(m.from, m.to)]),
            const SizedBox(height: 8),
            Text('Играли ${ruSan(o.played)}, правильно ${ruSan(o.bestSan)}.'),
          ]),
        ),
      ),
    );
  }
}
