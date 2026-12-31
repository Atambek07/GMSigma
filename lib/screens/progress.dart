import 'package:material_ui/material_ui.dart';

import '../analysis.dart';
import '../chess.dart';
import '../data/assets_db.dart';
import '../import.dart';
import '../logic.dart';
import '../stats.dart';
import '../store.dart';
import '../ui.dart';
import 'openings.dart';
import 'puzzles.dart';
import 'review.dart';

/// Мой прогресс: рейтинги, серия дней, статистика за период, слабые места и рекомендации.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  int? days = 30;
  bool? white;
  String? source;

  @override
  void initState() {
    super.initState();
    AssetsDb.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  String _openingOf(SavedGame g) => AssetsDb.instance.nameFor(g.sans)?.name.split(':').first ?? 'Неизвестный дебют';

  Widget _chips<T>(List<(String, T)> options, T value, void Function(T) set) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
    child: Wrap(spacing: 6, runSpacing: 4, children: [
      for (final (label, v) in options)
        ChoiceChip(
          label: Text(label),
          showCheckmark: false,
          labelPadding: const EdgeInsets.symmetric(horizontal: 3),
          selected: v == value,
          onSelected: (_) => setState(() => set(v)),
        ),
    ]),
  );

  void _go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w)).then((_) {
    if (mounted) setState(() {});
  });

  void _run(Recommendation r) => _go(switch (r.action) {
    RecAction.ownHanging => PuzzleScreen(session: PuzzleSession('hangingPiece', ownTag: 'hanging')),
    RecAction.ownMate => PuzzleScreen(session: PuzzleSession(r.theme, ownTag: 'missedMate')),
    RecAction.weakTheme => PuzzleScreen(session: PuzzleSession(r.theme)),
    RecAction.review => PuzzleScreen(session: PuzzleSession(null, mode: TrainingMode.review)),
    RecAction.openings => const ReviewSessionScreen(),
    RecAction.personal => PuzzleScreen(session: PuzzleSession(null, mode: TrainingMode.personal)),
  });

  /// Список случаев: каждая строка открывает партию на этом ходу.
  void _refs(String title, List<GameRef> refs) => _go(Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PageList(children: [
      for (final r in refs.reversed)
        ListTile(
          title: Text('${r.game.white} — ${r.game.black}'),
          subtitle: Text('${dayKey(r.game.date)} · ход ${r.ply ~/ 2 + 1}: ${ruSan(r.game.sans[r.ply])}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _go(ReviewScreen(game: r.game, initialPly: r.ply + 1)),
        ),
    ]),
  ));

  String _pct(num a, num b) => b == 0 ? '—' : '${(100 * a / b).round()}%';

  @override
  Widget build(BuildContext context) {
    final s = Store.instance;
    final now = DateTime.now();
    final filter = StatsFilter(days: days, white: white, source: source);
    final g = gameStats(filterGames(s, filter, now), _openingOf);
    final p = puzzleStats(s.puzzleEvents, StatsFilter(days: days), now);
    final recs = recommendations(s, g, p, dueCards: s.dueCards().length);
    final learned = s.cards.values.where((c) => c.stage >= 2).length;
    final site = (s.imported.where((x) => x.userRating != null).toList()..sort((a, b) => b.date.compareTo(a.date)));
    final siteBy = <String, SavedGame>{};
    for (final x in site) {
      siteBy.putIfAbsent(x.source, () => x);
    }

    // Слабые темы задач: не меньше 3 попыток, сортировка по доле решённых.
    final themes = s.themeStats.entries.where((e) => e.value.attempts >= 3).toList()
      ..sort((a, b) => (a.value.solved / a.value.attempts).compareTo(b.value.solved / b.value.attempts));
    final tags = s.mistakeTags.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final issuesByOpening = <String, int>{};
    for (final o in s.openingIssues.map(OpeningIssue.fromJson)) {
      issuesByOpening[o.opening] = (issuesByOpening[o.opening] ?? 0) + 1;
    }
    final openingsSorted = issuesByOpening.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final openings = g.byOpening.entries.toList()..sort((a, b) => b.value.games.compareTo(a.value.games));

    Widget metric(String title, List<GameRef> refs) => ListTile(
      dense: true,
      title: Text(title),
      subtitle: Text(g.reviewed == 0 ? 'Нет разобранных партий' : 'на партию · ${g.rate(refs)!.toStringAsFixed(2)}'),
      trailing: Text('${refs.length}', style: const TextStyle(color: Palette.textStrong)),
      onTap: refs.isEmpty ? null : () => _refs(title, refs),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Мой прогресс')),
      body: PageList(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(child: _RatingCard('Партии с движком', s.gameRating, s.gameRatingHistory)),
            const SizedBox(width: 12),
            Expanded(child: _RatingCard('Задачи', s.puzzleRating, s.puzzleRatingHistory)),
          ]),
        ),
        if (siteBy.isNotEmpty)
          for (final x in siteBy.values)
            _stat('${x.source == 'lichess' ? 'Lichess' : 'Chess.com'} · последняя загруженная партия ${dayKey(x.date)}', '${x.userRating}'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Wrap(
            spacing: 16, runSpacing: 14, alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.local_fire_department_rounded, color: Palette.warn, size: 30),
                Text('${s.streak} дн. подряд', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                const Text('Последние 5 недель', style: TextStyle(color: Palette.dim, fontSize: 13)),
              ]),
              _Calendar(days: s.activeDays),
            ]))),
        ),
        const SectionLabel('ЧТО ТРЕНИРОВАТЬ СЕГОДНЯ'),
        for (final r in recs)
          ListTile(
            leading: const Icon(Icons.lightbulb_outline, color: Palette.accent),
            title: Text(r.title),
            subtitle: Text(r.why),
            trailing: const Icon(Icons.play_arrow_rounded, color: Palette.accent),
            onTap: () => _run(r),
          ),
        const SectionLabel('ПЕРИОД И ФИЛЬТРЫ'),
        _chips<int?>([('7 дней', 7), ('30 дней', 30), ('90 дней', 90), ('Всё время', null)], days, (v) => days = v),
        _chips<bool?>([('Оба цвета', null), ('Белыми', true), ('Чёрными', false)], white, (v) => white = v),
        _chips<String?>([('Все партии', null), ('С движком', 'bot'), ('Загруженные', 'import')], source, (v) => source = v),
        const SectionLabel('ПАРТИИ ЗА ПЕРИОД'),
        _stat('Партий', g.games == 0 ? '0' : '${g.games} (+${g.wins} =${g.draws} −${g.losses}) · ${_pct(g.wins + g.draws / 2, g.games)}'),
        _stat('Разобрано движком', '${g.reviewed} из ${g.games}'),
        for (final e in g.phases.entries)
          _stat('Точность · ${e.key.toLowerCase()}', e.value.value == null ? '—' : '${e.value.value!.round()}% · ходов ${e.value.n}'),
        metric('Зевки', g.blunders),
        metric('Потери материала', g.materialLosses),
        metric('Упущенный мат', g.missedMates),
        if (openings.isNotEmpty) const SectionLabel('РЕЗУЛЬТАТЫ ПО ДЕБЮТАМ'),
        for (final e in openings.take(6))
          _stat(e.key, '${e.value.games} парт. · ${_pct(e.value.score, e.value.games)}'),
        const SectionLabel('ЗАДАЧИ ЗА ПЕРИОД'),
        if (p.first + p.repeats == 0)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Ответы на задачи с датой сохраняются с версии 1.8.0.', style: TextStyle(color: Palette.dim)),
          )
        else ...[
          _stat('Первая самостоятельная попытка', '${p.firstSolved} из ${p.first} · ${_pct(p.firstSolved, p.first)}'),
          _stat('Повторения', '${p.repeatsSolved} из ${p.repeats} · ${_pct(p.repeatsSolved, p.repeats)}'),
          _stat('С подсказкой', '${p.hints}'),
          _stat('Ошибки вернулись после тренировки', '${p.returning.length}'),
        ],
        const SectionLabel('ВСЁ ВРЕМЯ'),
        _stat('Решено задач', '${s.solvedPuzzles.length}'),
        _stat('Задач в повторении', '${s.puzzleRepeats.length} (на сегодня ${s.duePuzzles})'),
        _stat('Рекорды', 'спринт ${s.sprintBest} · серия ${s.streakBest}'),
        _stat('Позиций в повторении', '${s.cards.length} (выучено $learned)'),
        _stat('Уроков', 'прочитано ${s.lessonsRead.length} · на доске ${s.lessonsDone.length}'),
        _stat('Загружено моих партий', '${s.imported.length}'),
        const SectionLabel('СЛАБЫЕ ТЕМЫ В ЗАДАЧАХ'),
        if (themes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Решите хотя бы по 3 задачи в темах, чтобы увидеть слабые места.', style: TextStyle(color: Palette.dim)),
          ),
        for (final e in themes.take(4))
          ListTile(
            title: Text(puzzleThemesRu[e.key] ?? e.key),
            subtitle: _Bar(e.value.solved / e.value.attempts),
            trailing: Text('${(100 * e.value.solved / e.value.attempts).round()}%'),
            onTap: () => _go(PuzzleScreen(session: PuzzleSession(e.key))),
          ),
        const SectionLabel('ТИПИЧНЫЕ ОШИБКИ В ПАРТИЯХ'),
        if (tags.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Появятся после разбора партий движком.', style: TextStyle(color: Palette.dim)),
          ),
        for (final e in tags.take(5)) _stat(mistakeTagsRu[e.key] ?? e.key, '${e.value}'),
        if (openingsSorted.isNotEmpty) const SectionLabel('ДЕБЮТЫ С ОШИБКАМИ (МОИ ПАРТИИ)'),
        for (final e in openingsSorted.take(5)) _stat(e.key, '${e.value}'),
      ]),
    );
  }

  Widget _stat(String a, String b) => ListTile(dense: true, title: Text(a), trailing: Text(b, style: const TextStyle(color: Palette.textStrong)));
}

