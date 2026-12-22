"""Отбор задач из lichess_db_puzzle.csv (CC0) под уровень 800-1000.

Запуск: python3 -I tools/build_puzzles.py <lichess_db_puzzle.csv> assets/data/puzzles.csv
Выход: id,fen,moves,rating,themes (темы только из списка THEMES, через пробел).
"""
import csv
import random
import sys

THEMES = ["fork", "pin", "mateIn1", "mateIn2", "hangingPiece",
          "skewer", "discoveredAttack", "backRankMate"]
PER_THEME = 600
MIN_R, MAX_R = 500, 1500


def main(src, dst):
    random.seed(7)
    buckets = {t: [] for t in THEMES}
    with open(src, newline="") as f:
        for row in csv.DictReader(f):
            try:
                r = int(row["Rating"])
                if not (MIN_R <= r <= MAX_R):
                    continue
                if int(row["Popularity"]) < 85 or int(row["NbPlays"]) < 300 or int(row["RatingDeviation"]) > 110:
                    continue
            except (ValueError, KeyError, TypeError):
                continue
            tags = [t for t in row["Themes"].split() if t in THEMES]
            if not tags:
                continue
            item = (row["PuzzleId"], row["FEN"], row["Moves"], r, " ".join(tags))
            for t in tags:
                buckets[t].append(item)
    chosen = {}
    for t, items in buckets.items():
        random.shuffle(items)
        for it in items[:PER_THEME]:
            chosen[it[0]] = it
    rows = sorted(chosen.values(), key=lambda x: x[3])
    with open(dst, "w", newline="") as f:
        w = csv.writer(f)
        for it in rows:
            w.writerow(it)
    print(len(rows), "puzzles;", {t: sum(1 for x in rows if t in x[4].split()) for t in THEMES})


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
