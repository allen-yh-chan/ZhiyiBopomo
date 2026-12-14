//! Local homophone features for the beam. No committed text is retained by this module.
//! Scores belong to candidate paths, never edits of the displayed or committed string.

use std::collections::{HashMap, HashSet};

const WINDOW: usize = 12;

fn clause_boundary(c: char) -> bool {
    matches!(
        c,
        '，' | ',' | '。' | '；' | ';' | '：' | ':' | '！' | '!' | '？' | '?' | '\n'
    )
}

/// A repeated pair across punctuation can be a different word. Once the new clause
/// has a continuation, let its own context resolve the competing spellings.
pub fn ambiguous_restart(
    lex: &crate::Lexicon,
    left: &str,
    composed: &str,
    syllables: &[String],
) -> bool {
    let tail = if composed.is_empty() { left } else { composed };
    if syllables.len() <= 2 || !tail.ends_with(clause_boundary) {
        return false;
    }
    // The separator can be in the host document or still in the composition.
    let joined;
    let before = if composed.is_empty() {
        left
    } else {
        joined = format!("{left}{composed}");
        &joined
    };
    let prior = before
        .trim_end_matches(clause_boundary)
        .rsplit(clause_boundary)
        .next()
        .unwrap_or("");
    if prior.chars().nth(1).is_none() {
        return false;
    }
    // Recurrence scores adjacent pairs. Only a pair with multiple lexicon
    // spellings can give an unrelated homophone an advantage.
    syllables.windows(2).any(|pair| {
        let Some(reading) = lex.find(&lex.ids(pair)) else {
            return false;
        };
        let choices = lex.range(reading);
        choices.len() > 1 && choices.into_iter().any(|p| prior.contains(lex.word(p)))
    })
}

/// Learn how different numbers are used in the same grammatical position.
fn symbol(c: char) -> char {
    if c.is_ascii_digit() || crate::learn::NEWWORD_DIGITS.contains(c) {
        '0'
    } else {
        c
    }
}

/// Character sequences across word boundaries, counted once per training sentence.
/// The final marker distinguishes standalone phrases from frequent prefixes.
#[derive(Default)]
struct TextModel {
    skip: HashMap<[char; 4], f64>,
    pairs: HashMap<[char; 2], f64>,
    triples: HashMap<[char; 3], f64>,
    four: HashMap<[char; 4], f64>,
}

impl TextModel {
    fn train(text: &str) -> Self {
        let mut m = Self::default();
        for line in text.lines().collect::<HashSet<_>>() {
            let mut skip = HashSet::new();
            // Associations are symmetric, but a member pair must be contiguous.
            let all: Vec<_> = line.chars().map(symbol).collect();
            for i in 3..all.len().saturating_sub(1) {
                if all[i..=i + 1].iter().copied().any(clause_boundary) {
                    continue;
                }
                for prior in all[i.saturating_sub(WINDOW)..i - 1].windows(2) {
                    if prior.iter().copied().any(clause_boundary) {
                        continue;
                    }
                    skip.insert([prior[0], prior[1], all[i], all[i + 1]]);
                    skip.insert([all[i], all[i + 1], prior[0], prior[1]]);
                }
            }
            for key in skip {
                *m.skip.entry(key).or_default() += 1.0;
            }
            let mut pairs = HashSet::new();
            let mut triples = HashSet::new();
            let mut four = HashSet::new();
            for clause in line.split(clause_boundary).filter(|s| !s.is_empty()) {
                let mut t = ['\0'; 3];
                for c in clause.chars().map(symbol).chain(['\n']) {
                    if t[0] != '\0' && c != '\n' {
                        pairs.insert([t[0], c]);
                    }
                    if t[1] != '\0' {
                        triples.insert([t[1], t[0], c]);
                    }
                    if t[2] != '\0' && c != '\n' {
                        four.insert([t[2], t[1], t[0], c]);
                    }
                    t.rotate_right(1);
                    t[0] = c;
                }
            }
            for key in pairs {
                *m.pairs.entry(key).or_default() += 1.0;
            }
            for key in triples {
                *m.triples.entry(key).or_default() += 1.0;
            }
            for key in four {
                *m.four.entry(key).or_default() += 1.0;
            }
        }
        // Calibrated once on development replays, shared across profiles and
        // spellings. Log weights and caps limit the influence of frequent phrases.
        // Isolated bigrams require seven distinct sentences. Longer matches
        // carry context of their own, so they can contribute at lower support.
        for n in m.skip.values_mut() {
            *n = (n.ln_1p() * 1.9).min(2.5);
        }
        m.pairs.retain(|_, n| {
            *n = (*n - 5.0).max(1.0).ln().min(2.0);
            *n > 0.0
        });
        for (k, n) in &mut m.triples {
            *n = if k[2] == '\n' {
                n.ln() * 1.35
            } else if *n < 2.0 {
                0.3
            } else {
                (n.ln_1p() * 1.35).min(2.0)
            };
        }
        for n in m.four.values_mut() {
            *n = (n.ln_1p() * 5.7).min(4.2);
        }
        // Unseen adjacent pairs may still have document-level evidence. Back
        // off only if the first pair has independent support. Prefer direct counts.
        for (&k, &weight) in &m.skip {
            if m.pairs.contains_key(&[k[0], k[1]]) {
                m.four.entry(k).or_insert((weight * 2.5).min(3.6));
            }
        }
        m
    }
}

