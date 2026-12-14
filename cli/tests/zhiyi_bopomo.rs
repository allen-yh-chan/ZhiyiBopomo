//! Replay standard physical keys through the production composer, including commit and model refresh.
use cli::common::{load_lenient, root};
use cli::replay::{build_engine, keys_of, replay_row, Cfg, PredAsync, Rerank};
use core::engine::{Engine, Key, KeyKind, Output};
use core::lm::Profile;

mod support;
use support::{slot, Slot};

fn engine(profile: Profile, learning: bool) -> (Slot, Engine) {
    let guard = slot();
    let root = root();
    let mut engine = build_engine(
        &root,
        &root.join("data/lm/bigram.sjlm"),
        Some(&root.join("data/lm/tinylm.sjtl")),
        Some(&root.join("data/lm/colloquial.sjlm")),
        profile,
        learning,
    )
    .unwrap();
    engine.set_forward_selection(true);
    engine.load_context_corpus(&root.join("data/zhiyi-corpus.txt"), None).unwrap();
    engine.set_context_model(true);
    (guard, engine)
}

#[test]
fn tasks_agencies_and_ordinal_readings() {
    let lenient = load_lenient().unwrap();
    let cfg = Cfg {
        correct: false,
        rerank: Rerank::Each,
        pred_async: PredAsync::Off,
        strict: true,
    };
    let mut failures = vec![];
    for profile in [Profile::Chat, Profile::Formal] {
        let (_guard, mut engine) = engine(profile, false);
        for (left, gold, reading) in [
            (
                "",
                "請把待辦逐項和我確認",
                "ㄑㄧㄥˇ ㄅㄚˇ ㄉㄞˋ ㄅㄢˋ ㄓㄨˊ ㄒㄧㄤˋ ㄏㄜˊ ㄨㄛˇ ㄑㄩㄝˋ ㄖㄣˋ",
            ),
            (
                "",
                "待辦逐項和我確認",
                "ㄉㄞˋ ㄅㄢˋ ㄓㄨˊ ㄒㄧㄤˋ ㄏㄜˊ ㄨㄛˇ ㄑㄩㄝˋ ㄖㄣˋ",
            ),
            (
                "",
                "待辦逐項和我確認",
                "ㄉㄞˋ ㄅㄢˋ ㄓㄨˊ ㄒㄧㄤˋ ㄏㄢˋ ㄨㄛˇ ㄑㄩㄝˋ ㄖㄣˋ",
            ),
            (
                "請把",
                "待辦逐項和我確認",
                "ㄉㄞˋ ㄅㄢˋ ㄓㄨˊ ㄒㄧㄤˋ ㄏㄜˊ ㄨㄛˇ ㄑㄩㄝˋ ㄖㄣˋ",
            ),
            (
                "",
                "請把代辦費逐項核對",
                "ㄑㄧㄥˇ ㄅㄚˇ ㄉㄞˋ ㄅㄢˋ ㄈㄟˋ ㄓㄨˊ ㄒㄧㄤˋ ㄏㄜˊ ㄉㄨㄟˋ",
            ),
            (
                "",
                "把待辦逐項核對",
                "ㄅㄚˇ ㄉㄞˋ ㄅㄢˋ ㄓㄨˊ ㄒㄧㄤˋ ㄏㄜˊ ㄉㄨㄟˋ",
            ),
            (
                "",
                "請代辦逐項確認費用",
                "ㄑㄧㄥˇ ㄉㄞˋ ㄅㄢˋ ㄓㄨˊ ㄒㄧㄤˋ ㄑㄩㄝˋ ㄖㄣˋ ㄈㄟˋ ㄩㄥˋ",
            ),
            (
                "",
                "然後移除待辦",
                "ㄖㄢˊ ㄏㄡˋ ㄧˊ ㄔㄨˊ ㄉㄞˋ ㄅㄢˋ",
            ),
            ("然後移除", "待辦", "ㄉㄞˋ ㄅㄢˋ"),
            ("", "移除代辦人", "ㄧˊ ㄔㄨˊ ㄉㄞˋ ㄅㄢˋ ㄖㄣˊ"),
            ("", "還有哪些待辦", "ㄏㄞˊ ㄧㄡˇ ㄋㄚˇ ㄒㄧㄝ ㄉㄞˋ ㄅㄢˋ"),
            ("還有哪些", "待辦", "ㄉㄞˋ ㄅㄢˋ"),
            ("請整理這個 PR 的", "待辦", "ㄉㄞˋ ㄅㄢˋ"),
            ("PR #57", "待辦", "ㄉㄞˋ ㄅㄢˋ"),
            ("請旅行社", "代辦", "ㄉㄞˋ ㄅㄢˋ"),
            ("", "新增一筆待辦", "ㄒㄧㄣ ㄗㄥ ㄧˋ ㄅㄧˇ ㄉㄞˋ ㄅㄢˋ"),
            ("幫我把剩下的", "待辦列出來", "ㄉㄞˋ ㄅㄢˋ ㄌㄧㄝˋ ㄔㄨ ㄌㄞˊ"),
            (
                "",
                "團隊的待辦都完成了嗎",
                "ㄊㄨㄢˊ ㄉㄨㄟˋ ㄉㄜ˙ ㄉㄞˋ ㄅㄢˋ ㄉㄡ ㄨㄢˊ ㄔㄥˊ ㄌㄜ˙ ㄇㄚ˙",
            ),
            ("新增一筆", "待辦", "ㄉㄞˋ ㄅㄢˋ"),
            ("團隊請專人", "代辦", "ㄉㄞˋ ㄅㄢˋ"),
            ("團隊的", "代辦公司", "ㄉㄞˋ ㄅㄢˋ ㄍㄨㄥ ㄙ"),
            ("這個專案可以請人", "代辦", "ㄉㄞˋ ㄅㄢˋ"),
            ("請旅行社把", "代辦費列出來", "ㄉㄞˋ ㄅㄢˋ ㄈㄟˋ ㄌㄧㄝˋ ㄔㄨ ㄌㄞˊ"),
            ("", "代辦護照", "ㄉㄞˋ ㄅㄢˋ ㄏㄨˋ ㄓㄠˋ"),
            (
                "",
                "新增一筆待辦，代辦護照",
                "ㄒㄧㄣ ㄗㄥ ㄧˋ ㄅㄧˇ ㄉㄞˋ ㄅㄢˋ ， ㄉㄞˋ ㄅㄢˋ ㄏㄨˋ ㄓㄠˋ",
            ),
            ("新增一筆待辦，", "代辦護照", "ㄉㄞˋ ㄅㄢˋ ㄏㄨˋ ㄓㄠˋ"),
            ("新增一筆待辦", "，代辦護照", "， ㄉㄞˋ ㄅㄢˋ ㄏㄨˋ ㄓㄠˋ"),
            ("新增一筆待辦，", "代辦簽證", "ㄉㄞˋ ㄅㄢˋ ㄑㄧㄢ ㄓㄥˋ"),
            ("新增一筆待辦，", "代辦證件", "ㄉㄞˋ ㄅㄢˋ ㄓㄥˋ ㄐㄧㄢˋ"),
            ("新增一筆待辦，", "代辦貸款", "ㄉㄞˋ ㄅㄢˋ ㄉㄞˋ ㄎㄨㄢˇ"),
            ("新增一筆待辦，", "代辦保險", "ㄉㄞˋ ㄅㄢˋ ㄅㄠˇ ㄒㄧㄢˇ"),
            ("現場反應，", "反映意見", "ㄈㄢˇ ㄧㄥˋ ㄧˋ ㄐㄧㄢˋ"),
            ("向老師反映，", "反應速度", "ㄈㄢˇ ㄧㄥˋ ㄙㄨˋ ㄉㄨˋ"),
            ("新增一筆待辦，", "代辦公司", "ㄉㄞˋ ㄅㄢˋ ㄍㄨㄥ ㄙ"),
            ("新增一筆待辦，", "待辦事項", "ㄉㄞˋ ㄅㄢˋ ㄕˋ ㄒㄧㄤˋ"),
            ("新增一筆待辦，", "待辦清單", "ㄉㄞˋ ㄅㄢˋ ㄑㄧㄥ ㄉㄢ"),
            ("請人代辦護照，", "新增一筆待辦", "ㄒㄧㄣ ㄗㄥ ㄧˋ ㄅㄧˇ ㄉㄞˋ ㄅㄢˋ"),
            ("", "專案還有待辦嗎", "ㄓㄨㄢ ㄢˋ ㄏㄞˊ ㄧㄡˇ ㄉㄞˋ ㄅㄢˋ ㄇㄚ˙"),
            (
                "這些都是今天工作會議上需要完成的項目，請你幫我把以下的任務新增一筆待辦，",
                "代辦護照",
                "ㄉㄞˋ ㄅㄢˋ ㄏㄨˋ ㄓㄠˋ",
            ),
            ("", "還有哪些代辦公司", "ㄏㄞˊ ㄧㄡˇ ㄋㄚˇ ㄒㄧㄝ ㄉㄞˋ ㄅㄢˋ ㄍㄨㄥ ㄙ"),
            ("", "第一題", "ㄉㄧˋ ㄧ ㄊㄧˊ"),
            ("", "第一題", "ㄉㄧˋ ㄧˊ ㄊㄧˊ"),
            ("", "第一題", "ㄉㄧˋ ㄧˋ ㄊㄧˊ"),
            ("", "第一題的答案", "ㄉㄧˋ ㄧˊ ㄊㄧˊ ㄉㄜ˙ ㄉㄚˊ ㄢˋ"),
            ("", "討論這個議題", "ㄊㄠˇ ㄌㄨㄣˋ ㄓㄜˋ ㄍㄜ˙ ㄧˋ ㄊㄧˊ"),
            ("", "值得一提", "ㄓˊ ㄉㄜˊ ㄧˋ ㄊㄧˊ"),
            ("", "在地議題", "ㄗㄞˋ ㄉㄧˋ ㄧˋ ㄊㄧˊ"),
            ("", "土地議題", "ㄊㄨˇ ㄉㄧˋ ㄧˋ ㄊㄧˊ"),
            ("", "程式已經部署", "ㄔㄥˊ ㄕˋ ㄧˇ ㄐㄧㄥ ㄅㄨˋ ㄕㄨˇ"),
            ("", "城市發展", "ㄔㄥˊ ㄕˋ ㄈㄚ ㄓㄢˇ"),
        ] {
            let syllables: Vec<_> = reading.split_whitespace().map(String::from).collect();
            let result = replay_row(&mut engine, left, &syllables, gold, &lenient, cfg).unwrap();
            if !result.first_ok || !result.final_ok {
                failures.push((profile, left, gold, reading, result.first));
            }
        }
    }
    assert!(failures.is_empty(), "{failures:?}");
}