class _RatingCard extends StatelessWidget {
  final String title;
  final int rating;
  final List<int> history;
  const _RatingCard(this.title, this.rating, this.history);

  @override
  Widget build(BuildContext context) {
    final tail = history.length > 40 ? history.sublist(history.length - 40) : history;
    final delta = tail.length >= 2 ? tail.last - tail.first : 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: Palette.dim)),
          Text('$rating', style: const TextStyle(fontSize: 28, color: Palette.textStrong, fontWeight: FontWeight.w500)),
          if (delta != 0)
            Text('${delta > 0 ? '+' : ''}$delta', style: TextStyle(color: delta > 0 ? Palette.good : Palette.bad)),
          const SizedBox(height: 8),
          SizedBox(height: 36, width: double.infinity, child: CustomPaint(painter: _Spark(tail))),
        ]),
      ),
    );
  }
}

class _Spark extends CustomPainter {
  final List<int> v;
  _Spark(this.v);
  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final lo = v.reduce((a, b) => a < b ? a : b).toDouble(), hi = v.reduce((a, b) => a > b ? a : b).toDouble();
    final span = (hi - lo).abs() < 1 ? 1 : hi - lo;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final x = size.width * i / (v.length - 1);
      final y = size.height * (1 - (v[i] - lo) / span);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(path, Paint()..color = Palette.accent..strokeWidth = 2..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(_Spark old) => old.v != v;
}

class _Bar extends StatelessWidget {
  final double value;
  const _Bar(this.value);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: LinearProgressIndicator(
          value: value,
          color: value < 0.5 ? Palette.bad : Palette.good,
          backgroundColor: Palette.surface2,
        ),
      );
}

/// Последние 5 недель активности.
class _Calendar extends StatelessWidget {
  final Set<String> days;
  const _Calendar({required this.days});
  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day).subtract(const Duration(days: 34));
    // 7 клеток в ряду — одна неделя.
    return Align(widthFactor: 1, alignment: Alignment.centerLeft, child: SizedBox(width: 7 * 18 + 6 * 4, child: Wrap(spacing: 4, runSpacing: 4, children: [
      for (var i = 0; i < 35; i++)
        Builder(builder: (_) {
          final d = start.add(Duration(days: i));
          final on = days.contains(dayKey(d));
          return Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: on ? Palette.good : Palette.surface2,
              borderRadius: BorderRadius.circular(3),
              border: dayKey(d) == dayKey(today) ? Border.all(color: Palette.accent) : null,
            ),
          );
        }),
    ])));
  }
}
