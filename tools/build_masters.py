"""Офлайн-статистика партий мастеров по позициям репертуара (Lichess Masters Explorer).

Запуск: python3 -I tools/build_masters.py lib/data/repertoire.dart assets/data/masters.tsv
Выход: строка на позицию — `ходы через пробел<TAB>san:белые:ничьи:чёрные;...` (топ-8 ходов).
Ключ — последовательность SAN от начальной позиции (переходы между вариантами не склеиваются).
"""
import json
import re
import sys
import time
import urllib.error
import urllib.request

API = "https://explorer.lichess.ovh/masters?play={}&moves=12&topGames=0&recentGames=0"
MAX_PLY = 18
SIDELINE_PLY = 8  # до этого полухода качаем ещё и популярные отклонения от репертуара
SIDELINES = 3


def repertoire_lines(path):
    src = open(path, encoding="utf-8").read()
    lines = []
    for block in re.split(r"\bRepLine\(", src)[1:]:
        sans = re.findall(r"RepMove\('([^']+)'", block)
        if sans:
            lines.append(sans)
    return lines


def fetch(ucis):
    url = API.format(",".join(ucis))
    for _ in range(5):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "GMSigma personal chess trainer"})
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 429:
                print("429, жду минуту", file=sys.stderr)
                time.sleep(61)
                continue
            raise
        except (urllib.error.URLError, TimeoutError) as e:
            print("сеть:", e, file=sys.stderr)
            time.sleep(5)
    raise RuntimeError("не удалось получить " + url)


def main(rep_path, out_path):
    wanted = set()
    for sans in repertoire_lines(rep_path):
        for n in range(0, min(len(sans), MAX_PLY) + 1):
            wanted.add(tuple(sans[:n]))
    ucis = {(): []}
    out = {}
    queue = sorted(wanted, key=len)
    seen = set()
    while queue:
        key = queue.pop(0)
        if key in seen or key not in ucis:
            continue  # ход репертуара мастера не играли — глубже по этой линии статистики нет
        seen.add(key)
        data = fetch(ucis[key])
        time.sleep(0.3)  # бережно к API: строго по одному запросу
        moves = data.get("moves", [])
        for m in moves:
            ucis[key + (m["san"],)] = ucis[key] + [m["uci"]]
        if moves:
            out[" ".join(key)] = ";".join(f"{m['san']}:{m['white']}:{m['draws']}:{m['black']}" for m in moves[:8])
        # Отклонения — только от позиций репертуара, на один ход (не рекурсивно).
        if key in wanted and len(key) < SIDELINE_PLY:
            for m in moves[:SIDELINES]:
                child = key + (m["san"],)
                if child not in wanted:
                    queue.append(child)
        if len(seen) % 50 == 0:
            print(len(seen), "позиций", file=sys.stderr, flush=True)
            write(out_path, out)  # промежуточное сохранение: обрыв не теряет скачанное
    write(out_path, out)
    print(len(out), "позиций записано")


def write(path, out):
    with open(path, "w", encoding="utf-8") as f:
        for k in sorted(out, key=lambda s: (len(s.split()), s)):
            f.write(f"{k}\t{out[k]}\n")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
