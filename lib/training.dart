import 'dart:math' as math;

import 'analysis.dart';
import 'data/assets_db.dart';
import 'logic.dart';
import 'store.dart';

const myMistakeTheme = 'myMistake';

enum TrainingMode { practice, daily, personal, sprint, streak, review, retry }

PuzzleItem? dailyPuzzle() {
  final s = Store.instance;
  final day = DateTime.now();
  final all = AssetsDb.instance.puzzles;
  if (s.dailyAttemptDay == dayKey(day)) {
    final pinned = all.where((p) => p.id == s.dailyId).firstOrNull;
    if (pinned != null) return pinned;
  }
  return pickPuzzle(all, s.puzzleRating, seed: daySeed(day));
}

extension TrainingProfile on Store {
  // Учитываем результаты по темам и типичные причины ошибок из реальных партий.
  List<String> get focusThemes {
    final scores = <String, double>{};
    for (final t in puzzleThemesRu.keys) {
      final stat = themeStats[t];
      if (stat != null && stat.attempts >= 3 && stat.solved < stat.attempts * .8) {
        scores[t] = 1 - stat.solved / stat.attempts;
      }
    }
    for (final (tag, theme) in [('hanging', 'hangingPiece'), ('missedMate', 'mateIn1'), ('missedMate', 'mateIn2')]) {
      final count = mistakeTags[tag] ?? 0;
      if (count > 0) scores[theme] = (scores[theme] ?? 0) + count / (count + 4);
    }
    final keys = scores.keys.toList()..sort((a, b) => scores[b]!.compareTo(scores[a]!));
    return keys.take(3).toList();
  }

  ({SavedGame game, int ply, PlyReview? review})? puzzleSource(String id) {
    if (!id.startsWith('my:')) return null;
    final split = id.lastIndexOf(':');
    if (split < 4) return null;
    final gameId = id.substring(3, split);
    final ply = int.tryParse(id.substring(split + 1));
    final g = games.followedBy(imported).where((g) => g.id == gameId).firstOrNull;
    if (g == null || ply == null || ply < 0 || ply >= g.sans.length) return null;
    final cached = g.review;
    return (game: g, ply: ply, review: cached != null && ply < cached.length ? PlyReview.fromJson(cached[ply]) : null);
  }
}

class PuzzleSession {
  final String? theme;
  final TrainingMode mode;
  final List<PuzzleItem> retry;
  final Set<String> seen = {};
  final _rnd = math.Random();
  final missed = <PuzzleItem>[];
  int solved = 0;
  int adjustment = 0;
  int repeats = 0;
  int own = 0;
  int ratingDelta = 0;
  String reason = '';
  PuzzleSession(this.theme, {this.mode = TrainingMode.practice, this.retry = const []});
  PuzzleSession.daily() : this(null, mode: TrainingMode.daily);

  bool get daily => mode == TrainingMode.daily;
  bool get competitive => mode == TrainingMode.sprint || mode == TrainingMode.streak;
  bool get rated => mode == TrainingMode.practice || mode == TrainingMode.personal || daily;
  int get answered => solved + missed.length;
  int? get limit => mode == TrainingMode.personal
      ? 10
      : mode == TrainingMode.retry
      ? retry.length
      : null;
  int get target => (Store.instance.puzzleRating + adjustment).clamp(500, 1500);

  void answer(PuzzleItem item, bool ok) {
    if (ok) {
      solved++;
    } else {
      missed.add(item);
    }
    if (item.rating > 0) adjustment = (adjustment + (ok ? 30 : -60)).clamp(-150, 150);
  }

  PuzzleItem? next() {
    if (daily) return seen.isEmpty ? dailyPuzzle() : null;
    if (mode == TrainingMode.retry) return retry.where((p) => !seen.contains(p.id)).firstOrNull;
    if (mode == TrainingMode.personal && answered >= 10) return null;
    final s = Store.instance;
    final all = AssetsDb.instance.puzzles;
    final personal = mode == TrainingMode.personal;
    final mine = theme == myMistakeTheme;
    final now = DateTime.now();
    reason = '';
    if (personal || mine || mode == TrainingMode.review) {
      final ownItems = [for (final l in s.myPuzzles) ?PuzzleItem.parse(l)].where((p) => !seen.contains(p.id)).toList();
      final due = s.puzzleRepeats.entries.where((e) => e.value.ready(now) && !seen.contains(e.key)).toList()
        ..sort((a, b) => a.value.due.compareTo(b.value.due));
      if (due.isNotEmpty && (!personal || (repeats < 3 && answered.isEven))) {
        final available = {
          for (final p in ownItems) p.id: p,
          if (!mine)
            for (final p in all) p.id: p,
        };
        for (final entry in due) {
          final item = available[entry.key];
          if (item == null) continue;
          repeats++;
          reason = 'Повторение по расписанию';
          return item;
        }
      }
      if (mode == TrainingMode.review) return null;
      if (mine || (personal && answered % 3 == 0)) {
        final fresh = ownItems
            .where((p) => !s.solvedPuzzles.contains(p.id) && !s.puzzleRepeats.containsKey(p.id))
            .toList();
        if (fresh.isNotEmpty) {
          // В первой группе недавних партий сначала возвращаемся к наиболее дорогим ошибкам.
          final candidates = fresh.take(20).toList();
          double accuracy(PuzzleItem p) => s.puzzleSource(p.id)?.review?.accuracy ?? 100;
          final chosen = candidates.reduce((a, b) => accuracy(a) <= accuracy(b) ? a : b);
          own++;
          reason = 'Из вашей партии';
          return chosen;
        }
        if (mine) return ownItems.isEmpty ? null : ownItems[_rnd.nextInt(ownItems.length)];
      }
    }
    final excluded = {...s.solvedPuzzles, ...s.puzzleRepeats.keys, ...seen};
    PuzzleItem? pick(String? topic, Set<String> skip) =>
        pickPuzzle(all, target, theme: topic, exclude: skip, seed: _rnd.nextInt(1 << 30));
    final focus = s.focusThemes;
    if (personal && focus.isNotEmpty && answered.isOdd) {
      final topic = focus[(answered ~/ 2) % focus.length];
      final candidate = pick(topic, excluded);
      if (candidate != null && (candidate.rating - target).abs() <= 150) {
        reason = 'Тренируем слабую тему';
        return candidate;
      }
    }
    reason = 'По рейтингу';
    return pick(theme, excluded) ?? pick(theme, seen);
  }
}
