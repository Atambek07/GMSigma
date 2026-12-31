import 'dart:math' as math;

/// Чистая логика без Flutter: интервалы, рейтинг, серия дней, классификация ходов.

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Интервалы повторения после ошибки: завтра, через 3 дня, через неделю, затем через месяц.
const srsIntervals = [1, 3, 7, 30];

class SrsCard {
  final String id; // fen|uci
  final String fen; // позиция, где надо найти ход
  final String uci; // правильный ход
  final String san;
  final String label; // откуда карточка: вариант или партия
  final String why; // объяснение правильного хода
  final String src; // 'rep' (репертуар) или 'games' (мои партии)
  int stage; // индекс в srsIntervals
  String due; // yyyy-MM-dd
  int lapses;

  SrsCard({
    required this.fen,
    required this.uci,
    required this.san,
    required this.label,
    this.why = '',
    this.src = 'rep',
    this.stage = 0,
    required this.due,
    this.lapses = 0,
  }) : id = '$fen|$uci';

  bool isDue(DateTime today) => due.compareTo(dayKey(today)) <= 0;

  /// Ответ на карточку. Ошибка — снова завтра; верно — следующий интервал.
  void answer(bool correct, DateTime today) {
    if (correct) {
      stage = math.min(stage + 1, srsIntervals.length - 1);
    } else {
      stage = 0;
      lapses++;
    }
    due = dayKey(today.add(Duration(days: srsIntervals[correct ? stage : 0])));
  }

  Map<String, dynamic> toJson() => {
        'fen': fen, 'uci': uci, 'san': san, 'label': label, 'why': why, 'src': src,
        'stage': stage, 'due': due, 'lapses': lapses,
      };

  static SrsCard fromJson(Map<String, dynamic> j) => SrsCard(
        fen: j['fen'] as String,
        uci: j['uci'] as String,
        san: j['san'] as String,
        label: j['label'] as String? ?? '',
        why: j['why'] as String? ?? '',
        src: j['src'] as String? ?? 'rep',
        stage: j['stage'] as int? ?? 0,
        due: j['due'] as String,
        lapses: j['lapses'] as int? ?? 0,
      );
}

/// Новая карточка после ошибки: первое повторение завтра.
SrsCard newMistakeCard({
  required String fen,
  required String uci,
  required String san,
  required String label,
  String why = '',
  String src = 'rep',
  required DateTime today,
}) =>
    SrsCard(fen: fen, uci: uci, san: san, label: label, why: why, src: src, due: dayKey(today.add(const Duration(days: 1))));

/// Эло: новый рейтинг игрока после результата score (1, 0.5, 0).
int eloUpdate(int rating, int opponent, double score, {int k = 32}) {
  final expected = 1 / (1 + math.pow(10, (opponent - rating) / 400));
  return (rating + k * (score - expected)).round();
}

/// Текущая серия дней подряд с активностью (сегодня или вчера должен быть активным).
int currentStreak(Set<String> activeDays, DateTime today) {
  var d = DateTime(today.year, today.month, today.day);
  if (!activeDays.contains(dayKey(d))) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while (activeDays.contains(dayKey(d))) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}

/// Шансы на победу в диапазоне [-1, 1] по оценке в сантипешках (формула Lichess).
double winningChances(int cp) {
  final c = cp.clamp(-1000, 1000);
  return 2 / (1 + math.exp(-0.00368208 * c)) - 1;
}

// Порядок хранится в JSON. Новые классы добавляем только в конец.
enum MoveClass {
  good, inaccuracy, mistake, blunder, book, best, excellent, great, brilliant, tricky, miss;

  bool get trainable => this == mistake || this == blunder || this == miss;
  bool get isError => trainable || this == inaccuracy;
}

const moveClassRu = {
  MoveClass.miss: 'Упущенная возможность',
  MoveClass.tricky: 'Хитрый ход',
  MoveClass.brilliant: 'Бриллиантовый ход',
  MoveClass.great: 'Великолепный ход',
  MoveClass.excellent: 'Отличный ход',
  MoveClass.best: 'Лучший ход',
  MoveClass.book: 'Теория',
  MoveClass.good: 'Хороший ход',
  MoveClass.inaccuracy: 'Неточность',
  MoveClass.mistake: 'Ошибка',
  MoveClass.blunder: 'Зевок',
};

