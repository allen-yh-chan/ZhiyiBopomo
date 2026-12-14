//! Disposable acceleration for user packs. Only read after validating the
//! sources. Bump VERSION when training, normalization or wire format changes.
use super::TextModel;
use crate::eval::sha256;
use std::{
    collections::HashMap,
    fs,
    io::{self, Read, Write},
    path::Path,
};

const VERSION: &[u8; 8] = b"ZHYCTX01";
const LIMIT: usize = 16 * 1024 * 1024;

fn encode<const N: usize>(out: &mut Vec<u8>, table: &HashMap<[char; N], f64>) {
    out.extend_from_slice(&(table.len() as u32).to_le_bytes());
    let mut entries: Vec<_> = table.iter().collect();
    entries.sort_unstable_by_key(|(k, _)| **k);
    for (key, weight) in entries {
        for c in key {
            out.extend_from_slice(&(*c as u32).to_le_bytes());
        }
        out.extend_from_slice(&weight.to_le_bytes());
    }
}
fn take<const N: usize>(data: &mut &[u8]) -> Option<[u8; N]> {
    let bytes = data.get(..N)?.try_into().ok()?;
    *data = &data[N..];
    Some(bytes)
}
fn decode<const N: usize>(data: &mut &[u8]) -> Option<HashMap<[char; N], f64>> {
    let count = u32::from_le_bytes(take(data)?) as usize;
    if count > data.len() / (4 * N + 8) {
        return None;
    }
    let mut result = HashMap::with_capacity(count);
    let mut last = None;
    for _ in 0..count {
        let mut key = ['\0'; N];
        for c in &mut key {
            *c = char::from_u32(u32::from_le_bytes(take(data)?))?;
        }
        let weight = f64::from_le_bytes(take(data)?);
        if !(0.0..=32.0).contains(&weight) || last.is_some_and(|prev| prev >= key) {
            return None;
        }
        result.insert(key, weight);
        last = Some(key);
    }
    Some(result)
}
fn unpack(bytes: &[u8], digest: &[u8; 32]) -> Option<TextModel> {
    let (mut data, hash) = bytes.split_at(bytes.len().checked_sub(32)?);
    if data.len() < 40 || &data[..8] != VERSION || &data[8..40] != digest || sha256(data) != hash {
        return None;
    }
    data = &data[40..];
    let model = TextModel {
        pairs: decode(&mut data)?,
        triples: decode(&mut data)?,
        four: decode(&mut data)?,
        skip: decode(&mut data)?,
    };
    data.is_empty().then_some(model)
}
pub(super) fn read(path: &Path, digest: &[u8; 32]) -> Option<TextModel> {
    let meta = fs::symlink_metadata(path).ok()?;
    if !meta.is_file() || meta.len() > LIMIT as u64 {
        return None;
    }
    let mut bytes = Vec::new();
    fs::File::open(path)
        .ok()?
        .take(LIMIT as u64 + 1)
        .read_to_end(&mut bytes)
        .ok()?;
    if bytes.len() > LIMIT {
        return None;
    }
    unpack(&bytes, digest)
}
pub(super) fn save(path: &Path, digest: &[u8; 32], m: &TextModel) -> io::Result<()> {
    if 88 + 16 * m.pairs.len() + 20 * m.triples.len() + 24 * (m.four.len() + m.skip.len()) > LIMIT {
        return Ok(());
    }
    let mut bytes = Vec::from(*VERSION);
    bytes.extend_from_slice(digest);
    encode(&mut bytes, &m.pairs);
    encode(&mut bytes, &m.triples);
    encode(&mut bytes, &m.four);
    encode(&mut bytes, &m.skip);
    bytes.extend_from_slice(&sha256(&bytes));
    let tmp = path.with_extension(format!("tmp-{}", std::process::id()));
    let mut options = fs::OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.mode(0o600);
    }
    let mut file = options.open(&tmp)?;
    let result = file.write_all(&bytes);
    drop(file);
    let result = result.and_then(|_| fs::rename(&tmp, path));
    if result.is_err() {
        let _ = fs::remove_file(tmp);
    }
    result
}

#[test]
fn malformed_tables_are_rejected() {
    let mut bytes = Vec::new();
    encode(&mut bytes, &HashMap::from([(['甲', '乙'], f64::NAN)]));
    assert!(decode::<2>(&mut bytes.as_slice()).is_none());
    assert!(decode::<4>(&mut [255u8; 4].as_slice()).is_none());
    assert!(unpack(&[], &[0; 32]).is_none());
}