fn type_reading(engine: &mut Engine, reading: &str) -> Output {
    let mut output = None;
    for key in reading.split_whitespace().flat_map(|s| keys_of(s).unwrap()) {
        let mut current = engine.key(key).unwrap();
        assert!(current.commit.is_empty());
        if let Some(job) = engine.take_rerank_job() {
            if let Some(update) = engine.apply_rerank(job.run()).unwrap() {
                current = update;
            }
        }
        output = Some(current);
    }
    output.unwrap()
}

#[test]
fn software_words_must_compete_with_everyday_homophones() {
    let (_guard, mut engine) = engine(Profile::Chat, false);
    let mut failures = Vec::new();
    for (left, expected, reading) in [
        ("", "程式已經部署", "ㄔㄥˊ ㄕˋ ㄧˇ ㄐㄧㄥ ㄅㄨˋ ㄕㄨˋ"),
        ("", "這座城市", "ㄓㄜˋ ㄗㄨㄛˋ ㄔㄥˊ ㄕˋ"),
        ("", "對齊", "ㄉㄨㄟˋ ㄑㄧˊ"),
        ("底下也沒有app", "圖示在", "ㄊㄨˊ ㄕˋ ㄗㄞˋ"),
        (
            "",
            "這個版本已經上線",
            "ㄓㄜˋ ㄍㄜ˙ ㄅㄢˇ ㄅㄣˇ ㄧˇ ㄐㄧㄥ ㄕㄤˋ ㄒㄧㄢˋ",
        ),
        ("", "這些待辦交給我", "ㄓㄜˋ ㄒㄧㄝ ㄉㄞˋ ㄅㄢˋ ㄐㄧㄠ ㄍㄟˇ ㄨㄛˇ"),
        ("", "這些代辦公司", "ㄓㄜˋ ㄒㄧㄝ ㄉㄞˋ ㄅㄢˋ ㄍㄨㄥ ㄙ"),
        (
            "",
            "附近還有哪些代辦服務",
            "ㄈㄨˋ ㄐㄧㄣˋ ㄏㄞˊ ㄧㄡˇ ㄋㄚˇ ㄒㄧㄝ ㄉㄞˋ ㄅㄢˋ ㄈㄨˊ ㄨˋ",
        ),
        (
            "可以先放著，",
            "等到有專案需要用再合併",
            "ㄉㄥˇ ㄉㄠˋ ㄧㄡˇ ㄓㄨㄢ ㄢˋ ㄒㄩ ㄧㄠˋ ㄩㄥˋ ㄗㄞˋ ㄏㄜˊ ㄅㄧㄥˋ",
        ),
    ] {
        engine.set_left_context(left);
        let preedit = type_reading(&mut engine, reading).preedit;
        let committed = engine.key(Key::new(KeyKind::Enter)).unwrap().commit;
        if preedit != expected || committed != expected {
            failures.push((expected, preedit, committed));
        }
    }
    assert!(failures.is_empty(), "{failures:?}");
}

