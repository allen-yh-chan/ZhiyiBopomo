import unittest

from tools.zhiyi_pairs import score


class PairTest(unittest.TestCase):
    rows = ["新增|待辦|ㄉㄞˋ ㄅㄢˋ", "委託|代辦|ㄉㄞˋ ㄅㄢˋ"]

    def test_constant_choice_only_gets_one_hit(self):
        self.assertEqual(score(self.rows, ["待辦", "待辦"]), (1, 0))
        self.assertEqual(score(self.rows, ["待辦", "代辦"]), (2, 1))

    def test_incomplete_or_mismatched_inputs(self):
        for rows in [[], self.rows[:1], self.rows * 2, self.rows[:1] * 2,
                     self.rows[:1] + ["委託|代辦|ㄉㄞˋ"]]:
            with self.assertRaises(ValueError):
                score(rows, ["待辦"] * len(rows))
        with self.assertRaises(ValueError):
            score(self.rows, ["待辦"])
