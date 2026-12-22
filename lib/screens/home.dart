import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../ui.dart';
import 'lessons.dart';
import 'openings.dart';
import 'play.dart';
import 'progress.dart';
import 'puzzles.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('GMSigma'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: Text('Серия: ${store.streak} дн.', style: const TextStyle(color: Palette.dim))),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlaySetupScreen())),
              child: const Text('Играть', style: TextStyle(fontSize: 20)),
            ),
            ListTile(
              title: const Text('10 минут повторения дебютов'),
              subtitle: Text('К повторению: ${store.dueCards().length}'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReviewSessionScreen())),
            ),
            ListTile(
              title: const Text('Задача дня'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PuzzleScreen(session: PuzzleSession.daily()))),
            ),
            ListTile(
              title: const Text('Задачи'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PuzzlesScreen())),
            ),
            ListTile(
              title: const Text('Дебюты'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OpeningsScreen())),
            ),
            ListTile(
              title: const Text('Уроки'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LessonsScreen())),
            ),
            ListTile(
              title: const Text('Мой прогресс'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProgressScreen())),
            ),
          ],
        ),
      ),
    );
  }
}