#[test]
fn mixed_script_completion_preserves_both_senses() {
    use core::engine::MOD_SHIFT;
    let (_guard, mut e) = engine(Profile::Chat, false);
    e.set_english(true).unwrap();
    let start = type_reading(&mut e, "ㄒㄧㄡ ㄉㄠˋ").preedit;
    let mut entered = String::new();
    let mut during = String::new();
    for letter in "pass".chars() {
        let output = e.key(Key::ch(letter, MOD_SHIFT)).unwrap();
        entered.push_str(&output.commit);
        during = output.preedit;
    }
    let end = type_reading(&mut e, "ㄨㄟˊ ㄓˇ").preedit;
    entered.push_str(&e.key(Key::new(KeyKind::Enter)).unwrap().commit);
    let mut controls = Vec::new();
    for reading in [
        "ㄒㄧㄡ ㄉㄠˋ ㄧˊ ㄅㄢˋ",
        "ㄒㄧㄡ ㄉㄠˋ ㄩㄢˋ",
        "ㄕㄤˋ ㄕㄢ ㄒㄧㄡ ㄉㄠˋ",
    ] {
        e.set_left_context("");
        controls.push(type_reading(&mut e, reading).preedit);
        e.key(Key::new(KeyKind::Enter)).unwrap();
    }
    assert_eq!(
        (
            start.as_str(),
            during.as_str(),
            end.as_str(),
            entered.as_str(),
            controls.iter().map(String::as_str).collect::<Vec<_>>()
        ),
        (
            "修到",
            "修到PASS",
            "修到PASS為止",
            "修到PASS為止",
            vec!["修到一半", "修道院", "上山修道"]
        )
    );
}

#[test]
fn mixed_text_survives_both_profiles_and_english_settings() {
    use core::engine::MOD_SHIFT;
    for profile in [Profile::Formal, Profile::Chat] {
        for english in [true, false] {
            let (_guard, mut e) = engine(profile, false);
            e.set_english(english).unwrap();
            for letters in ["pass", "ok", "ci", "xyz"] {
                e.set_left_context("");
                type_reading(&mut e, "ㄒㄧㄡ ㄉㄠˋ");
                let mut committed = String::new();
                for letter in letters.chars() {
                    let update = e.key(Key::ch(letter, MOD_SHIFT)).unwrap();
                    committed.push_str(&update.commit);
                    if !update.handled {
                        // With English runs disabled the host inserts Shift+letter.
                        committed.push(letter.to_ascii_uppercase());
                        e.set_left_context(&committed);
                    }
                    if let Some(job) = e.take_rerank_job() {
                        e.apply_rerank(job.run()).unwrap();
                    }
                }
                if english {
                    assert!(committed.is_empty());
                }
                let expected = format!("修到{}為止", letters.to_ascii_uppercase());
                let output = type_reading(&mut e, "ㄨㄟˊ ㄓˇ");
                assert_eq!(format!("{committed}{}", output.preedit), expected, "{profile:?} english={english}");
                committed.push_str(&e.key(Key::new(KeyKind::Enter)).unwrap().commit);
                assert_eq!(committed, expected);
            }
        }
    }
}