#[derive(Clone, Copy)]
pub(crate) struct History([char; WINDOW]);

impl History {
    pub(crate) fn new(left: &str, prefix: &str) -> Self {
        let mut t = ['\0'; WINDOW];
        for (slot, c) in t.iter_mut().zip(
            prefix
                .chars()
                .rev()
                .chain(left.chars().rev())
                .take_while(|&c| !clause_boundary(c)),
        ) {
            *slot = symbol(c);
        }
        Self(t)
    }

    pub(crate) fn score(self, word: &str, terminal: bool) -> f64 {
        static MODEL: std::sync::OnceLock<TextModel> = std::sync::OnceLock::new();
        let m = MODEL.get_or_init(|| TextModel::train(include_str!("../../data/zhiyi-corpus.txt")));
        self.evaluate(m, word, terminal)
    }

    fn evaluate(self, m: &TextModel, word: &str, terminal: bool) -> f64 {
        let mut t = self.0;
        let mut score = 0.0;
        for c in word.chars().map(symbol) {
            let p = m.pairs.get(&[t[0], c]).copied().unwrap_or_default();
            let tri = m.triples.get(&[t[1], t[0], c]).copied().unwrap_or_default();
            let quad = m
                .four
                .get(&[t[2], t[1], t[0], c])
                .copied()
                .unwrap_or_default();
            // Avoid counting all nested matches at full strength. The prior
            // matters most at the start, when no longer match is possible.
            let prior = if t[1] == '\0' { p } else { p * 0.45 };
            score += prior.max(tri.max(quad)) + 0.25 * tri;
            if p > 0.0 {
                let related = t[2..]
                    .windows(2)
                    .take_while(|a| a[1] != '\0')
                    .filter_map(|a| m.skip.get(&[a[1], a[0], t[0], c]))
                    .copied()
                    .fold(0.0, f64::max);
                score += related * if quad > 0.0 { 0.2 } else { 1.0 };
            }
            t.rotate_right(1);
            t[0] = c;
        }
        if terminal {
            // The end of the current input is provisional. When the user
            // continues typing, this bonus drops out of the new path score.
            let close = m
                .triples
                .get(&[t[1], t[0], '\n'])
                .copied()
                .unwrap_or_default();
            score += if crate::learn::is_han(t[2]) {
                close * 0.25
            } else {
                close
            };
        }
        score
    }
}

/// Reuse the chat model's existing log10 likelihoods. A single ambiguous
/// disyllable may move only when ten times as likely as the incumbent and twice as likely as
/// every other eligible path, with unchanged segmentation and context.
pub(crate) fn contextual_pick(
    words: &[Vec<&str>],
    ll: &[f64],
    masked: &[bool],
    base: usize,
    left: &str,
) -> usize {
    if base >= ll.len()
        || ll.len() > words.len()
        || ll.len() > masked.len()
        || masked[base]
        || !ll.iter().all(|v| v.is_finite())
    {
        return base;
    }
    let mut best = base;
    for i in 0..ll.len() {
        if !masked[i] && ll[i] > ll[best] {
            best = i;
        }
    }
    if best == base
        || ll[best] - ll[base] < 1.0
        || words[best].len() != words[base].len()
        || (0..ll.len())
            .any(|i| !masked[i] && i != best && ll[best] - ll[i] < std::f64::consts::LOG10_2)
    {
        return base;
    }
    let pair = |w: &str| w.chars().count() == 2 && w.chars().all(crate::learn::is_han);
    let mut changed = false;
    let mut support = left
        .chars()
        .rev()
        .take_while(|c| crate::learn::is_han(*c))
        .take(4)
        .count();
    for (&a, &b) in words[base].iter().zip(&words[best]) {
        if a == b {
            support += a.chars().filter(|c| crate::learn::is_han(*c)).count();
        } else if changed || !pair(a) || !pair(b) {
            return base;
        } else {
            changed = true;
        }
    }
    if changed && support >= 4 {
        best
    } else {
        base
    }
}

#[cfg(test)]
mod tests {
    use super::{History, TextModel};

