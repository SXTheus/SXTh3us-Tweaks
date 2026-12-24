//! Registro. Caminhos comecam com HKLM\, HKCU\ ou HKU\. HKCU vira HKU\<SID> do usuario que abriu o app,
//! para funcionar mesmo quando outra conta autoriza o administrador.

use crate::journal::{Journal, Old, Undo};
use std::io::ErrorKind;
use winreg::enums::*;
use winreg::{RegKey, RegValue};

pub fn user_path(path: &str, sid: &str) -> String {
    path.strip_prefix("HKCU\\").map_or_else(|| path.to_string(), |p| format!("HKU\\{sid}\\{p}"))
}

fn split(path: &str) -> Result<(RegKey, &str), String> {
    let (hive, sub) = path.split_once('\\').ok_or("caminho de registro invalido")?;
    let root = match hive {
        "HKLM" => HKEY_LOCAL_MACHINE,
        "HKU" => HKEY_USERS,
        "HKCU" => HKEY_CURRENT_USER,
        _ => return Err(format!("raiz desconhecida: {hive}")),
    };
    Ok((RegKey::predef(root), sub))
}

pub fn exists(path: &str) -> bool {
    split(path).is_ok_and(|(r, s)| r.open_subkey_with_flags(s, KEY_READ).is_ok())
}

pub fn read(path: &str, name: &str) -> Option<RegValue> {
    let (r, s) = split(path).ok()?;
    r.open_subkey_with_flags(s, KEY_READ).ok()?.get_raw_value(name).ok()
}

pub fn read_u32(path: &str, name: &str) -> Option<u32> {
    let v = read(path, name)?;
    (v.vtype == REG_DWORD && v.bytes.len() == 4).then(|| u32::from_le_bytes([v.bytes[0], v.bytes[1], v.bytes[2], v.bytes[3]]))
}

pub fn read_text(path: &str, name: &str) -> Option<String> {
    let (r, s) = split(path).ok()?;
    r.open_subkey_with_flags(s, KEY_READ).ok()?.get_value(name).ok()
}

pub fn read_multi(path: &str, name: &str) -> Option<Vec<String>> {
    let (r, s) = split(path).ok()?;
    r.open_subkey_with_flags(s, KEY_READ).ok()?.get_value(name).ok()
}

pub fn subkeys(path: &str) -> Vec<String> {
    split(path)
        .ok()
        .and_then(|(r, s)| r.open_subkey_with_flags(s, KEY_READ).ok())
        .map(|k| k.enum_keys().flatten().collect())
        .unwrap_or_default()
}

pub fn value_names(path: &str) -> Vec<String> {
    split(path)
        .ok()
        .and_then(|(r, s)| r.open_subkey_with_flags(s, KEY_READ).ok())
        .map(|k| k.enum_values().flatten().map(|v| v.0).collect())
        .unwrap_or_default()
}

fn utf16(s: &str) -> Vec<u8> {
    s.encode_utf16().chain([0]).flat_map(u16::to_le_bytes).collect()
}

pub fn dword(v: u32) -> RegValue {
    RegValue { vtype: REG_DWORD, bytes: v.to_le_bytes().to_vec() }
}

pub fn text(v: &str) -> RegValue {
    RegValue { vtype: REG_SZ, bytes: utf16(v) }
}

pub fn multi(v: &[String]) -> RegValue {
    let mut bytes: Vec<u8> = v.iter().flat_map(|s| utf16(s)).collect();
    bytes.extend([0, 0]);
    RegValue { vtype: REG_MULTI_SZ, bytes }
}

pub fn binary(v: &[u8]) -> RegValue {
    RegValue { vtype: REG_BINARY, bytes: v.to_vec() }
}

fn write(path: &str, name: &str, value: &RegValue) -> Result<(), String> {
    let (r, s) = split(path)?;
    let (k, _) = r.create_subkey_with_flags(s, KEY_READ | KEY_WRITE).map_err(|e| format!("{path}: {e}"))?;
    k.set_raw_value(name, value).map_err(|e| format!("{path}\\{name}: {e}"))
}

/// Grava no registro guardando antes o que havia la.
pub fn set(j: &mut Journal, path: &str, name: &str, value: &RegValue) -> Result<(), String> {
    if !exists(path) {
        // a chave mais alta que ainda nao existe
        let mut top = path;
        while let Some((parent, _)) = top.rsplit_once('\\') {
            if !parent.contains('\\') || exists(parent) {
                break;
            }
            top = parent;
        }
        j.add(Undo::Key { path: top.into() })?;
    }
    let old = read(path, name).map(old_value);
    j.add(Undo::Reg { path: path.into(), name: name.into(), old })?;
    write(path, name, value)
}

