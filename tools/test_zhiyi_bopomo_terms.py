"""Offline checks for the generated evidence and the independent sentence sets."""
from hashlib import sha256
from pathlib import Path
import unittest

from tools import zhiyi_bopomo_bench as bench
from tools import zhiyi_bopomo_terms as terms


class ZhiyiBopomoTermsTests(unittest.TestCase):
    def test_scoring_handles_replacements_and_shorter_or_longer_output(self):
        self.assertEqual(bench.edit_distance("修到PASS為止", "修道PASS為止"), 1)
        self.assertEqual(bench.edit_distance("上午十點", "十點"), 2)
        self.assertEqual(bench.edit_distance("十點", "上午十點"), 2)

    def test_expanded_split_keeps_each_input_once_and_rejects_conflicting_answers(self):
        seen = {}
        a = "新|年|ㄋㄧㄢˊ"
        self.assertEqual(bench.unique_rows([a, a], seen), [a])
        self.assertEqual(bench.unique_rows([a, "明|年|ㄋㄧㄢˊ"], seen), ["明|年|ㄋㄧㄢˊ"])
        with self.assertRaises(ValueError):
            bench.unique_rows(["新|黏|ㄋㄧㄢˊ"], seen)

    def test_corpus_overlap_counts_unique_contiguous_han_ngrams_only(self):
        lines = ["春|天來了|unused", "|春天|unused", "|春1天|unused"]
        overlap = bench.corpus_overlap("春天，來了。\n春天\n", lines)
        self.assertEqual(overlap["2"], {"seen": 2, "total": 3})
        self.assertEqual(overlap["3"], {"seen": 0, "total": 2})
        self.assertEqual(overlap["4"], {"seen": 0, "total": 1})
        self.assertEqual(bench.corpus_overlap("春天來了", ["|你|unused"])["2"], {"seen": 0, "total": 0})

    def test_disjoint_rows_require_a_pair_and_exclude_any_shared_pair_including_across_context(self):
        lines = ["春|天藍|unused", "|春1天|unused", "|春|unused", "|天空|unused", "|下雨|unused", "晴|朗|unused"]
        current = [True, True, True, True, False, True]
        prior = [False, False, False, False, True, True]
        result = bench.disjoint_rows("春天，天\n空", lines, current, prior)
        self.assertEqual(result, {"rows": 3, "exact": 2, "prior_exact": 2, "fixed": 1, "regressed": 1})
        self.assertEqual(bench.disjoint_rows("春天", lines[:3], current[:3], prior[:3])["rows"], 0)

    def test_training_sentences_are_separate_from_the_expanded_evaluation(self):
        groups = bench.expanded_rows()
        self.assertEqual(sum(map(len, groups.values())), 1716)
        text = (bench.ROOT / "data" / "zhiyi-corpus.txt").read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(text), len(set(text)))
        sentences = {line.rstrip("，。！？") for line in text}
        for lines in groups.values():
            self.assertFalse(any((c + gold).rstrip("，。！？") in sentences
                                 for c, gold, _ in (s.split("|") for s in lines)))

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
        table = (Path(__file__).resolve().parents[1] / "core/data/packs/zhiyi-bopomo-terms.tsv").read_bytes().replace(b"\r\n", b"\n")
        self.assertEqual(sha256(table).hexdigest(), "570e81e765ff20091c9426a87c8d0d261ffa4f8d414e85728d27a3a11d0f8258")
        for group, size in (("zhiyi-bopomo/workflow-80", 80), ("zhiyi-bopomo/clauses", 38)):
            _, rows = bench.read_rows(group, size)
            for row in rows:
                _, text, keys = row.split("|")
                self.assertEqual(len(text), len(keys.split()))


if __name__ == "__main__":
    unittest.main()
