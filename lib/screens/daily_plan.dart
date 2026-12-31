import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../daily_plan.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';
import 'openings.dart';
import 'puzzles.dart';

/// План на сегодня из сохранённого состояния; null — плана на этот день нет.
DailyPlan? todayPlan() {
  final p = DailyPlan.fromJson(Store.instance.plan);
  return p != null && p.day == dayKey(DateTime.now()) ? p : null;
}

/// Выполнение ежедневного плана: блоки по очереди, пропуск, досрочное завершение и итоги.
class DailyPlanScreen extends StatefulWidget {
  final DailyPlan plan;
  const DailyPlanScreen({super.key, required this.plan});
  @override
  State<DailyPlanScreen> createState() => _DailyPlanScreenState();
}

class _DailyPlanScreenState extends State<DailyPlanScreen> {
  DailyPlan get plan => widget.plan;
  final _fens = <String>{}; // позиции этого занятия во всех блоках

  @override
  void initState() {
    super.initState();
    // Не уведомляем слушателей Store во время построения дерева.
    Future.microtask(_persist);
  }

  void _persist() {
    final s = Store.instance;
    s.plan = plan.toJson();
    if (plan.complete && s.planDoneDay != plan.day) {
      s.planDoneDay = plan.day;
      s.markActive();
    }
    s.save();
  }

  void _change(VoidCallback f) {
    setState(f);
    _persist();
  }

  Future<void> _run(PlanBlock b) async {
    final s = Store.instance;
    if (b.kind == BlockKind.openings) {
      final before = s.dueCards().length;
      final cards = s.dueCards().take(b.count - b.done).toList();
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ReviewSessionScreen(cards: cards, title: 'План: дебюты')),
      );
      final after = s.dueCards().length;
      b.done = after == 0 ? b.count : math.min(b.count, b.done + before - after);
    } else {
      // Сессию создаём один раз: builder маршрута вызывается при каждой перерисовке.
      final session = sessionFor(b, _fens, (item, ok) {
        b.done++;
        if (ok) b.solved++;
        _persist(); // ответ учтён сразу: закрытие приложения не потеряет прогресс блока
      });
      await Navigator.push(context, MaterialPageRoute(builder: (_) => PuzzleScreen(session: session)));
    }
    if (!mounted) return;
    _change(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cur = plan.current;
    return Scaffold(
      appBar: AppBar(title: Text('План на ${plan.minutes} минут')),
      body: PageList(padding: const EdgeInsets.only(bottom: 24), children: [
        if (plan.complete) _summary(),
        for (final (i, b) in plan.blocks.indexed)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: b.finished ? Palette.good : b == cur ? Palette.accent : Palette.surface2,
              child: b.finished
                  ? Icon(b.skipped ? Icons.redo : Icons.check, color: Palette.bg)
                  : Text('${i + 1}', style: TextStyle(color: b == cur ? Palette.bg : Palette.text)),
            ),
            title: Text('${b.title} · ${b.done}/${b.count}'),
            subtitle: Text(b.skipped ? 'Пропущено' : b.why),
          ),
        if (cur != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(cur.done == 0 ? 'Начать: ${cur.title}' : 'Продолжить: ${cur.title}'),
                onPressed: () => _run(cur),
              ),
              OutlinedButton(onPressed: () => _change(() => cur.skipped = true), child: const Text('Пропустить блок')),
              TextButton(onPressed: () => _change(() => plan.ended = true), child: const Text('Закончить на сегодня')),
            ]),
          ),
      ]),
    );
  }

  Widget _summary() {
    final s = Store.instance;
    final delta = s.puzzleRating - plan.ratingStart;
    final now = DateTime.now();
    final tomorrow = dayKey(DateTime(now.year, now.month, now.day + 1));
    final soon = s.puzzleRepeats.values.where((r) => r.due.compareTo(tomorrow) <= 0).length;
    final next = s.puzzleRepeats.values.map((r) => r.due).fold<String?>(null, (a, d) => a == null || d.compareTo(a) < 0 ? d : a);
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(plan.ended ? 'Занятие закончено' : 'План выполнен', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Решено самостоятельно · ${plan.solved} из ${plan.answered}'),
          Text('Ошибок · ${plan.answered - plan.solved}'),
          Text('Рейтинг задач · ${s.puzzleRating} (${delta > 0 ? '+' : ''}$delta)'),
          Text(soon > 0
              ? 'К повторению до завтра · $soon'
              : next != null
              ? 'Ближайшее повторение · $next'
              : 'Повторений пока нет'),
          const SizedBox(height: 8),
          Text('Все режимы остаются доступны во вкладке «Задачи».', style: TextStyle(color: Palette.dim)),
        ]),
      ),
    );
  }
}

