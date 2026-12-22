"""Сжатие lichess-org/chess-openings (CC0) a..e.tsv в один TSV.

Запуск: python3 -I tools/build_openings.py <dir_with_tsv> assets/data/openings.tsv
Выход: eco<TAB>name<TAB>san1 san2 ... (без номеров ходов) — приложение ищет самое длинное совпадение префикса.
"""
import re
import sys
from pathlib import Path


def main(src, dst):
    out = []
    for name in "abcde":
        for line in (Path(src) / f"{name}.tsv").read_text().splitlines()[1:]:
            parts = line.split("\t")
            if len(parts) < 3:
                continue
            eco, title, pgn = parts[0], parts[1], parts[2]
            sans = [t for t in pgn.split() if not re.match(r"^\d+\.", t)]
            out.append(f"{eco}\t{title}\t{' '.join(sans)}")
    Path(dst).write_text("\n".join(out) + "\n")
    print(len(out), "openings")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
