import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../data/assets_db.dart';
import '../logic.dart';
import '../store.dart';
import '../ui.dart';
import 'analysis_board.dart';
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

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final daily = dailyPuzzle();
        final solvedToday = store.dailySolvedDay == dayKey(DateTime.now());
        final due = store.dueCards().length;
        return Scaffold(
          appBar: AppBar(
            title: const Text('GMSigma'),
            actions: [
              IconButton(tooltip: 'Настройки', icon: const Icon(Icons.settings_outlined), onPressed: () => _go(const SettingsScreen())),
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Text('Серия: ${store.streak} дн.', style: const TextStyle(color: Palette.dim)),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              // Задача дня
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: daily == null ? null : () => _go(PuzzleScreen(session: PuzzleSession.daily())),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        width: 128,
                        child: daily == null
                            ? const AspectRatio(aspectRatio: 1, child: Center(child: CircularProgressIndicator()))
                            : _dailyBoard(daily),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Задача дня',
                              style: TextStyle(fontSize: 18, color: Palette.textStrong, fontWeight: FontWeight.w500)),
                          const SizedBox(height: 4),
                          Text(
                            daily == null
                                ? 'Загрузка…'
                                : solvedToday
                                    ? 'Решена. Возвращайтесь завтра!'
                                    : 'Ход ${posFromFen(daily.fen).turn == Side.white ? 'чёрных' : 'белых'} · ~${daily.rating}',
                            style: TextStyle(color: solvedToday ? Palette.good : Palette.dim),
                          ),
                          const SizedBox(height: 8),
                          Text('Рейтинг в задачах: ${store.puzzleRating}', style: const TextStyle(color: Palette.dim, fontSize: 13)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // 10 минут повторения дебютов
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  leading: const Icon(Icons.timer_outlined, color: Palette.accent),
                  title: const Text('10 минут повторения дебютов', style: TextStyle(color: Palette.textStrong)),
                  subtitle: Text(due > 0 ? 'К повторению: $due' : 'Повторений на сегодня нет — проверьте варианты'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _go(const ReviewSessionScreen()),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 60,
                child: FilledButton(
                  onPressed: () => _go(const PlaySetupScreen()),
                  child: const Text('Играть', style: TextStyle(fontSize: 20)),
                ),
              ),
              const SizedBox(height: 16),
              _nav(Icons.menu_book_outlined, 'Дебюты', 'Ферзевый гамбит, французская, свои', () => _go(const OpeningsScreen())),
              _nav(Icons.extension_outlined, 'Задачи', 'Вилки, связки, маты, висящие фигуры', () => _go(const PuzzlesScreen())),
              _nav(Icons.school_outlined, 'Уроки', 'Дебют, миттельшпиль, эндшпиль', () => _go(const LessonsScreen())),
              _nav(Icons.biotech_outlined, 'Анализ', 'Доска с движком, FEN/PGN, расстановка', () => _go(const AnalysisBoardScreen())),
              _nav(Icons.history, 'Мои партии', 'Lichess и Chess.com: ошибки в дебютах', () => _go(const MyGamesScreen())),
              _nav(Icons.insights_outlined, 'Мой прогресс', 'Партии ${store.gameRating} · задачи ${store.puzzleRating}',
                  () => _go(const ProgressScreen())),
            ],
          ),
        );
      },
    );
  }

  Widget _dailyBoard(PuzzleItem p) {
    // Показываем позицию после хода соперника — ту, где надо решать.
    final start = posFromFen(p.fen);
    final m = parseUci(p.moves.first);
    final pos = m == null ? start : start.play(m);
    return IgnorePointer(
      child: ChessBoard(position: pos, flipped: pos.turn == Side.black, lastMove: m == null ? null : (m.from, m.to)),
    );
  }

  Widget _nav(IconData icon, String title, String sub, VoidCallback onTap) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon),
        title: Text(title, style: const TextStyle(color: Palette.textStrong, fontSize: 16)),
        subtitle: Text(sub),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}