const moveClassMark = {
  MoveClass.miss: '×',
  MoveClass.tricky: '!?',
  MoveClass.brilliant: '!!',
  MoveClass.great: '!',
  MoveClass.excellent: '✓',
  MoveClass.best: '★',
  MoveClass.book: 'Т',
  MoveClass.good: '•',
  MoveClass.inaccuracy: '?!',
  MoveClass.mistake: '?',
  MoveClass.blunder: '??',
};

/// Классификация по падению шансов того, кто ходил. Оценки — с точки зрения этого игрока.
/// Пороги как у Lichess: 0.1 / 0.2 / 0.3.
/// Дополнительно нужна потеря не меньше 60/120/200 сантипешек: SF 11 на малой глубине
/// «шумит» на ±50 и иначе помечал бы нормальные дебютные ходы.
MoveClass classifyMove(int before, int after) {
  final drop = winningChances(before) - winningChances(after);
  final loss = before - after;
  if (drop >= 0.3 && loss >= 200) return MoveClass.blunder;
  if (drop >= 0.2 && loss >= 120) return MoveClass.mistake;
  if (drop >= 0.1 && loss >= 60) return MoveClass.inaccuracy;
  return MoveClass.good;
}

/// Рейтинг уровня бота (примерный) — для внутреннего Эло.
const levelElo = [0, 400, 600, 800, 1000, 1200, 1400, 1600, 1800, 2100, 2700];

const puzzleThemesRu = {
  'fork': 'Вилка',
  'pin': 'Связка',
  'mateIn1': 'Мат в 1 ход',
  'mateIn2': 'Мат в 2 хода',
  'hangingPiece': 'Висящая фигура',
  'skewer': 'Сквозной удар',
  'discoveredAttack': 'Вскрытое нападение',
  'backRankMate': 'Мат по последней горизонтали',
};

class PuzzleItem {
  final String id;
  final String fen;
  final List<String> moves; // первый ход — соперника
  final int rating;
  final List<String> themes;
  const PuzzleItem(this.id, this.fen, this.moves, this.rating, this.themes);

  static PuzzleItem? parse(String line) {
    final p = line.split(',');
    if (p.length < 5) return null;
    final r = int.tryParse(p[3]);
    if (r == null) return null;
    return PuzzleItem(p[0], p[1], p[2].split(' '), r, p[4].split(' '));
  }
}

/// Выбор задачи под рейтинг: ближайшие по рейтингу нерешённые, детерминированно по seed.
PuzzleItem? pickPuzzle(List<PuzzleItem> all, int rating, {String? theme, Set<String> exclude = const {}, required int seed}) {
  final pool = all.where((p) => (theme == null || p.themes.contains(theme)) && !exclude.contains(p.id)).toList();
  if (pool.isEmpty) return null;
  // Даже у границ базы берём ближайший диапазон, а не случайную задачу из всей базы.
  final distance = pool.map((p) => (p.rating - rating).abs()).reduce(math.min);
  final window = math.max(100, distance + 50);
  final near = pool.where((p) => (p.rating - rating).abs() <= window).toList();
  return near[seed.abs() % near.length];
}

class PuzzleRepeat {
  final int stage;
  final String due;
  const PuzzleRepeat(this.stage, this.due);

  bool ready(DateTime now) => due.compareTo(dayKey(now)) <= 0;

  static PuzzleRepeat? answer(PuzzleRepeat? old, bool ok, DateTime now) {
    if (ok && old == null) return null;
    if (ok && !old!.ready(now)) return old;
    final stage = ok ? old!.stage + 1 : 0;
    if (stage >= srsIntervals.length) return null;
    final d = DateTime(now.year, now.month, now.day + srsIntervals[stage]);
    return PuzzleRepeat(stage, dayKey(d));
  }
}

/// Стабильный seed для задачи дня.
int daySeed(DateTime d) => d.year * 10000 + d.month * 100 + d.day;
