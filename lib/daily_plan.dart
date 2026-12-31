import 'logic.dart';
import 'store.dart';
import 'training.dart';

/// Блок ежедневного плана. Порядок блоков — от самого срочного к общему.
enum BlockKind { repeats, mistakes, openings, theme, practice }

class PlanBlock {
  final BlockKind kind;
  final int count;
  final String why;
  final String? theme;
  int done = 0;
  int solved = 0;
  bool skipped = false;
  PlanBlock(this.kind, this.count, this.why, {this.theme});

  bool get finished => skipped || done >= count;

  String get title => switch (kind) {
    BlockKind.repeats => 'Повторить ошибки',
    BlockKind.mistakes => 'Мои ошибки из партий',
    BlockKind.openings => 'Повторить дебюты',
    BlockKind.theme => 'Слабая тема: ${puzzleThemesRu[theme] ?? theme}',
    BlockKind.practice => 'Задачи по рейтингу',
  };

  Map<String, dynamic> toJson() => {'k': kind.index, 'n': count, 'w': why, 't': theme, 'd': done, 's': solved, 'x': skipped};

  static PlanBlock? fromJson(Map<String, dynamic> j) {
    final k = j['k'] as int?;
    if (k == null || k < 0 || k >= BlockKind.values.length) return null;
    return PlanBlock(BlockKind.values[k], j['n'] as int? ?? 0, j['w'] as String? ?? '', theme: j['t'] as String?)
      ..done = j['d'] as int? ?? 0
      ..solved = j['s'] as int? ?? 0
      ..skipped = j['x'] as bool? ?? false;
  }
}

/// План на день: блоки, исходный рейтинг для итогов и отметка завершения.
class DailyPlan {
  final String day;
  final int minutes;
  final List<PlanBlock> blocks;
  final int ratingStart;
  bool ended = false;
  DailyPlan(this.day, this.minutes, this.blocks, this.ratingStart);

  PlanBlock? get current => ended ? null : blocks.where((b) => !b.finished).firstOrNull;
  bool get complete => ended || current == null;
  int get answered => blocks.fold(0, (a, b) => a + (b.kind == BlockKind.openings ? 0 : b.done));
  int get solved => blocks.fold(0, (a, b) => a + (b.kind == BlockKind.openings ? 0 : b.solved));

  Map<String, dynamic> toJson() => {
    'day': day,
    'min': minutes,
    'r': ratingStart,
    'end': ended,
    'b': [for (final b in blocks) b.toJson()],
  };

  static DailyPlan? fromJson(Map<String, dynamic>? j) {
    if (j == null || j['day'] is! String) return null;
    final blocks = [for (final b in (j['b'] as List? ?? [])) ?PlanBlock.fromJson(Map<String, dynamic>.from(b as Map))];
    if (blocks.isEmpty) return null;
    return DailyPlan(j['day'] as String, j['min'] as int? ?? 10, blocks, j['r'] as int? ?? 0)..ended = j['end'] as bool? ?? false;
  }
}

/// Собирает план на [minutes] минут из своих данных. Примерно одна задача в минуту.
/// Пустой профиль получает обычные задачи по рейтингу, без требования загружать партии.
DailyPlan buildPlan(Store s, int minutes, DateTime now) {
  var left = minutes;
  final blocks = <PlanBlock>[];
  void add(BlockKind k, int available, int share, String why, {String? theme}) {
    final n = [available, share, left].reduce((a, b) => a < b ? a : b);
    if (n <= 0) return;
    blocks.add(PlanBlock(k, n, why, theme: theme));
    left -= n;
  }

  final due = s.puzzleRepeats.values.where((r) => r.ready(now)).length;
  add(BlockKind.repeats, due, (minutes * .3).ceil(), 'Срок повторения подошёл: закрепляем задачи, где была ошибка.');
  final fresh = s.myPuzzles.where((l) {
    final id = l.split(',').first;
    return !s.solvedPuzzles.contains(id) && !s.puzzleRepeats.containsKey(id);
  }).length;
  add(BlockKind.mistakes, fresh, (minutes * .3).ceil(), 'Позиции из ваших партий, где ход был ошибкой. Сначала самые дорогие.');
  final cards = s.dueCards().length;
  if (minutes >= 10) add(BlockKind.openings, cards, minutes >= 20 ? 5 : 3, 'Позиции репертуара на сегодня.');
  final focus = s.focusThemes;
  if (focus.isNotEmpty) {
    add(BlockKind.theme, 1 << 20, (minutes * .2).ceil(), 'Тема с низким процентом решений или частая причина ошибок в партиях.',
        theme: focus.first);
  }
  add(BlockKind.practice, 1 << 20, left, blocks.isEmpty
      ? 'Истории пока нет: задачи около вашего рейтинга, сложность меняется после каждого ответа.'
      : 'Задачи около рейтинга ${s.puzzleRating}: сложность меняется после каждого ответа.');
  return DailyPlan(dayKey(now), minutes, blocks, s.puzzleRating);
}

/// Сессия задач для блока: продолжает с учтённого ответа.
PuzzleSession sessionFor(PlanBlock b, Set<String> seenFens, void Function(PuzzleItem, bool) onAnswer) {
  final rest = b.count - b.done;
  return switch (b.kind) {
    BlockKind.repeats => PuzzleSession(null, mode: TrainingMode.review, cap: rest, onAnswer: onAnswer, seenFens: seenFens),
    BlockKind.mistakes => PuzzleSession(myMistakeTheme, cap: rest, onAnswer: onAnswer, seenFens: seenFens),
    BlockKind.theme => PuzzleSession(b.theme, cap: rest, onAnswer: onAnswer, seenFens: seenFens),
    BlockKind.practice || BlockKind.openings =>
      PuzzleSession(null, mode: TrainingMode.personal, cap: rest, onAnswer: onAnswer, seenFens: seenFens),
  };
}
