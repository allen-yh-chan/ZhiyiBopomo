"""Replay public test rows with the Mac selection direction and optional in-memory learning."""
import argparse
import json
import math
import os
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / "target" / "release"
EXT = ".exe" if os.name == "nt" else ""


def run(args):
    return subprocess.run(args, cwd=ROOT, encoding="utf-8", check=True,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT).stdout


def compare(exe, rows, expected, mode, profile, *, forward=False, learn=False):
    with TemporaryDirectory() as tmp:
        firsts, keys, times = (Path(tmp) / name for name in ("firsts", "keys", "times"))
        args = [exe, "--rows", rows, "--strict", "--profile", profile, "--rerank", mode,
                "--learn", "on" if learn else "off", "--correct", "--firsts", firsts, "--keys", keys, "--key-times", times]
        run(args + (["--from-start"] if forward else []))
        shown = firsts.read_text(encoding="utf-8").splitlines()
        actions = [list(map(int, line.split())) for line in keys.read_text().splitlines()]
        latency = sorted(int(line[2:]) for line in times.read_text().splitlines() if line.startswith("k\t"))
    if len(shown) != len(expected) or len(actions) != len(expected) or not latency:
        raise ValueError(f"Incomplete replay for {rows}")
    hits = [a == b for a, b in zip(shown, expected)]
    picks = sum(row[3] for row in actions)
    chars = sum(map(len, expected))
    return hits, {
        "exact": sum(hits), "rows": len(hits), "chars": chars, "picks": picks,
        "picks_per_100_chars": round(100 * picks / chars, 2),
        "unfixed": sum(1 - row[4] for row in actions),
        "key_p95_ms": latency[math.ceil(.95 * len(latency)) - 1] / 1000,
    }


def rerank_p95(rows, profile):
    args = [BIN / ("shanjie-eval" + EXT), "--lm", "data/lm/bigram.sjlm", "--rows", rows,
            "--profile", profile, "--context", "--packs", "acg,it,meme,beauty",
            "--tinylm", "data/lm/tinylm.sjtl", "--threads", "1"]
    if profile == "chat":
        args += ["--colloquial-core", "data/lm/colloquial.sjlm"]
    report = run(args)
    match = re.search(r"tinylm: rerank n=\d+ .*?p95=([\d.]+) ms", report)
    if not match:
        raise ValueError("No TinyLM measurements")
    return float(match[1])


def read_rows(name, required):
    path = ROOT / "eval" / (name + ".txt")
    lines = [s for s in path.read_text(encoding="utf-8").splitlines() if s.strip() and not s.startswith("#")]
    if len(lines) != required or any(len(s.split("|")) != 3 for s in lines):
        raise ValueError(f"Expected {required} three-column rows in {name}")
    return path, lines


def audit(exe, sets, mode, profile):
    """Keep the original development suite, clause pairs and fresh examples separate."""
    suites = {}
    for name, count in sets.items():
        _, lines = read_rows(name, count)
        group = name if name in ("zhiyi-bopomo/clauses", "zhiyi-bopomo/workflow-80") else "development"
        suites.setdefault(group, []).extend(lines)
    if set(suites["zhiyi-bopomo/workflow-80"]) & set(suites["development"] + suites["zhiyi-bopomo/clauses"]):
        raise ValueError("Workflow examples overlap another suite")
    with TemporaryDirectory() as tmp:
        path = Path(tmp) / "rows.txt"
        all_rows = [line for lines in suites.values() for line in lines]
        path.write_text("\n".join(all_rows) + "\n", encoding="utf-8")
        hits, totals = compare(exe, path, [s.split("|")[1] for s in all_rows], mode, profile, forward=True)
        result = {"profile": profile, "rerank": mode, "total": totals}
        offset = 0
        for name, lines in suites.items():
            segment = hits[offset:offset+len(lines)]
            result[name] = {"rows": len(segment), "exact": sum(segment)}
            offset += len(lines)
        # Never feed the fresh examples to the learner. The second pass is a retention test.
        misses = [s for s, ok in zip(suites["development"], hits) if not ok]
        n = len(misses)
        if n:
            path.write_text("\n".join(misses * 2) + "\n", encoding="utf-8")
            retried, learned = compare(exe, path, [s.split("|")[1] for s in misses] * 2, mode, profile,
                                       forward=True, learn=True)
            result["learn"] = {"rows": n, "first": sum(retried[:n]), "second": sum(retried[n:]),
                               "unfixed": learned["unfixed"]}
    print(json.dumps(result, ensure_ascii=False))
    if totals["unfixed"] or result.get("learn", {}).get("unfixed"):
        raise SystemExit("Some rows could not be corrected from the word start")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--baseline", type=Path, help="Path to a previous shanjie-replay binary")
    p.add_argument("--profile", choices=["chat", "formal"], default="chat")
    p.add_argument("--rerank", choices=["each", "final"], default="final")
    p.add_argument("--upstream-sets", action="store_true",
                   help="Also check the existing homophones, typing and user reports")
    p.add_argument("--audit", action="store_true", help="Run all suites and repeat the development misses with learning")
    args = p.parse_args()
    counts = {"zhiyi-bopomo/dev": 100, "zhiyi-bopomo/holdout": 100, "zhiyi-bopomo/tasks-v2": 32}
    if args.upstream_sets or args.audit:
        counts.update({"dev/homophones": 165, "dev/user-typing": 76, "dev/user-reported": 203})
    counts.update({"zhiyi-bopomo/clauses": 38, "zhiyi-bopomo/workflow-80": 80})
    exe = BIN / ("shanjie-replay" + EXT)
    if args.audit:
        if args.baseline:
            p.error("--baseline and --audit cannot be combined")
        return audit(exe, counts, args.rerank, args.profile)
    for name, count in counts.items():
        rows, lines = read_rows(name, count)
        expected = [s.split("|")[1] for s in lines]
        params = (rows, expected, args.rerank, args.profile)
        hits, metrics = compare(exe, *params, forward=True)
        metrics["standalone_model_p95_ms"] = rerank_p95(rows, args.profile)
        result = {"set": name, "profile": args.profile, "rerank": args.rerank, "zhiyi_bopomo": metrics}
        if args.baseline:
            prior, result["upstream"] = compare(args.baseline.resolve(), *params)
            result["fixed"] = [i for i, (a, b) in enumerate(zip(hits, prior), 1) if a and not b]
            result["regressed"] = [i for i, (a, b) in enumerate(zip(hits, prior), 1) if b and not a]
        print(json.dumps(result, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
