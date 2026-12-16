"""Measure whether both contexts of each homophone pair get the right first choice."""
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

from tools.zhiyi_bopomo_bench import BIN, EXT, ROOT, read_rows


def score(rows, shown):
    if not rows or len(rows) % 2 or len(rows) != len(shown):
        raise ValueError("Expected complete pairs and one first choice per row")
    seen = set()
    hits = []
    for i, row in enumerate(rows):
        context, target, keys = row.split("|")
        if not context or not target or not keys or (context, keys) in seen:
            raise ValueError(f"Empty or duplicate input on row {i + 1}")
        seen.add((context, keys))
        if i % 2:
            _, previous, readings = rows[i - 1].split("|")
            if readings != keys or target == previous:
                raise ValueError(f"Invalid homophone pair ending on row {i + 1}")
        hits.append(shown[i] == target)
    return sum(hits), sum(a and b for a, b in zip(hits[::2], hits[1::2]))


def main():
    fixture, rows = read_rows("zhiyi-bopomo/homophones", 24)
    with TemporaryDirectory() as tmp:
        firsts = Path(tmp) / "firsts"
        subprocess.run([BIN / ("shanjie-replay" + EXT), "--rows", fixture,
                        "--strict", "--learn", "off", "--profile", "chat",
                        "--rerank", "each", "--context-model", "--from-start",
                        "--firsts", firsts], cwd=ROOT, check=True)
        hits, pairs = score(rows, firsts.read_text(encoding="utf-8").splitlines())
    print(f"first={hits}/{len(rows)} both={pairs}/{len(rows) // 2}")


if __name__ == "__main__":
    main()