#[test]
fn whole_terms_and_numbered_steps_keep_their_boundaries() {
    let (_guard, mut e) = engine(Profile::Chat, false);
    let mut failures = Vec::new();
    for (expected, reading) in [
        ("裝飾器", "ㄓㄨㄤ ㄕˋ ㄑㄧˋ"),
        ("處理常式", "ㄔㄨˇ ㄌㄧˇ ㄔㄤˊ ㄕˋ"),
        ("左移", "ㄗㄨㄛˇ ㄧˊ"),
        ("可以做第六步", "ㄎㄜˇ ㄧˇ ㄗㄨㄛˋ ㄉㄧˋ ㄌㄧㄡˋ ㄅㄨˋ"),
        (
            "請把今天的待辦排好",
            "ㄑㄧㄥˇ ㄅㄚˇ ㄐㄧㄣ ㄊㄧㄢ ㄉㄜ˙ ㄉㄞˋ ㄅㄢˋ ㄆㄞˊ ㄏㄠˇ",
        ),
    ] {
        e.set_left_context("");
        let actual = type_reading(&mut e, reading).preedit;
        e.key(Key::new(KeyKind::Enter)).unwrap();
        if actual != expected {
            failures.push((expected, actual));
        }
    }
    assert!(failures.is_empty(), "{failures:?}");
}

#[test]
fn replay_corrects_from_the_start_and_tracks_the_cursor_after_a_pick() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    let lenient = load_lenient().unwrap();
    let cfg = Cfg {
        correct: true,
        rerank: Rerank::Final,
        pred_async: PredAsync::Off,
        strict: true,
    };
    let readings: Vec<String> = "ㄉㄞˋ ㄅㄢˋ ， ㄈㄢˇ ㄧㄥˋ"
        .split_whitespace()
        .map(String::from)
        .collect();
    let out = replay_row(&mut e, "還有哪些", &readings, "代辦，反映", &lenient, cfg).unwrap();
    assert!(!out.first_ok);
    assert_eq!(out.committed, "代辦，反映");
    assert!(out.picks > 0);
    let again = replay_row(&mut e, "還有哪些", &readings, "代辦，反映", &lenient, cfg).unwrap();
    assert!(again.first_ok, "{}", again.first);
}

#[test]
fn changing_the_last_character_never_learns_from_a_host_prefix_or_a_cancelled_pick() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    let lenient = load_lenient().unwrap();
    let cfg = Cfg {
        correct: true,
        rerank: Rerank::Final,
        pred_async: PredAsync::Off,
        strict: true,
    };
    let syllables = vec!["ㄧㄥˋ".to_string()];
    let host = replay_row(&mut e, "反", &syllables, "映", &lenient, cfg).unwrap();
    assert_eq!(host.committed, "映");
    assert!(e.learner().records().is_empty());
    e.set_left_context("");
    type_reading(&mut e, "ㄈㄢˇ ㄧㄥˋ");
    e.key(Key::new(KeyKind::Left)).unwrap();
    let page = e.key(Key::new(KeyKind::Space)).unwrap();
    let index = page.candidates.iter().position(|item| item == "映").unwrap();
    e.pick(index).unwrap();
    assert!(e.learner().records().is_empty());
    e.set_learning(false);
    e.set_learning(true);
    e.key(Key::new(KeyKind::Enter)).unwrap();
    assert!(e.learner().records().is_empty());
}

#[test]
fn a_learned_word_does_not_disable_correction_of_the_rest() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    let lenient = load_lenient().unwrap();
    let cfg = Cfg {
        correct: true,
        rerank: Rerank::Final,
        pred_async: PredAsync::Off,
        strict: true,
    };
    let utterance = "我昨天叫智慧代理幫我整理信件";
    let goal = "結果它直接把重要的那封封存了";
    let syllables: Vec<_> = "ㄐㄧㄝˊ ㄍㄨㄛˇ ㄊㄚ ㄓˊ ㄐㄧㄝ ㄅㄚˇ ㄓㄨㄥˋ ㄧㄠˋ ㄉㄜ˙ ㄋㄚˋ ㄈㄥ ㄈㄥ ㄘㄨㄣˊ ㄌㄜ˙"
        .split_whitespace()
        .map(String::from)
        .collect();
    let first = replay_row(&mut e, utterance, &syllables, goal, &lenient, cfg).unwrap();
    assert_eq!(first.committed, goal);
    assert!(first.picks > 0);
    let again = replay_row(&mut e, utterance, &syllables, goal, &lenient, cfg).unwrap();
    assert_eq!(again.first, goal, "skipped {} stretches", again.guard_skips);
    assert_eq!(again.picks, 0);
}

#[test]
fn new_syllables_revise_only_unlocked_text() {
    let (_guard, mut e) = engine(Profile::Chat, false);
    let list = "ㄏㄞˊ ㄧㄡˇ ㄋㄚˇ ㄒㄧㄝ ㄉㄞˋ ㄅㄢˋ";
    assert_eq!(type_reading(&mut e, list).preedit, "還有哪些待辦");
    assert_eq!(type_reading(&mut e, "ㄍㄨㄥ ㄙ").preedit, "還有哪些代辦公司");
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "還有哪些代辦公司");

    type_reading(&mut e, list);
    select_last_pair(&mut e, "代辦");
    assert_eq!(type_reading(&mut e, "ㄇㄚ˙").preedit, "還有哪些代辦嗎");
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "還有哪些代辦嗎");
}

fn select_last_pair(e: &mut Engine, word: &str) {
    highlight_tail(e, 2, word);
    e.key(Key::new(KeyKind::Enter)).unwrap();
}