/// Apaga um valor guardando antes o que havia la.
pub fn unset(j: &mut Journal, path: &str, name: &str) -> Result<(), String> {
    let Some(v) = read(path, name) else { return Ok(()) };
    j.add(Undo::Reg { path: path.into(), name: name.into(), old: Some(old_value(v)) })?;
    restore(path, name, &None)
}

fn old_value(v: RegValue) -> Old {
    Old { kind: v.vtype as u32, hex: v.bytes.iter().map(|b| format!("{b:02x}")).collect() }
}

/// Grava sem diario (uso interno e do proprio desfazer).
pub fn set_plain(path: &str, name: &str, value: &RegValue) -> Result<(), String> {
    write(path, name, value)
}

pub fn restore(path: &str, name: &str, old: &Option<Old>) -> Result<(), String> {
    if let Some(o) = old {
        let vtype = match o.kind {
            0 => REG_NONE,
            1 => REG_SZ,
            2 => REG_EXPAND_SZ,
            3 => REG_BINARY,
            4 => REG_DWORD,
            7 => REG_MULTI_SZ,
            11 => REG_QWORD,
            k => return Err(format!("{path}\\{name}: tipo {k} nao suportado")),
        };
        let bytes = (0..o.hex.len() / 2)
            .map(|i| o.hex.get(i * 2..i * 2 + 2).and_then(|h| u8::from_str_radix(h, 16).ok()))
            .collect::<Option<Vec<u8>>>()
            .ok_or("diario danificado")?;
        return write(path, name, &RegValue { vtype, bytes });
    }
    let (r, s) = split(path)?;
    match r.open_subkey_with_flags(s, KEY_READ | KEY_WRITE).and_then(|k| k.delete_value(name)) {
        Err(e) if e.kind() != ErrorKind::NotFound => Err(format!("{path}\\{name}: {e}")),
        _ => Ok(()),
    }
}

fn has_values(k: &RegKey) -> bool {
    k.enum_values().next().is_some()
        || k.enum_keys().flatten().any(|n| k.open_subkey_with_flags(n, KEY_READ).map_or(true, |c| has_values(&c)))
}

/// Remove a chave que nos criamos, so se nao sobrou nenhum valor dentro dela.
pub fn remove_if_empty(path: &str) -> Result<(), String> {
    let (r, s) = split(path)?;
    let Ok(k) = r.open_subkey_with_flags(s, KEY_READ) else { return Ok(()) };
    if has_values(&k) {
        return Ok(());
    }
    r.delete_subkey_all(s).map_err(|e| format!("{path}: {e}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn set_and_undo_roundtrip() {
        let base = format!("HKCU\\Software\\SXTh3usTeste{}", std::process::id());
        let file = std::env::temp_dir().join(format!("sx-journal-{}.jsonl", std::process::id()));
        let _ = std::fs::remove_file(&file);
        set_plain(&base, "dw", &dword(7)).unwrap();
        set_plain(&base, "txt", &text("antes \u{e1}")).unwrap();
        set_plain(&base, "bin", &binary(&[1, 2, 255])).unwrap();
        set_plain(&base, "mul", &multi(&["a".into(), "b c".into()])).unwrap();
        let before: Vec<_> = ["dw", "txt", "bin", "mul"].iter().map(|n| read(&base, n).unwrap().bytes.to_vec()).collect();

        let mut j = Journal::create(&file).unwrap();
        let deep = format!("{base}\\nova\\funda");
        for n in ["dw", "txt", "bin", "mul", "novo"] {
            set(&mut j, &base, n, &dword(1)).unwrap();
            set(&mut j, &base, n, &dword(2)).unwrap(); // a segunda vez nao pode sobrescrever o original
        }
        set(&mut j, &deep, "x", &text("y")).unwrap();
        assert_eq!(read_u32(&base, "txt"), Some(2));
        drop(j);

        for line in std::fs::read_to_string(&file).unwrap().lines().rev() {
            match serde_json::from_str::<crate::journal::Line>(line).unwrap().undo {
                Undo::Reg { path, name, old } => restore(&path, &name, &old).unwrap(),
                Undo::Key { path } => remove_if_empty(&path).unwrap(),
                other => panic!("inesperado: {other:?}"),
            }
        }
        let after: Vec<_> = ["dw", "txt", "bin", "mul"].iter().map(|n| read(&base, n).unwrap().bytes.to_vec()).collect();
        assert_eq!(before, after);
        assert!(read(&base, "novo").is_none());
        assert!(!exists(&format!("{base}\\nova")));
        assert!(exists(&base));
        let (r, s) = split(&base).unwrap();
        r.delete_subkey_all(s).unwrap();
        std::fs::remove_file(&file).unwrap();
    }
}
