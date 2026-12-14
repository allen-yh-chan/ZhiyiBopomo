"""Build the optional IT pack's word evidence from a pinned public zh-Hant resource."""
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import re
import sys

SOURCE_SHA256 = "17d3cb3363aaab7e0638ca241239008dfe16eb09b1f2ec0e286ec5fefd023c79"


def document_counts(messages):
    counts = Counter()
    for message in set(messages):
        seen = set()
        for run in re.findall(r"[\u4e00-\u9fff]+", message):
            seen.update(run)
            seen.update(run[i:i+2] for i in range(len(run)-1))
        counts.update(seen)
    return counts


def extract(messages):
    """Support requires three distinct messages. Prefer frequent, cohesive pairs."""
    counts = document_counts(messages)
    for term in sorted(pair for pair in counts if len(pair) == 2):
        n = counts[term]
        if n >= 3:
            a, b = term
            # Cosine similarity of the document sets >= .05, using adjacent
            # occurrences for the numerator. Avoid floating point cutoffs.
            strong = n >= 16 and 400 * n * n >= counts[a] * counts[b]
            yield f"{term}\t{int(strong)}\n"


def build(source):
    raw = Path(source).read_bytes()
    if sha256(raw).hexdigest() != SOURCE_SHA256:
        raise ValueError("Expected the pinned zh-Hant main.i18n.json (see eval/zhiyi-bopomo/README.md)")
    groups = json.loads(raw)["contents"]
    messages = (s for group in groups.values() for s in group.values() if isinstance(s, str))
    return "".join(extract(messages))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python3 tools/zhiyi_bopomo_terms.py main.i18n.json > core/data/packs/zhiyi-bopomo-terms.tsv")
    sys.stdout.buffer.write(build(sys.argv[1]).encode("utf-8"))