fn highlight_tail(e: &mut Engine, length: usize, word: &str) {
    for _ in 0..length {
        e.key(Key::new(KeyKind::Left)).unwrap();
    }
    let mut page = e.key(Key::new(KeyKind::Space)).unwrap();
    for _ in 0..page.total {
        if page.candidates[page.selected.unwrap()] == word {
            return;
        }
        page = e.key(Key::new(KeyKind::Right)).unwrap();
    }
    panic!("missing alternative {word}");
}

#[test]
fn passport_after_a_committed_task_keeps_the_two_senses_separate() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    type_reading(&mut e, "ㄒㄧㄣ ㄗㄥ ㄧˋ ㄅㄧˇ ㄉㄞˋ ㄅㄢˋ");
    select_last_pair(&mut e, "待辦");
    type_reading(&mut e, "，");
    let prefix = e.key(Key::new(KeyKind::Enter)).unwrap().commit;
    assert_eq!(prefix, "新增一筆待辦，");
    e.set_left_context(&prefix);
    let pair = "ㄉㄞˋ ㄅㄢˋ";
    let passport = "ㄏㄨˋ ㄓㄠˋ";
    assert_eq!(type_reading(&mut e, pair).preedit, "待辦");
    assert_eq!(type_reading(&mut e, passport).preedit, "代辦護照");
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "代辦護照");

    // An explicit selection inside this composition still wins.
    e.set_left_context(&prefix);
    type_reading(&mut e, pair);
    select_last_pair(&mut e, "待辦");
    assert_eq!(type_reading(&mut e, passport).preedit, "待辦護照");
}

#[test]
fn select_from_start_of_word_or_character() {
    let (_guard, mut e) = engine(Profile::Chat, false);
    type_reading(&mut e, "ㄏㄞˊ ㄧㄡˇ ㄋㄚˇ ㄒㄧㄝ ㄉㄞˋ ㄅㄢˋ ㄇㄚ˙");
    e.key(Key::new(KeyKind::Left)).unwrap();
    for open in [KeyKind::Space, KeyKind::Down] {
        e.key(Key::new(KeyKind::Left)).unwrap();
        e.key(Key::new(KeyKind::Left)).unwrap();
        let page = e.key(Key::new(open)).unwrap();
        assert_eq!(page.cursor_utf16, 4);
        assert_eq!(page.active_span_utf16_start, 4, "{:?}", page.candidates);
        let want = if open == KeyKind::Space { "代辦" } else { "待辦" };
        let index = page.candidates.iter().position(|w| w == want).unwrap();
        let picked = e.pick(index).unwrap().unwrap();
        assert_eq!(picked.preedit, format!("還有哪些{want}嗎"));
        assert_eq!(picked.cursor_utf16, 6);
    }
    e.key(Key::new(KeyKind::Enter)).unwrap();
    type_reading(&mut e, "ㄉㄧˋ ㄧˋ ㄊㄧˊ");
    for position in [KeyKind::End, KeyKind::Left] {
        e.key(Key::new(position)).unwrap();
        let page = e.key(Key::new(KeyKind::Down)).unwrap();
        assert_eq!((page.active_span_utf16_start, page.active_span_utf16_len), (2, 1));
        assert!(page.candidates.iter().any(|w| w == "題"));
        assert!(page.candidates.iter().any(|w| w == "提"));
        e.key(Key::new(KeyKind::Esc)).unwrap();
    }
    e.key(Key::new(KeyKind::Home)).unwrap();
    let page = e.key(Key::new(KeyKind::Space)).unwrap();
    assert_eq!(page.active_span_utf16_start, 0);
    let first = page.candidates.iter().position(|w| w == "地").unwrap();
    let picked = e.pick(first).unwrap().unwrap();
    assert_eq!(picked.cursor_utf16, 1);
    assert_eq!(picked.preedit, "地一題");
}

#[test]
fn space_at_english_and_digit_boundaries_follows_selection_direction() {
    use core::engine::MOD_SHIFT;
    let (_guard, mut e) = engine(Profile::Chat, false);
    e.set_english(true).unwrap();
    for forward in [true, false] {
        e.set_forward_selection(forward);
        for prefix in ["Windows", "25", "Windows "] {
            e.set_left_context("");
            let digits = prefix == "25";
            for c in prefix.trim().chars() {
                let flags = if c.is_ascii_uppercase() { MOD_SHIFT } else { 0 };
                e.key(Key::ch(c.to_ascii_lowercase(), flags)).unwrap();
            }
            // Space ends the English run. A digit buffer also emits a space.
            let mut out = e.key(Key::new(KeyKind::Space)).unwrap();
            if digits {
                assert_eq!(out.preedit, "25 ");
                out = e.key(Key::new(KeyKind::Backspace)).unwrap();
            } else if prefix.ends_with(' ') {
                out = e.key(Key::new(KeyKind::Space)).unwrap();
            }
            assert_eq!(out.preedit, prefix);
            let composed = type_reading(&mut e, "ㄏㄣˇ ㄏㄠˇ").preedit;
            assert_eq!(composed, format!("{prefix}很好"));
            e.key(Key::new(KeyKind::Left)).unwrap();
            let at = e.key(Key::new(KeyKind::Left)).unwrap().cursor_utf16;
            assert_eq!(at as usize, prefix.len());
            let space = e.key(Key::new(KeyKind::Space)).unwrap();
            if forward {
                assert_eq!(space.preedit, composed);
                assert_eq!(space.active_span_utf16_start, at);
                assert!(!space.candidates.is_empty());
                let escaped = e.key(Key::new(KeyKind::Esc)).unwrap();
                assert_eq!(escaped.cursor_utf16, at);
                let down = e.key(Key::new(KeyKind::Down)).unwrap();
                assert_eq!(down.active_span_utf16_start, at);
                assert_eq!(down.candidates, space.candidates);
                e.key(Key::new(KeyKind::Esc)).unwrap();
                if prefix == "Windows" {
                    let shorter = e.key(Key::new(KeyKind::Backspace)).unwrap();
                    assert_eq!(shorter.preedit, "Window很好");
                    assert_eq!(shorter.english_run_utf16_start, 0);
                    assert_eq!(shorter.english_run_utf16_len, 6);
                }
            } else {
                assert_eq!(space.preedit, format!("{prefix} 很好"));
                assert!(space.candidates.is_empty());
            }
            e.key(Key::new(KeyKind::Enter)).unwrap();
        }
    }
}

