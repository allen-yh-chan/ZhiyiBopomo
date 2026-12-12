//! Evidence from public Traditional Chinese software messages. No document text is saved here.
use std::collections::HashMap;
use std::sync::OnceLock;

type Terms = HashMap<[char; 2], bool>;

fn terms() -> &'static Terms {
    static TERMS: OnceLock<Terms> = OnceLock::new();
    TERMS.get_or_init(|| {
        include_str!("../../data/packs/zhiyi-bopomo-terms.tsv")
            .lines()
            .map(|row| {
                let (pair, strong) = row.split_once('\t').unwrap();
                let mut chars = pair.chars();
                (
                    [chars.next().unwrap(), chars.next().unwrap()],
                    strong == "1",
                )
            })
            .collect()
    })
}

/// Only use the table to break a local ambiguity. A competing attested term
/// (e.g. 上線 vs 上限) leaves the decision to the ordinary language model.
/// A longer phrase needs separate evidence adjacent to the term, so a new
/// object can change the reading of the word in front of it.
pub(crate) fn adjust(
    candidates: &[&str],
    scores: &mut [f64],
    before: &str,
    masked: &[bool],
    known: impl Fn(&str) -> bool,
) {
    let n = candidates[0].chars().count();
    if n < 2 || candidates.iter().any(|c| c.chars().count() != n) {
        return;
    }
    // A pair in the localization may straddle two words. Only the raw
    // statistics are baked in. Consult the active lexicon at query time.
    let pairs = terms();
    let evidence = |pair: &[char]| {
        pairs
            .get(pair)
            .copied()
            .filter(|_| known(&pair.iter().collect::<String>()))
    };
    let rows: Vec<Vec<char>> = candidates.iter().map(|s| s.chars().collect()).collect();
    let after_ascii = before
        .trim_end()
        .chars()
        .rev()
        .take_while(char::is_ascii_alphabetic)
        .take(2)
        .count()
        == 2;
    let anchor = &rows[0];
    let mut strength = vec![0; rows.len()];
    for i in 0..n - 1 {
        let Some(word) = uncontested(&evidence, &rows, i) else {
            continue;
        };
        // Neighbours come from the same initial reading for every candidate.
        // Otherwise a rival can win by changing the evidence for an unrelated word.
        let left = i >= 2 && evidence(&anchor[i - 2..i]).is_some();
        let rest = &anchor[i + 2..];
        let right = rest.get(..2).and_then(&evidence).is_some();
        let further = rest.get(2..4).and_then(&evidence).is_some();
        // A final two-character object may complete a compound of its own.
        let support = if right && rest.len() > 2 && (left || further) {
            2
        } else if n == 2 || (after_ascii && i == 0) || right || (rest.is_empty() && left) {
            1
        } else {
            continue;
        };
        for (k, (row, level)) in rows.iter().zip(&mut strength).enumerate() {
            if !masked.get(k).copied().unwrap_or(false) && &row[i..i + 2] == word {
                *level = support.max(*level);
            }
        }
    }
    for (score, level) in scores.iter_mut().zip(strength) {
        *score += 2.0 * level as f64;
    }
}

fn uncontested<'a>(
    evidence: impl Fn(&[char]) -> Option<bool>,
    rows: &'a [Vec<char>],
    i: usize,
) -> Option<&'a [char]> {
    let mut term = None;
    let mut alternative = false;
    for row in rows {
        let word = &row[i..i + 2];
        match evidence(word) {
            None => alternative = true,
            Some(true) if term.is_none() || term == Some(word) => term = Some(word),
            _ => return None,
        }
    }
    term.filter(|_| alternative)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn software_pairs_must_be_words_in_the_active_lexicon() {
        let mut scores = [0.0; 2];
        adjust(&["對其", "對齊"], &mut scores, "", &[], |_| false);
        adjust(&["對其", "對齊"], &mut scores, "", &[], |_| true);
        assert_eq!(scores, [0.0; 2]);
        adjust(&["對其", "對齊"], &mut scores, "", &[], |w| w == "對齊");
        assert_eq!(scores, [0.0, 2.0]);
    }

    #[test]
    fn scores_only_unambiguous_evidence_without_overriding_a_mask() {
        let mut scores = [0.0, 0.0];
        // The VS Code messages contain 對其 across a word boundary.
        let known = |word: &str| word != "對其";
        adjust(&["上線", "上限"], &mut scores, "", &[], known);
        adjust(&["對其", "對齊"], &mut scores, "", &[false, true], known);
        adjust(&["代辦護照", "待辦護照"], &mut scores, "", &[], known);
        adjust(&["反映意見", "反應意見"], &mut scores, "", &[], known);
        assert_eq!(scores, [0.0; 2]);
        adjust(&["對其", "對齊"], &mut scores, "", &[], known);
        assert_eq!(scores, [0.0, 2.0]);
    }

    #[test]
    fn evidence_for_a_shared_term_does_not_change_when_an_unrelated_suffix_changes() {
        let mut scores = [0.0; 3];
        adjust(
            &["專案需要用在合併", "專案需要用再合併", "專案須要用再合併"],
            &mut scores,
            "",
            &[],
            |_| true,
        );
        assert_eq!(scores[0], scores[1]);
    }
}
