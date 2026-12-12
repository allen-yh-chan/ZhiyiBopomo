"""Offline checks for the generated evidence and the independent sentence sets."""
from hashlib import sha256
from pathlib import Path
import unittest

from tools import zhiyi_bopomo_bench as bench
from tools import zhiyi_bopomo_terms as terms


class ZhiyiBopomoTermsTests(unittest.TestCase):
    def test_an_entry_counts_once_per_message_and_never_across_punctuation(self):
        counts = terms.document_counts(["測試測試", "測試測試", "測，試", "測A試"])
        self.assertEqual(counts["測試"], 1)
        self.assertEqual(counts["測"], 3)
        self.assertEqual(counts["試"], 3)

    def test_strength_uses_only_the_source_messages(self):
        entries = [f"儲存{n}" for n in range(16)] + [f"複製{n}" for n in range(3)] + ["替換"]
        self.assertEqual(list(terms.extract(entries)), ["儲存\t1\n", "複製\t0\n"])
        self.assertEqual(list(terms.extract(["甲乙丙1", "甲乙丙2", "甲乙丙3"])), ["乙丙\t0\n", "甲乙\t0\n"])

    def test_pinned_table_and_reading_counts(self):
        table = (Path(__file__).resolve().parents[1] / "data/packs/zhiyi-bopomo-terms.tsv").read_bytes().replace(b"\r\n", b"\n")
        self.assertEqual(sha256(table).hexdigest(), "570e81e765ff20091c9426a87c8d0d261ffa4f8d414e85728d27a3a11d0f8258")
        for group, size in (("zhiyi-bopomo/workflow-80", 80), ("zhiyi-bopomo/clauses", 38)):
            _, rows = bench.read_rows(group, size)
            for row in rows:
                _, text, keys = row.split("|")
                self.assertEqual(len(text), len(keys.split()))


if __name__ == "__main__":
    unittest.main()
