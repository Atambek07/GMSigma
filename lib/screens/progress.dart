import 'package:material_ui/material_ui.dart';

import '../analysis.dart';
import '../import.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';
import 'puzzles.dart';

/// Мой прогресс: рейтинги, серия дней, слабые темы.
class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.instance;
    final botGames = s.games.where((g) => g.userScore != null && g.startFen == null).toList();
    final wins = botGames.where((g) => g.userScore == 1).length;
    final draws = botGames.where((g) => g.userScore == 0.5).length;
    final learned = s.cards.values.where((c) => c.stage >= 2).length;

    // Слабые темы задач: не меньше 3 попыток, сортировка по доле решённых.
    final themes = s.themeStats.entries.where((e) => e.value.attempts >= 3).toList()
      ..sort((a, b) => (a.value.solved / a.value.attempts).compareTo(b.value.solved / b.value.attempts));
    final tags = s.mistakeTags.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final issuesByOpening = <String, int>{};
    for (final o in s.openingIssues.map(OpeningIssue.fromJson)) {
      issuesByOpening[o.opening] = (issuesByOpening[o.opening] ?? 0) + 1;
    }
    final openingsSorted = issuesByOpening.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(title: const Text('Мой прогресс')),
      body: PageList(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(child: _RatingCard('Партии', s.gameRating, s.gameRatingHistory)),
            const SizedBox(width: 12),
            Expanded(child: _RatingCard('Задачи', s.puzzleRating, s.puzzleRatingHistory)),
          ]),
        ),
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
        const SectionLabel('СТАТИСТИКА'),
        _stat('Партий с компьютером', '${botGames.length} (+$wins =$draws −${botGames.length - wins - draws})'),
        _stat('Решено задач', '${s.solvedPuzzles.length}'),
        _stat('Задач в повторении', '${s.puzzleRepeats.length} (на сегодня ${s.duePuzzles})'),
        _stat('Рекорды', 'спринт ${s.sprintBest} · серия ${s.streakBest}'),
        _stat('Позиций в повторении', '${s.cards.length} (выучено $learned)'),
        _stat('Уроков прочитано', '${s.lessonsRead.length}'),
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
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PuzzleScreen(session: PuzzleSession(e.key)))),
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
