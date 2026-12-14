//! One immutable snapshot per engine. Only the build path touches the filesystem.
mod cache;
use super::TextModel;
use std::{
    fs,
    io::{self, Read},
    path::Path,
    sync::{Arc, Mutex, Weak},
};

const MAX_BYTES: usize = 256 * 1024;
const MAX_FILES: usize = 64;
const MAX_LINE: usize = 256;

fn read_text(path: &Path, remaining: usize) -> io::Result<String> {
    let meta = fs::symlink_metadata(path)?;
    if !meta.is_file() || meta.len() > remaining as u64 {
        return Err(io::ErrorKind::InvalidData.into());
    }
    let mut text = String::new();
    fs::File::open(path)?
        .take(remaining as u64 + 1)
        .read_to_string(&mut text)?;
    if text.starts_with('\u{feff}') {
        text.drain(..'\u{feff}'.len_utf8());
    }
    if text.len() > remaining
        || text.contains('\0')
        || text.trim().is_empty()
        || text.lines().any(|l| l.chars().count() > MAX_LINE)
    {
        return Err(io::ErrorKind::InvalidData.into());
    }
    Ok(text)
}

fn append(text: &mut String, path: &Path) -> io::Result<()> {
    let part = read_text(path, MAX_BYTES.saturating_sub(text.len() + 1))?;
    text.push_str(&part);
    text.push('\n');
    Ok(())
}

fn extensions(text: &mut String, dir: &Path) -> io::Result<()> {
    let mut paths = Vec::new();
    let meta = match fs::symlink_metadata(dir) {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(()),
        other => other?,
    };
    if !meta.is_dir() {
        return Err(io::ErrorKind::InvalidData.into());
    }
    for entry in fs::read_dir(dir)? {
        let path = entry?.path();
        if path.extension().is_some_and(|x| x == "txt")
            && !path.file_name().unwrap().to_string_lossy().starts_with('.')
        {
            if paths.len() >= MAX_FILES {
                return Err(io::ErrorKind::InvalidData.into());
            }
            paths.push(path);
        }
    }
    paths.sort();
    for path in paths {
        append(text, &path)?;
    }
    Ok(())
}

type Recent = Option<([u8; 32], Weak<TextModel>)>;
static RECENT: Mutex<Recent> = Mutex::new(None);

pub(crate) fn load(base: &Path, dir: Option<&Path>) -> io::Result<(Arc<TextModel>, bool)> {
    let mut text = String::new();
    append(&mut text, base)?;
    let original = text.len();
    let degraded = dir.is_some_and(|d| extensions(&mut text, d).is_err());
    if degraded {
        text.truncate(original);
    }
    let digest = crate::eval::sha256(text.as_bytes());
    if let Some(m) = RECENT.lock().ok().and_then(|c| {
        c.as_ref()
            .filter(|(d, _)| d == &digest)
            .and_then(|(_, m)| m.upgrade())
    }) {
        return Ok((m, degraded));
    }
    let cache_path = dir
        .filter(|_| !degraded && text.len() > original)
        .map(|d| d.join(".zhiyi-context.bin"));
    let cached = cache_path.as_deref().and_then(|p| cache::read(p, &digest));
    let model = Arc::new(cached.unwrap_or_else(|| {
        let m = TextModel::train(&text);
        if let Some(path) = cache_path {
            let _ = cache::save(&path, &digest, &m);
        }
        m
    }));
    if let Ok(mut c) = RECENT.lock() {
        *c = Some((digest, Arc::downgrade(&model)))
    }
    Ok((model, degraded))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn combines_distinct_lines_across_packs_and_reverts_on_failure() {
        let root = std::env::temp_dir().join(format!(
            "zhiyi-corpus-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir(&root).unwrap();
        let base = root.join("base");
        let dir = root.join("packs");
        fs::write(&base, "甲乙一\n甲乙二\n甲乙三\n甲乙四").unwrap();
        let load_pack = || load(&base, Some(&dir)).unwrap();
        let (old, err) = load_pack();
        assert!(!err && old.pairs.is_empty());
        fs::create_dir(&dir).unwrap();
        #[cfg(unix)]
        {
            let link = root.join("linked-packs");
            std::os::unix::fs::symlink(&dir, &link).unwrap();
            assert!(load(&base, Some(&link)).unwrap().1);
        }
        let path = dir.join("extra.txt");
        fs::write(&path, "\u{feff}甲乙一\r\n甲乙五\n甲乙六").unwrap();
        assert!(load_pack().0.pairs.is_empty());
        fs::write(&path, "甲乙五\n甲乙六\n甲乙七").unwrap();
        let (new, err) = load_pack();
        assert!(!err && new.pairs.contains_key(&['甲', '乙']));
        assert!(old.pairs.is_empty());
        let cache = dir.join(".zhiyi-context.bin");
        let bytes = fs::read(&cache).unwrap();
        let digest = bytes[8..40].try_into().unwrap();
        let reloaded = cache::read(&cache, &digest).unwrap();
        assert_eq!(new.pairs, reloaded.pairs);
        assert_eq!(new.triples, reloaded.triples);
        assert_eq!(new.four, reloaded.four);
        assert_eq!(new.skip, reloaded.skip);
        assert!(cache::read(&cache, &[0; 32]).is_none());
        let mut tampered = bytes.clone();
        tampered[40] ^= 1;
        fs::write(&cache, &tampered).unwrap();
        assert!(cache::read(&cache, &digest).is_none());
        drop(new);
        fs::write(&cache, b"incomplete").unwrap();
        assert!(load_pack().0.pairs.contains_key(&['甲', '乙']));
        assert_eq!(bytes, fs::read(&cache).unwrap());
        fs::rename(&path, dir.join("extra.disabled")).unwrap();
        assert!(load_pack().0.pairs.is_empty());
        for bad in [
            vec![255],
            vec![0xef, 0xbb, 0xbf],
            vec![0],
            vec![65; MAX_LINE + 1],
            vec![65; MAX_BYTES + 1],
        ] {
            fs::write(&path, bad).unwrap();
            let (m, err) = load_pack();
            assert!(err && m.pairs.is_empty());
        }
        // Count files independently of size. A bad last file invalidates the
        // whole extension set, including the valid pair from the first file.
        fs::write(&path, "甲乙五\n甲乙六\n甲乙七").unwrap();
        for i in 1..MAX_FILES {
            fs::write(dir.join(format!("z{i}.txt")), "甲乙一").unwrap();
        }
        let (at_limit, degraded) = load_pack();
        assert!(!degraded && at_limit.pairs.contains_key(&['甲', '乙']));
        fs::write(dir.join("z-extra.txt"), "甲乙一").unwrap();
        assert!(load_pack().1);
        fs::write(dir.join("z1.txt"), [0xff]).unwrap();
        fs::remove_file(dir.join("z-extra.txt")).unwrap();
        let (fallback, degraded) = load_pack();
        assert!(degraded && fallback.pairs.is_empty());
        let exact = "a".repeat(MAX_LINE);
        fs::write(&path, &exact).unwrap();
        assert!(read_text(&path, MAX_LINE).is_ok());
        assert!(read_text(&path, MAX_LINE - 1).is_err());
        fs::remove_dir_all(root).unwrap();
        assert!(load(&base, None).is_err());
    }
}
