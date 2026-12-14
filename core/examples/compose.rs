//! Minimal offline consumer. Pass the runtime lexicon directory as the only argument.
use core::engine::{Engine, Key, KeyKind, Layout};
use std::path::PathBuf;

fn main() {
    let lexicon = std::env::args_os()
        .nth(1)
        .expect("usage: compose <lexicon-dir>");
    let mut engine = Engine::new(&PathBuf::from(lexicon), Layout::Standard).expect("load lexicon");
    let first = engine.key(Key::ch('2', 0)).unwrap();
    assert_eq!(first.preedit, "ㄉ");
    for key in "u4u4wu6".chars() {
        engine.key(Key::ch(key, 0)).unwrap();
    }
    let list = engine.key(Key::new(KeyKind::Down)).unwrap();
    let index = list
        .candidates
        .iter()
        .position(|word| word == "題")
        .expect("candidate");
    let picked = engine.pick(index).unwrap().expect("valid selection");
    assert!(picked.preedit.ends_with('題'));
    assert!(picked.commit.is_empty());
    let sent = engine.key(Key::new(KeyKind::Enter)).unwrap();
    assert_eq!(sent.commit, picked.preedit);
    assert!(sent.preedit.is_empty());
}