#[test]
fn forward_selection_preserves_english_writings_and_ascii_space() {
    use core::engine::MOD_SHIFT;
    let (_guard, mut e) = engine(Profile::Chat, false);
    e.set_english(true).unwrap();
    e.set_forward_selection(true);
    e.key(Key::ch('w', MOD_SHIFT)).unwrap();
    for c in "indows".chars() {
        e.key(Key::ch(c, 0)).unwrap();
    }
    e.key(Key::new(KeyKind::Space)).unwrap();
    assert_eq!(type_reading(&mut e, "ㄏㄣˇ ㄏㄠˇ").preedit, "Windows很好");
    assert_eq!(e.key(Key::new(KeyKind::Home)).unwrap().cursor_utf16, 0);
    let writings = e.key(Key::new(KeyKind::Down)).unwrap();
    assert_eq!(writings.candidates, ["Windows", "windows", "WINDOWS"]);
    e.key(Key::new(KeyKind::Esc)).unwrap();
    assert_eq!(e.key(Key::new(KeyKind::Right)).unwrap().cursor_utf16, 7);
    e.set_ascii(true).unwrap();
    let space = e.key(Key::new(KeyKind::Space)).unwrap();
    assert_eq!(space.preedit, "Windows 很好");
    assert!(space.candidates.is_empty());
}

#[test]
fn digit_window_at_end_excludes_predictions_only_for_forward_selection() {
    let (_guard, mut e) = engine(Profile::Chat, false);
    e.set_english(true).unwrap();
    e.set_prediction(true).unwrap();
    for forward in [true, false] {
        e.set_forward_selection(forward);
        e.set_left_context("");
        e.key(Key::ch('1', 0)).unwrap();
        let digits = e.key(Key::ch('0', 0)).unwrap();
        assert_eq!(digits.preedit, "10");
        assert!(!digits.candidates.is_empty());
        let down = e.key(Key::new(KeyKind::Down)).unwrap();
        let mut expected = if forward { Vec::new() } else { digits.candidates };
        expected.extend(["0".to_string(), "０".to_string()]);
        // The last two entries can be on a second page with predictions on.
        assert_eq!(down.total as usize, expected.len());
        let mut shown = down.candidates;
        for _ in 1..down.total {
            let page = e.key(Key::new(KeyKind::Right)).unwrap();
            let offset = shown.len() - page.first as usize;
            shown.extend(page.candidates.into_iter().skip(offset));
        }
        assert_eq!(shown, expected);
        e.key(Key::new(KeyKind::Esc)).unwrap();
        e.key(Key::new(KeyKind::Enter)).unwrap();
    }
}

struct LearningDir(std::path::PathBuf);
impl Drop for LearningDir {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

#[test]
fn explicit_choice_can_be_learned_and_cleared() {
    let path = std::env::temp_dir().join(format!("zhiyi-bopomo-test-{}", std::process::id()));
    std::fs::create_dir(&path).unwrap();
    let dir = LearningDir(path);
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.learning_open(&dir.0).unwrap();
    let reading = "ㄉㄞˋ ㄅㄢˋ";
    let left = "還有哪些";
    e.set_left_context(left);
    assert_eq!(type_reading(&mut e, reading).preedit, "待辦");
    select_last_pair(&mut e, "代辦");
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "代辦");
    e.set_left_context(left);
    assert_eq!(type_reading(&mut e, reading).preedit, "代辦");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.learning_clear().unwrap();
    assert!(std::fs::read_dir(&dir.0).unwrap().next().is_none());
    e.set_left_context(left);
    assert_eq!(type_reading(&mut e, reading).preedit, "待辦");
}

#[test]
fn correcting_one_character_reaches_the_same_pair_in_context() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    let left = "老師舉出生活中的";
    let reading = "ㄕˊ ㄌㄧˋ";
    e.set_left_context("他用勝利證明自己的");
    assert_eq!(type_reading(&mut e, reading).preedit, "實力");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.set_left_context(left);
    assert_eq!(type_reading(&mut e, reading).preedit, "實力");
    highlight_tail(&mut e, 1, "例");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    assert!(e.learner().records().is_empty());
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "實例");
    let records = e.learner().records();
    assert_eq!(records.len(), 1);
    assert_eq!(records[0].context, "中的");
    assert_eq!(records[0].word, "實例");
    assert_eq!(records[0].reading, ["ㄕˊ", "ㄌㄧˋ"]);
    e.set_left_context(left);
    assert_eq!(type_reading(&mut e, reading).preedit, "實例");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.set_left_context("他用勝利證明自己的");
    assert_eq!(type_reading(&mut e, reading).preedit, "實力");
}

