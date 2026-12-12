//! Local homophone features for the beam. No committed text is retained by this module.
//! Scores belong to candidate paths, never edits of the displayed or committed string.

#[derive(Clone, Copy, Default, PartialEq, Eq)]
pub(crate) enum Topic {
    #[default]
    Unknown,
    Tasks,
    ListItem,
    Agency,
}

fn clause_boundary(c: char) -> bool {
    matches!(
        c,
        '，' | ',' | '。' | '；' | ';' | '：' | ':' | '！' | '!' | '？' | '?' | '\n'
    )
}

impl Topic {
    pub(crate) fn from_text(text: &str) -> Self {
        // Limit weak cues to the current clause. A travel/agency cue is stronger than a list question.
        let clause = text.rsplit(clause_boundary).next().unwrap_or("").trim_end();
        if ["護照", "旅行社", "簽證", "委託", "出國", "仲介", "代辦", "找人"]
            .iter()
            .any(|cue| clause.contains(cue))
            || ["請人", "請誰", "專人", "幫忙", "協助", "可以", "幫人", "代為"]
                .iter()
                .any(|cue| clause.ends_with(cue))
        {
            return Self::Agency;
        }
        let work = [
            "專案", "會議", "工作", "任務", "清單", "工單", "開發", "需求", "待辦", "追蹤", "團隊",
        ]
        .iter()
        .any(|cue| clause.contains(cue));
        // The optional 的 may already have been committed in a preceding conversion.
        let stem = clause.strip_suffix('的').unwrap_or(clause);
        if stem.ends_with(['筆', '項']) {
            return Self::ListItem;
        }
        let list = [
            "哪些", "什麼", "幾個", "列出", "整理", "剩下", "新增", "刪除", "這些", "那些",
        ]
        .iter()
        .any(|cue| stem.ends_with(cue));
        let technical = clause.split(|c: char| !c.is_ascii_alphanumeric()).any(|token| {
            ["PR", "GitHub", "issue", "todo"]
                .iter()
                .any(|word| token.eq_ignore_ascii_case(word))
        });
        if work || list || technical {
            Self::Tasks
        } else {
            Self::Unknown
        }
    }
}

/// A repeated pair across punctuation can be a different word. Once the new clause
/// has a continuation, let its own context resolve the competing spellings.
pub fn ambiguous_restart(lex: &crate::Lexicon, left: &str, composed: &str, syllables: &[String]) -> bool {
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

// A predicate following the ambiguous word can resolve it even without a left cue.
// Only inspect the adjacent verb, with optional 都 or 已經. Don't search a whole sentence.
fn task_action(rest: &[String]) -> bool {
    let verb = match rest {
        [a, tail @ ..] if a == "ㄉㄡ" => tail,
        [a, b, tail @ ..] if a == "ㄧˇ" && b == "ㄐㄧㄥ" => tail,
        _ => rest,
    };
    matches!(verb, [a, b, ..] if matches!((a.as_str(), b.as_str()),
        ("ㄌㄧㄝˋ", "ㄔㄨ") | ("ㄓㄥˇ", "ㄌㄧˇ") | ("ㄨㄢˊ", "ㄔㄥˊ") | ("ㄗㄨㄛˋ", "ㄨㄢˊ")))
}

#[derive(Clone, Copy)]
pub(crate) enum Hint {
    None,
    Tasks(Topic),
    Ordinal(&'static str),
}

impl Hint {
    /// Compute once per edge, before walking the beam. Only match actual typed syllables.
    pub(crate) fn for_edge(word: &str, typed: &[String], rest: &[String], topic: Topic) -> Self {
        match word {
            // A final neutral-tone particle still belongs to the question. For a
            // substantive continuation let the model score the whole phrase.
            "待辦" if topic != Topic::Agency && (rest.is_empty() || matches!(rest, [s] if s.ends_with('˙'))) => {
                Self::Tasks(topic)
            }
            "待辦" if topic != Topic::Agency && task_action(rest) => Self::Tasks(Topic::ListItem),
            "題" | "步" | "項" | "頁" | "章" | "筆" | "節" | "個" | "批" | "一題" | "一步" | "一項" | "一頁"
            | "一章" | "一筆" | "一節" | "一個" | "一批"
                if matches!(typed, [.., di, yi, _] if di == "ㄉㄧˋ" && matches!(yi.as_str(), "ㄧˋ" | "ㄧˊ")) =>
            {
                Self::Ordinal(if word.starts_with('一') { "第" } else { "第一" })
            }
            _ => Self::None,
        }
    }

    pub(crate) fn bonus(self, prefix: &str) -> f64 {
        match self {
            Self::Tasks(context) => match Topic::from_text(prefix) {
                Topic::Agency => 0.0,
                Topic::Unknown if context == Topic::Unknown => 0.0,
                // A counter or a completion verb is more specific than a general workplace topic.
                Topic::ListItem => 3.8,
                _ if prefix.is_empty() || context == Topic::ListItem => 3.8,
                _ => 2.4,
            },
            Self::Ordinal(stem) => match prefix.strip_suffix(stem) {
                Some(before) if !before.ends_with(['在', '當', '土', '各', '塊']) => 3.5,
                _ => 0.0,
            },
            Self::None => 0.0,
        }
    }
}
