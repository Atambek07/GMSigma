import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../board.dart';
import '../chess.dart';
import '../data/lessons.dart';
import '../store.dart';
import '../ui.dart';
import 'play.dart';

const _channel = MethodChannel('gmsigma/engine');

Future<void> openUrl(BuildContext context, String url) async {
  try {
    await _channel.invokeMethod('openUrl', {'url': url});
  } catch (e) {
    if (context.mounted) toast(context, 'Не удалось открыть ссылку');
  }
}

class LessonsScreen extends StatelessWidget {
  const LessonsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: Store.instance, builder: (context, _) => _build(context));
  }

  Widget _build(BuildContext context) {
    final read = Store.instance.lessonsRead;
    return Scaffold(
      appBar: AppBar(title: const Text('Уроки')),
      body: PageList(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Пройдено уроков · ${read.length} из ${lessons.length}'),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: read.length / lessons.length, minHeight: 7, borderRadius: BorderRadius.circular(4)),
          ])),
        for (final cat in lessonCategories) ...[
          SectionLabel(cat.toUpperCase()),
          for (final l in lessons.where((l) => l.category == cat))
            ListTile(
              leading: CircleAvatar(backgroundColor: Palette.surface2, child: Text('${lessons.indexOf(l) + 1}')),
              title: Text(l.title),
              trailing: read.contains(l.id) ? const Icon(Icons.check, color: Palette.good) : const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LessonScreen(lesson: l))),
            ),
        ],
      ]),
    );
  }
}

class LessonScreen extends StatefulWidget {
  final Lesson lesson;
  const LessonScreen({super.key, required this.lesson});
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  @override
  void initState() {
    super.initState();
    final s = Store.instance;
    if (s.lessonsRead.add(widget.lesson.id)) {
      s.markActive();
      Future.microtask(s.save);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.lesson;
    return Scaffold(
      appBar: AppBar(title: Text(l.title)),
      body: PageList(padding: const EdgeInsets.only(bottom: 32), children: [
        for (final p in l.parts) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(p.text, style: const TextStyle(fontSize: 16, height: 1.45, color: Palette.textStrong)),
          ),
          if (p.fen != null) _position(p),
        ],
        Padding(
          padding: const EdgeInsets.all(16),
          child: OutlinedButton.icon(
            onPressed: () => openUrl(context, l.youtubeUrl),
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Видео по теме на YouTube'),
          ),
        ),
      ]),
    );
  }

  Widget _position(LessonPart p) {
    final pos = posFromFen(p.fen);
    final side = pos.turn;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: ChessBoard(position: pos, flipped: side == Side.black),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(children: [
            Expanded(child: Text(p.playHint ?? '', style: const TextStyle(color: Palette.dim))),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GameScreen(
                    // Дебютные позиции — против среднего уровня, эндшпиль — против полной силы.
                    level: widget.lesson.category == 'Эндшпиль' ? 10 : 5,
                    userWhite: side == Side.white,
                    startFen: p.fen,
                    title: widget.lesson.title,
                    hintText: p.playHint,
                  ),
                ),
              ),
              child: const Text('Разыграть'),
            ),
          ]),
        ),
      ]),
    );
  }
}
