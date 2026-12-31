import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../daily_plan.dart';
import '../data/assets_db.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';
import 'analysis_board.dart';
import 'daily_plan.dart';
import 'lessons.dart';
import 'my_games.dart';
import 'openings.dart';
import 'play.dart';
import 'progress.dart';
import 'settings.dart';
import 'puzzles.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    AssetsDb.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w)).then((_) {
    if (mounted) setState(() {});
  });

  int tab = 0;
  int planMinutes = 10;
  final visited = {0};
  static const sections = [
    ('Главная', Icons.home_rounded),
    ('Задачи', Icons.extension_rounded),
    ('Дебюты', Icons.menu_book_rounded),
    ('Партии', Icons.history_rounded),
  ];

  void _select(int i) => setState(() {
    tab = i;
    visited.add(i);
  });

  @override
  Widget build(BuildContext context) {
    final rail = MediaQuery.sizeOf(context).width >= 680;
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && tab != 0) _select(0);
      },
      child: Scaffold(
        bottomNavigationBar: rail
            ? null
            : NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: _select,
                destinations: [
                  for (final (label, icon) in sections) NavigationDestination(icon: Icon(icon), label: label),
                ],
              ),
        body: Row(
          children: [
            if (rail)
              SafeArea(
                child: NavigationRail(
                  selectedIndex: tab,
                  onDestinationSelected: _select,
                  scrollable: true,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final (label, icon) in sections)
                      NavigationRailDestination(icon: Icon(icon), label: Text(label)),
                  ],
                ),
              ),
            Expanded(
              key: const ValueKey('sections'),
              child: ListenableBuilder(
                listenable: Store.instance,
                builder: (context, _) => IndexedStack(
                  index: tab,
                  children: [
                    _today(Store.instance),
                    if (visited.contains(1)) PuzzlesScreen() else const SizedBox.shrink(),
                    if (visited.contains(2)) OpeningsScreen() else const SizedBox.shrink(),
                    if (visited.contains(3)) MyGamesScreen() else const SizedBox.shrink(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _today(Store store) {
    final daily = dailyPuzzle();
    final solved = store.dailySolvedDay == dayKey(DateTime.now());
    final due = store.dueCards().length;
    final mistakes = store.myPuzzles.where((line) => !store.solvedPuzzles.contains(line.split(',').first)).length;
    final resume = store.games.where((g) => g.result == '*' && g.sans.isNotEmpty).firstOrNull;
    final training = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _plan(store),
        const SizedBox(height: 14),
        _daily(daily, solved),
        const SizedBox(height: 14),
        if (resume != null) ...[
          Card(
            child: GameTile(game: resume, onChanged: () => setState(() {})),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow_rounded, size: 30),
          label: const Text('Играть', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          onPressed: () => _go(const PlaySetupScreen()),
        ),
      ],
    );
    final menu = Column(
      children: [
        _link(
          Icons.timer_outlined,
          '10 минут повторения дебютов',
          due == 0 ? 'Проверить варианты' : 'Позиций на сегодня · $due',
          () => _go(const ReviewSessionScreen()),
        ),
        _link(
          Icons.fitness_center,
          'Тренировка для вас · 10 задач',
          store.duePuzzles > 0 ? 'Повторить сегодня · ${store.duePuzzles}' : 'По рейтингу ${store.puzzleRating} и вашим ошибкам',
          () => _go(PuzzleScreen(session: PuzzleSession(null, mode: TrainingMode.personal))),
        ),
        _link(
          Icons.center_focus_strong,
          'Мои ошибки',
          mistakes > 0 ? 'Осталось решить · $mistakes' : 'Позиции из разобранных партий',
          () => _go(PuzzleScreen(session: PuzzleSession(myMistakeTheme))),
          Palette.warn,
        ),
        const Divider(height: 16),
        _link(
          Icons.auto_graph,
          'Мой прогресс',
          'Партии ${store.gameRating}   ·   Задачи ${store.puzzleRating}',
          () => _go(const ProgressScreen()),
        ),
        _link(Icons.biotech_outlined, 'Анализ', 'Доска, движок и ввод PGN', () => _go(const AnalysisBoardScreen())),
        _link(
          Icons.school_outlined,
          'Уроки',
          'Прочитано · ${store.lessonsRead.length}',
          () => _go(const LessonsScreen()),
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 14,
        title: Row(
          children: [
            Image.asset('assets/pieces/wN.png', width: 32),
            const SizedBox(width: 6),
            const Flexible(
              child: Text('GMSigma', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _go(const ProgressScreen()),
            icon: Icon(Icons.local_fire_department_rounded, color: Palette.warn),
            label: Text('${store.streak} дн.', style: TextStyle(color: Palette.textStrong)),
          ),
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _go(const SettingsScreen()),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 610;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 960 : 510),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: training),
                            const SizedBox(width: 28),
                            Expanded(child: menu),
                          ],
                        )
                      : Column(children: [training, const SizedBox(height: 12), menu]),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Одно нажатие — полезное занятие на 5, 10 или 20 минут из своих данных.
  Widget _plan(Store store) {
    final plan = todayPlan();
    final cur = plan?.current;
    final done = plan?.complete ?? false;
    final text = plan == null
        ? 'Повторы, ошибки из партий, слабые темы и дебюты — по вашим данным.'
        : done
        ? 'Выполнено · решено ${plan.solved} из ${plan.answered}. Завтра — новый план.'
        : 'Блок ${plan.blocks.indexOf(cur!) + 1} из ${plan.blocks.length}: ${cur.title} · ${cur.done}/${cur.count}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('План на сегодня', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Palette.textStrong)),
          const SizedBox(height: 4),
          Text(text, style: TextStyle(color: Palette.dim)),
          const SizedBox(height: 12),
          if (plan == null)
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final m in const [5, 10, 20])
                ChoiceChip(
                  label: Text('$m мин'),
                  showCheckmark: false,
                  selected: planMinutes == m,
                  onSelected: (_) => setState(() => planMinutes = m),
                ),
              FilledButton(
                onPressed: () => _go(DailyPlanScreen(plan: buildPlan(store, planMinutes, DateTime.now()))),
                child: const Text('Начать'),
              ),
            ])
          else
            FilledButton(
              onPressed: () => _go(DailyPlanScreen(plan: plan)),
              child: Text(done ? 'Итоги' : 'Продолжить'),
            ),
        ]),
      ),
    );
  }

  Widget _daily(PuzzleItem? puzzle, bool solved) {
    final start = puzzle == null ? null : posFromFen(puzzle.fen);
    final first = puzzle == null ? null : parseUci(puzzle.moves.first);
    final pos = first == null ? null : start!.play(first);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: puzzle == null ? null : () => _go(PuzzleScreen(session: PuzzleSession.daily())),
        child: LayoutBuilder(
          builder: (context, box) {
            final size = box.maxWidth * .46;
            return Row(
              children: [
                SizedBox.square(
                  dimension: size,
                  child: pos == null
                      ? const Center(child: CircularProgressIndicator())
                      : IgnorePointer(
                          child: ChessBoard(
                            position: pos,
                            flipped: pos.turn == Side.black,
                            lastMove: (first!.from, first.to),
                          ),
                        ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Задача дня',
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Palette.textStrong),
                        ),
                        SizedBox(height: 6),
                        Text(
                          pos == null
                              ? 'Загрузка…'
                              : solved
                              ? 'Решена сегодня'
                              : pos.turn == Side.white
                              ? 'Ход белых'
                              : 'Ход чёрных',
                          style: TextStyle(color: Palette.dim),
                        ),
                        if (puzzle != null)
                          Text('Рейтинг ${puzzle.rating}', style: TextStyle(color: Palette.dim)),
                        SizedBox(height: 14),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                solved ? 'Повторить' : 'Решить',
                                style: TextStyle(fontWeight: FontWeight.w700, color: Palette.accent),
                              ),
                            ),
                            Icon(Icons.arrow_forward_rounded, color: Palette.accent, size: 20),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _link(IconData icon, String title, String subtitle, VoidCallback tap, [Color? color]) =>
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon, color: color ?? Palette.accent, size: 26),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: Icon(Icons.chevron_right, color: Palette.dim),
        onTap: tap,
      );
}