#[test]
fn pair_key_comes_from_the_composition_before_the_word() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    let reading = "ㄈㄚ ㄕㄥ ㄏㄨㄚˋ ㄒㄩㄝˊ ㄈㄢˇ ㄧㄥˋ";
    assert_eq!(type_reading(&mut e, reading).preedit, "發生化學反應");
    assert_eq!(e.path_starts(), [0, 2], "the corrected pair ends a longer term");
    e.key(Key::new(KeyKind::Left)).unwrap();
    let page = e.key(Key::new(KeyKind::Space)).unwrap();
    let index = page.candidates.iter().position(|w| w == "映").unwrap();
    e.pick(index).unwrap();
    assert!(e.learner().records().is_empty());
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "發生化學反映");
    let records = e.learner().records();
    assert_eq!(records.len(), 1);
    assert_eq!(records[0].context, "化學");
    assert_eq!(records[0].word, "反映");
    assert_eq!(records[0].reading, ["ㄈㄢˇ", "ㄧㄥˋ"]);
}

#[test]
fn forget_pending_pair_before_enter_does_not_reteach_it() {
    let path = std::env::temp_dir().join(format!("zhiyi-forget-pair-{}", std::process::id()));
    std::fs::create_dir(&path).unwrap();
    let dir = LearningDir(path);
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.learning_open(&dir.0).unwrap();
    let reading = "ㄕˊ ㄌㄧˋ";
    for existing in [false, true] {
        if existing {
            e.set_left_context("他用勝利證明自己的");
            assert_eq!(type_reading(&mut e, reading).preedit, "實力");
            select_last_pair(&mut e, "實例");
            e.key(Key::new(KeyKind::Enter)).unwrap();
            assert!(e.learner().records().iter().any(|r| r.word == "實例"));
        }
        e.set_left_context("老師舉出生活中的");
        assert_eq!(type_reading(&mut e, reading).preedit, "實力");
        highlight_tail(&mut e, 1, "例");
        e.key(Key::new(KeyKind::Enter)).unwrap();
        highlight_tail(&mut e, 2, "實例");
        e.key(Key { kind: KeyKind::Backspace, ch: '\0', modifiers: core::engine::MOD_COMMAND }).unwrap();
        e.key(Key::new(KeyKind::Esc)).unwrap();
        assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "實例");
        assert!(e.learner().records().is_empty());
        e.learning_open(&dir.0).unwrap();
        assert!(e.learner().records().is_empty());
    }
}

#[test]
fn first_character_pair_repick_is_specific_to_the_whole_word() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    let reading = "ㄉㄞˋ ㄅㄢˋ";
    let left = "還有哪些";
    e.set_left_context(left);
    assert_eq!(type_reading(&mut e, reading).preedit, "待辦");
    highlight_tail(&mut e, 2, "代");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    assert!(e.learner().records().is_empty());
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "代辦");
    e.set_left_context(left);
    assert_eq!(type_reading(&mut e, reading).preedit, "代辦");
    let records = e.learner().records();
    assert_eq!(records.len(), 1);
    assert_eq!(records[0].context, "哪些");
    assert_eq!(records[0].word, "代辦");
    assert_eq!(records[0].reading, ["ㄉㄞˋ", "ㄅㄢˋ"]);
}

#[test]
fn forget_first_character_pair_does_not_teach_the_single_character() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.set_left_context("還有哪些");
    assert_eq!(type_reading(&mut e, "ㄉㄞˋ ㄅㄢˋ").preedit, "待辦");
    highlight_tail(&mut e, 2, "代");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.key(Key::new(KeyKind::End)).unwrap();
    highlight_tail(&mut e, 2, "代辦");
    e.set_context_model(false);
    e.set_forward_selection(false);
    e.key(Key { kind: KeyKind::Backspace, ch: '\0', modifiers: core::engine::MOD_COMMAND }).unwrap();
    e.set_forward_selection(true);
    e.set_context_model(true);
    e.key(Key::new(KeyKind::Esc)).unwrap();
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "代辦");
    assert!(e.learner().records().is_empty());
}

#[test]
fn selecting_the_unchanged_neighbor_does_not_broaden_the_preference() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.set_left_context("還有哪些");
    assert_eq!(type_reading(&mut e, "ㄉㄞˋ ㄅㄢˋ").preedit, "待辦");
    highlight_tail(&mut e, 2, "代");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.key(Key::new(KeyKind::End)).unwrap();
    highlight_tail(&mut e, 1, "辦");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "代辦");
    let records = e.learner().records();
    assert_eq!(records.len(), 1);
    assert_eq!(records[0].word, "代辦");
}

#[test]
fn pair_guard_discards_a_changed_neighbor_without_teaching_a_single() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.set_left_context("還有哪些");
    assert_eq!(type_reading(&mut e, "ㄉㄞˋ ㄅㄢˋ").preedit, "待辦");
    highlight_tail(&mut e, 2, "代");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.key(Key::new(KeyKind::End)).unwrap();
    e.key(Key::new(KeyKind::Backspace)).unwrap();
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "代");
    assert!(e.learner().records().is_empty());
}

#[test]
fn pair_guard_rechecks_the_neighbor_even_when_readings_still_match() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.set_left_context("還有哪些");
    assert_eq!(type_reading(&mut e, "ㄉㄞˋ ㄅㄢˋ").preedit, "待辦");
    highlight_tail(&mut e, 2, "代");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.key(Key::new(KeyKind::End)).unwrap();
    highlight_tail(&mut e, 1, "半");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "代半");
    let records = e.learner().records();
    assert_eq!(records.len(), 1);
    assert_eq!(records[0].word, "半");
}