    #[test]
    fn evidence_depends_on_corpus_and_context_even_for_unseen_combinations() {
        // Nothing in either training set contains the four adjacent test characters.
        // Swapping the two contexts must reverse the ranking with identical counts.
        let train = |a: &str, b: &str| {
            let mut text = String::new();
            for i in 0..8 {
                text.push_str(&format!("{a}慢慢變成藍色{i}\n{b}慢慢變成紅色{i}\n"));
            }
            TextModel::train(&text)
        };
        let difference = |m: &TextModel, before: &str| {
            let h = History::new(before, "");
            h.evaluate(m, "藍色", true) - h.evaluate(m, "紅色", true)
        };
        let m = train("天空", "晚霞");
        assert!(difference(&m, "天空") > 0.0);
        assert!(difference(&m, "晚霞") < 0.0);
        assert!(difference(&train("晚霞", "天空"), "天空") < 0.0);
        assert_eq!(difference(&m, "天空，"), 0.0);
        assert_eq!(difference(&m, "天空遠遠超過本段可以使用的上下文長度"), 0.0);
    }

    #[test]
    fn character_history_is_independent_of_segmentation_and_shares_numeric_evidence() {
        let m = TextModel::train("走過三座橋\n");
        let start = History::new("", "");
        let path = start.evaluate(&m, "走過", false)
            + History::new("", "走過").evaluate(&m, "七座橋", true);
        assert!(path > 0.0);
        assert!((path - start.evaluate(&m, "走過3座橋", true)).abs() < 1e-10);
        assert_eq!(History::new("走過", "").evaluate(&m, "三座橋", true), path);
        assert_eq!(start.evaluate(&m, "完全無關", true), 0.0);
    }

    #[test]
    fn a_repeated_phrase_in_one_sentence_does_not_create_frequency_support() {
        let m = TextModel::train("陽光陽光陽光陽光陽光陽光陽光陽光");
        assert_eq!(History::new("", "").evaluate(&m, "陽光", true), 0.0);
    }
}

#[cfg(test)]
mod first_choice_tests {
    use super::contextual_pick;
    #[test]
    fn context_and_margin_are_required() {
        let words = [vec!["甲乙"], vec!["甲丙"], vec!["丁戊"]];
        let pick = |left, third, masked| {
            contextual_pick(&words, &[-2., -1., third], &[false, false, masked], 0, left)
        };
        assert_eq!(pick("春夏秋冬", -2., false), 1);
        assert_eq!(pick("", -2., false), 0);
        assert_eq!(pick("春夏秋冬", -1.1, false), 0);
        assert_eq!(pick("春夏秋冬", -1.1, true), 1);
        assert_eq!(pick("春夏秋冬", f64::NAN, false), 0);
    }
    #[test]
    fn respects_masks_segmentation_and_multiple_edits() {
        let pick = |other, mask| {
            contextual_pick(
                &[vec!["甲乙", "春夏", "秋冬"], other],
                &[-2., -1.],
                &[false, mask],
                0,
                "",
            )
        };
        assert_eq!(pick(vec!["甲丙", "春夏", "秋冬"], false), 1);
        assert_eq!(pick(vec!["甲丙", "春夏", "秋冬"], true), 0);
        assert_eq!(pick(vec!["甲丙", "春夏", "秋雨"], false), 0);
        assert_eq!(pick(vec!["甲", "丙", "春夏", "秋冬"], false), 0);
    }

    #[test]
    fn separates_incumbent_odds_from_runner_up_odds() {
        let words = [vec!["甲乙"], vec!["甲丙"], vec!["丁戊"]];
        let pick = |scores: &[f64]| {
            contextual_pick(&words[..scores.len()], scores, &[false; 3], 0, "春夏秋冬")
        };
        assert_eq!(pick(&[-0.999, 0.0]), 0);
        assert_eq!(pick(&[-1.0, 0.0]), 1);
        let twice = std::f64::consts::LOG10_2;
        assert_eq!(pick(&[-1.0, 0.0, -twice + 0.0001]), 0);
        assert_eq!(pick(&[-1.0, 0.0, -twice]), 1);
        assert_eq!(pick(&[-1.0, 0.0, -twice - 0.0001]), 1);
    }

    #[test]
    fn changed_span_is_one_han_pair_even_with_ample_context() {
        let pick = |a, b| contextual_pick(&[a, b], &[-2., -1.], &[false; 2], 0, "春夏秋冬");
        assert_eq!(pick(vec!["甲乙"], vec!["甲丙"]), 1);
        assert_eq!(pick(vec!["甲"], vec!["丙"]), 0);
        assert_eq!(pick(vec!["甲乙丁"], vec!["甲丙丁"]), 0);
        assert_eq!(pick(vec!["甲乙"], vec!["甲A"]), 0);
        assert_eq!(pick(vec!["甲A"], vec!["甲乙"]), 0);
        assert_eq!(
            pick(vec!["甲乙", "冬天", "山水"], vec!["甲丙", "冬天", "山河"]),
            0
        );
    }

    #[test]
    fn punctuation_stops_left_support_at_four_han_boundary() {
        let pick = |left| {
            contextual_pick(
                &[vec!["甲乙"], vec!["甲丙"]],
                &[-2., -1.],
                &[false; 2],
                0,
                left,
            )
        };
        assert_eq!(pick("夏秋冬"), 0);
        assert_eq!(pick("春，夏秋冬"), 0);
        assert_eq!(pick("春夏秋冬"), 1);
    }
}
