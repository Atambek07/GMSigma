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
    final done = Store.instance.lessonsDone;
    final practical = lessons.where((l) => l.parts.any((p) => p.task.isNotEmpty)).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Уроки')),
      body: PageList(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Прочитано · ${read.length} из ${lessons.length}   ·   на доске · ${done.length} из $practical'),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: read.length / lessons.length, minHeight: 7, borderRadius: BorderRadius.circular(4)),
          ])),
        for (final cat in lessonCategories) ...[
          SectionLabel(cat.toUpperCase()),
          for (final l in lessons.where((l) => l.category == cat))
            ListTile(
              leading: CircleAvatar(backgroundColor: Palette.surface2, child: Text('${lessons.indexOf(l) + 1}')),
              title: Text(l.title),
              subtitle: done.contains(l.id)
                  ? const Text('Задания выполнены', style: TextStyle(color: Palette.good))
                  : l.parts.any((p) => p.task.isNotEmpty)
                  ? Text(read.contains(l.id) ? 'Прочитан · есть задания на доске' : 'Есть задания на доске')
                  : null,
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
          if (p.fen != null && p.task.isNotEmpty)
            LessonTask(part: p, onSolved: () => _solved(p), onPlay: () => _play(p))
          else if (p.fen != null)
            _position(p),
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

  final _solvedParts = <LessonPart>{};

  void _solved(LessonPart p) {
    _solvedParts.add(p);
    final l = widget.lesson;
    final s = Store.instance;
    if (l.parts.where((x) => x.task.isNotEmpty).every(_solvedParts.contains) && s.lessonsDone.add(l.id)) {
      s.markActive();
      s.save();
      toast(context, 'Все задания урока выполнены');
    }
  }

  void _play(LessonPart p) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GameScreen(
            // Дебютные позиции — против среднего уровня, эндшпиль — против полной силы.
            level: widget.lesson.category == 'Эндшпиль' ? 10 : 5,
            userWhite: posFromFen(p.fen).turn == Side.white,
            startFen: p.fen,
            title: widget.lesson.title,
            hintText: p.playHint,
          ),
        ),
      );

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
            FilledButton(onPressed: () => _play(p), child: const Text('Разыграть')),
          ]),
        ),
      ]),
    );
  }
}

/// Задание урока на доске: найти ход, подсказка стрелкой, повтор после ошибки.
class LessonTask extends StatefulWidget {
  final LessonPart part;
  final VoidCallback onSolved;
  final VoidCallback onPlay;
  const LessonTask({super.key, required this.part, required this.onSolved, required this.onPlay});
  @override
  State<LessonTask> createState() => _LessonTaskState();
}

class _LessonTaskState extends State<LessonTask> {
  late Position pos = posFromFen(widget.part.fen);
  bool? ok;
  bool hint = false;
  String played = '';

  void _move(String uci) {
    final start = posFromFen(widget.part.fen);
    final san = sanOf(start, uci) ?? uci;
    final good = widget.part.task.contains(san);
    setState(() {
      pos = start.play(parseUci(uci)!);
      played = san;
      ok = good;
    });
    if (good) widget.onSolved();
  }

  void _retry() => setState(() {
        pos = posFromFen(widget.part.fen);
        ok = null;
      });

  @override
  Widget build(BuildContext context) {
    final p = widget.part;
    final start = posFromFen(p.fen);
    final side = start.turn;
    final best = parseUci(uciOfSan(start, p.task.first) ?? '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('Задание: ход ${side == Side.white ? 'белых' : 'чёрных'}. ${p.playHint ?? 'Найдите лучший ход.'}',
              style: const TextStyle(color: Palette.accent, fontWeight: FontWeight.w600)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: ChessBoard(
            position: pos,
            flipped: side == Side.black,
            movableSide: ok == null ? side : null,
            onMove: _move,
            arrows: [if (hint && ok == null && best != null) BoardArrow(best.from, best.to)],
          ),
        ),
        if (ok == true) InfoBox('Верно: ${ruSan(played)}. ${p.taskWhy}', color: Palette.good),
        if (ok == false) InfoBox('${ruSan(played)} — не то. Попробуйте ещё раз или посмотрите подсказку.', color: Palette.bad),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Wrap(spacing: 8, children: [
            if (ok == false) FilledButton(onPressed: _retry, child: const Text('Ещё раз')),
            if (ok == true) FilledButton(onPressed: widget.onPlay, child: const Text('Разыграть дальше')),
            if (ok != true)
              OutlinedButton(
                onPressed: () => setState(() {
                  hint = true;
                  if (ok == false) _retry();
                }),
                child: const Text('Подсказка'),
              ),
          ]),
        ),
      ]),
    );
  }
}