#[test]
fn pair_guard_reverting_to_original_before_commit_teaches_nothing() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.set_left_context("還有哪些");
    assert_eq!(type_reading(&mut e, "ㄉㄞˋ ㄅㄢˋ").preedit, "待辦");
    for word in ["代", "待"] {
        e.key(Key::new(KeyKind::End)).unwrap();
        highlight_tail(&mut e, 2, word);
        e.key(Key::new(KeyKind::Enter)).unwrap();
    }
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "待辦");
    assert!(e.learner().records().is_empty());
}

#[test]
fn pair_guard_without_forward_selection_skips_the_learned_pool() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.set_english(true).unwrap();
    e.set_english_overwrite(false).unwrap();
    let reading = "ㄇㄟˊ ㄩˇ ㄐㄧㄢ ㄖㄥˊ ㄉㄞˋ ㄐㄧˇ ㄈㄣ ㄓˋ ㄑㄧˋ";
    assert_eq!(type_reading(&mut e, reading).preedit, "眉宇間仍帶幾分志氣");
    highlight_tail(&mut e, 2, "稚");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.key(Key::new(KeyKind::Enter)).unwrap();
    e.set_forward_selection(false);
    let result = type_reading(&mut e, reading);
    assert!(result.preedit.ends_with("稚氣"));
    assert_eq!(e.guard_skips(), 1);
}

#[test]
fn repicking_the_original_character_keeps_the_original_pair_boundary() {
    let (_guard, mut e) = engine(Profile::Chat, true);
    e.set_left_context("還有哪些");
    assert_eq!(type_reading(&mut e, "ㄉㄞˋ ㄅㄢˋ").preedit, "待辦");
    for word in ["待", "代", "待", "代"] {
        e.key(Key::new(KeyKind::End)).unwrap();
        highlight_tail(&mut e, 2, word);
        e.key(Key::new(KeyKind::Enter)).unwrap();
        assert!(e.learner().records().is_empty());
    }
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, "代辦");
    let records = e.learner().records();
    assert_eq!(records.len(), 1);
    assert_eq!(records[0].word, "代辦");
}

#[test]
fn a_learned_pair_keeps_the_independent_prefix_correction() {
    let (_slot, mut e) = engine(Profile::Chat, true);
    e.set_english(true).unwrap();
    e.set_english_overwrite(false).unwrap();
    let reading = "ㄇㄟˊ ㄩˇ ㄐㄧㄢ ㄖㄥˊ ㄉㄞˋ ㄐㄧˇ ㄈㄣ ㄓˋ ㄑㄧˋ";
    assert_eq!(type_reading(&mut e, reading).preedit, "眉宇間仍帶幾分志氣");
    highlight_tail(&mut e, 2, "稚");
    e.key(Key::new(KeyKind::Enter)).unwrap();
    let expected = "眉宇間仍帶幾分稚氣";
    assert_eq!(e.key(Key::new(KeyKind::Enter)).unwrap().commit, expected);
    assert_eq!(e.learner().records()[0].word, "稚氣");
    assert_eq!(type_reading(&mut e, reading).preedit, expected);
}

#[test]
fn chat_uses_context_without_a_previous_correction() {
    let lenient = load_lenient().unwrap();
    let (_guard, mut e) = engine(Profile::Chat, false);
    let syllables = ["ㄒㄧㄥˊ".to_owned(), "ㄌㄧˇ".to_owned()];
    let cfg = Cfg {
        correct: false,
        rerank: Rerank::Each,
        pred_async: PredAsync::Off,
        strict: true,
    };
    for (left, gold) in [("學生起立向校長", "行禮"), ("旅客下車前請帶走隨身", "行李")] {
        let result = replay_row(&mut e, left, &syllables, gold, &lenient, cfg).unwrap();
        assert!(result.first_ok && result.final_ok, "{left} {:?}", result.first);
    }
}

#[test]
fn clause_initial_homophones_use_the_continuation() {
    let lenient = load_lenient().unwrap();
    let cfg = Cfg {
        correct: false,
        rerank: Rerank::Each,
        pred_async: PredAsync::Off,
        strict: true,
    };
    for profile in [Profile::Chat, Profile::Formal] {
        let (_guard, mut e) = engine(profile, false);
        for (left, gold, reading) in [
            ("看狀況是不是一樣，", "為兩點測試先準備", "ㄨㄟˋ ㄌㄧㄤˇ ㄉㄧㄢˇ ㄘㄜˋ ㄕˋ ㄒㄧㄢ ㄓㄨㄣˇ ㄅㄟˋ"),
            ("先確認網路正常", "，為兩點測試先準備", "， ㄨㄟˋ ㄌㄧㄤˇ ㄉㄧㄢˇ ㄘㄜˋ ㄕˋ ㄒㄧㄢ ㄓㄨㄣˇ ㄅㄟˋ"),
            ("看狀況是不是一樣，", "未完成的工作", "ㄨㄟˋ ㄨㄢˊ ㄔㄥˊ ㄉㄜ˙ ㄍㄨㄥ ㄗㄨㄛˋ"),
            ("看狀況是不是一樣，", "兩位同事", "ㄌㄧㄤˇ ㄨㄟˋ ㄊㄨㄥˊ ㄕˋ"),
            ("看狀況是不是一樣，", "味道很好", "ㄨㄟˋ ㄉㄠˋ ㄏㄣˇ ㄏㄠˇ"),
            ("看狀況是不是一樣，", "衛生紙用完了", "ㄨㄟˋ ㄕㄥ ㄓˇ ㄩㄥˋ ㄨㄢˊ ㄌㄜ˙"),
        ] {
            let syllables = reading.split_whitespace().map(str::to_owned).collect::<Vec<_>>();
            let result = replay_row(&mut e, left, &syllables, gold, &lenient, cfg).unwrap();
            assert!(result.first_ok && result.final_ok, "{left}{gold} {:?}", result.first);
        }
    }
}
