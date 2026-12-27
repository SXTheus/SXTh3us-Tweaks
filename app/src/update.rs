//! Atualizacao pelo GitHub. O aviso de versao nova vem assinado; sem a assinatura certa nada e baixado nem trocado.
//! So instala quando a pessoa clica.

use crate::system as sys;
use serde::{Deserialize, Serialize};
use std::fs;
use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;
use windows::Win32::Security::Cryptography::*;

pub const REPO: &str = "https://github.com/SXTheus/SXTh3us-Tweaks";
const ASSET: &str = "SXTh3us-Tweaks.exe";
const MAX_SIZE: u64 = 60 << 20;
/// Chave publica (ECDSA P-256) em hexadecimal, feita pelo release.ps1. Vazia = atualizacao desligada.
const KEY: &str = include_str!("../update.pub");

#[derive(Deserialize)]
struct Signed {
    data: String,
    sig: String,
}

#[derive(Deserialize, Serialize, Clone, Debug)]
pub struct Release {
    app: String,
    pub version: String,
    size: u64,
    sha256: String,
    /// novidades [portugues, ingles]
    #[serde(default)]
    notes: Vec<String>,
}

pub fn current() -> &'static str {
    env!("CARGO_PKG_VERSION")
}

/// "2.1.0" -> (2, 1, 0, true); "2.1.0-dev.3" vem antes da 2.1.0.
fn parse(v: &str) -> Option<(u32, u32, u32, bool)> {
    let (nums, pre) = v.split_once('-').map_or((v, None), |(a, b)| (a, Some(b)));
    let n: Vec<u32> = nums.split('.').map(|x| x.parse().ok()).collect::<Option<_>>()?;
    let [a, b, c] = n[..] else { return None };
    Some((a, b, c, pre.is_none()))
}

fn newer(new: &str, now: &str) -> bool {
    matches!((parse(new), parse(now)), (Some(a), Some(b)) if a > b)
}

fn unhex(s: &str) -> Option<Vec<u8>> {
    let s = s.trim();
    (0..s.len()).step_by(2).map(|i| s.get(i..i + 2).and_then(|h| u8::from_str_radix(h, 16).ok())).collect()
}

fn sha256(data: &[u8]) -> Result<[u8; 32], String> {
    let mut out = [0; 32];
    unsafe { BCryptHash(BCRYPT_SHA256_ALG_HANDLE, None, data, &mut out) }.ok().map_err(|e| e.message())?;
    Ok(out)
}

fn verify(key: &str, data: &[u8], sig: &str) -> Result<(), String> {
    let bad = || "a assinatura da atualização não confere".to_string();
    let (key, sig) = (unhex(key).ok_or_else(bad)?, unhex(sig).ok_or_else(bad)?);
    let hash = sha256(data)?;
    unsafe {
        let mut h = BCRYPT_KEY_HANDLE::default();
        BCryptImportKeyPair(BCRYPT_ECDSA_P256_ALG_HANDLE, None, BCRYPT_ECCPUBLIC_BLOB, &mut h, &key, 0).ok().map_err(|_| bad())?;
        let r = BCryptVerifySignature(h, None, &hash, &sig, BCRYPT_FLAGS(0));
        let _ = BCryptDestroyKey(h);
        r.ok().map_err(|_| bad())
    }
}

/// Confere o aviso assinado e devolve a versao, so se for mais nova que a atual.
fn read_manifest(key: &str, text: &str, now: &str) -> Result<Option<Release>, String> {
    let s: Signed = serde_json::from_str(text).map_err(|_| "aviso de versão inválido")?;
    verify(key, s.data.as_bytes(), &s.sig)?;
    let r: Release = serde_json::from_str(&s.data).map_err(|_| "aviso de versão inválido")?;
    if r.app != "sxth3us-tweaks" || parse(&r.version).is_none() || r.size == 0 || r.size > MAX_SIZE || r.sha256.len() != 64 {
        return Err("aviso de versão inválido".into());
    }
    Ok(newer(&r.version, now).then_some(r))
}

pub fn curl() -> Command {
    let mut c = Command::new(sys::system_dir().join("curl.exe"));
    // so https, inclusive nos redirecionamentos
    c.args(["--proto", "=https", "--proto-redir", "=https", "-sSL", "--connect-timeout", "10"]).creation_flags(0x0800_0000);
    c
}

pub fn check() -> Result<Option<Release>, String> {
    if KEY.trim().is_empty() {
        return Err("esta é uma versão de teste, sem atualização".into());
    }
    let out = curl()
        .args(["--max-time", "20", "--max-filesize", "65536", "-w", "\n%{http_code}", &format!("{REPO}/releases/latest/download/latest.json")])
        .output()
        .map_err(|e| e.to_string())?;
    if !out.status.success() {
        return Err("sem conexão com o GitHub".into());
    }
    let text = String::from_utf8_lossy(&out.stdout).into_owned();
    match text.rsplit_once('\n') {
        Some((body, "200")) => read_manifest(KEY, body, current()),
        // a ultima versao publicada nao tem o aviso: e de antes desta funcao
        Some((_, "404")) => Ok(None),
        Some((_, code)) => Err(format!("o GitHub respondeu {code}")),
        None => Err("resposta vazia do GitHub".into()),
    }
}

fn beside(exe: &Path, ext: &str) -> PathBuf {
    let mut s = exe.as_os_str().to_owned();
    s.push(ext);
    s.into()
}

/// O Windows deixa renomear um programa aberto: guarda o atual e poe o novo no lugar.
fn swap(exe: &Path, new: &Path) -> Result<PathBuf, String> {
    let old = beside(exe, ".old");
    let _ = fs::remove_file(&old);
    fs::rename(exe, &old).map_err(|e| e.to_string())?;
    if let Err(e) = fs::rename(new, exe) {
        let _ = fs::rename(&old, exe);
        return Err(e.to_string());
    }
    Ok(old)
}

/// Baixa, confere, troca e abre a versao nova. `step` recebe a porcentagem baixada.
pub fn install(r: &Release, step: impl Fn(u64)) -> Result<(), String> {
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let new = beside(&exe, ".new");
    fs::write(&new, b"").map_err(|_| "a pasta do programa não deixa gravar".to_string())?;
    let done = download(r, &new, step).and_then(|_| swap(&exe, &new));
    if done.is_err() {
        let _ = fs::remove_file(&new);
    }
    let old = done?;
    let back = |m: String| {
        let _ = fs::remove_file(&exe);
        let _ = fs::rename(&old, &exe);
        Err(m)
    };
    let mut child = match Command::new(&exe).spawn() {
        Ok(c) => c,
        Err(e) => return back(e.to_string()),
    };
    // se a versao nova fechar logo de cara, volta para a antiga
    for _ in 0..12 {
        std::thread::sleep(Duration::from_millis(250));
        if matches!(child.try_wait(), Ok(Some(_))) {
            return back("a versão nova não abriu, então a atual ficou".into());
        }
    }
    Ok(())
}

fn download(r: &Release, to: &Path, step: impl Fn(u64)) -> Result<(), String> {
    let url = format!("{REPO}/releases/download/v{}/{ASSET}", r.version);
    let mut child = curl()
        .args(["-f", "--max-time", "900", "--max-filesize", &MAX_SIZE.to_string(), "-o"])
        .arg(to)
        .arg(&url)
        .spawn()
        .map_err(|e| e.to_string())?;
    let status = loop {
        if let Some(s) = child.try_wait().map_err(|e| e.to_string())? {
            break s;
        }
        step((fs::metadata(to).map_or(0, |m| m.len()) * 100 / r.size).min(99));
        std::thread::sleep(Duration::from_millis(200));
    };
    if !status.success() {
        return Err("o download não terminou".into());
    }
    matches_release(r, &fs::read(to).map_err(|e| e.to_string())?)?;
    step(100);
    Ok(())
}

fn matches_release(r: &Release, file: &[u8]) -> Result<(), String> {
    if file.len() as u64 == r.size && unhex(&r.sha256).is_some_and(|h| sha256(file).is_ok_and(|s| s[..] == h[..])) {
        Ok(())
    } else {
        Err("o arquivo baixado não confere, então foi descartado".into())
    }
}

/// Depois que a versao nova abriu e ficou aberta, apaga a anterior.
pub fn cleanup() {
    std::thread::spawn(|| {
        let Ok(exe) = std::env::current_exe() else { return };
        let old = beside(&exe, ".old");
        for _ in 0..6 {
            if !old.exists() {
                return;
            }
            std::thread::sleep(Duration::from_secs(10));
            let _ = fs::remove_file(&old);
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hex(b: &[u8]) -> String {
        b.iter().map(|x| format!("{x:02x}")).collect()
    }

    /// chave descartavel so para o teste
    fn sign(data: &str) -> (String, String) {
        unsafe {
            let mut h = BCRYPT_KEY_HANDLE::default();
            BCryptGenerateKeyPair(BCRYPT_ECDSA_P256_ALG_HANDLE, &mut h, 256, 0).ok().unwrap();
            BCryptFinalizeKeyPair(h, 0).ok().unwrap();
            let (mut key, mut sig, mut n) = ([0u8; 72], [0u8; 64], 0);
            BCryptExportKey(h, None, BCRYPT_ECCPUBLIC_BLOB, Some(&mut key), &mut n, 0).ok().unwrap();
            BCryptSignHash(h, None, &sha256(data.as_bytes()).unwrap(), Some(&mut sig), &mut n, BCRYPT_FLAGS(0)).ok().unwrap();
            let _ = BCryptDestroyKey(h);
            (hex(&key), hex(&sig))
        }
    }

    fn manifest(version: &str, file: &[u8]) -> String {
        serde_json::json!({ "app": "sxth3us-tweaks", "version": version, "size": file.len(), "sha256": hex(&sha256(file).unwrap()), "notes": ["a", "b"] }).to_string()
    }

    #[test]
    fn launcher_uses_the_same_key() {
        assert!(!KEY.trim().is_empty());
        assert!(include_str!("../../SXTh3us-Tweaks.ps1").contains(&format!("$key = '{}'", KEY.trim())));
    }

    #[test]
    fn versions() {
        assert!(newer("2.0.0", "2.0.0-dev.3") && newer("2.0.1", "2.0.0") && newer("2.10.0", "2.9.9"));
        assert!(!newer("2.0.0", "2.0.0") && !newer("1.9.0", "2.0.0") && !newer("2.0.0-dev.4", "2.0.0") && !newer("x", "2.0.0") && !newer("3.0", "2.0.0"));
    }

    #[test]
    fn only_signed_and_newer() {
        let data = manifest("2.1.0", b"novo");
        let (key, sig) = sign(&data);
        let text = |d: &str, s: &str| serde_json::json!({ "data": d, "sig": s }).to_string();
        let r = read_manifest(&key, &text(&data, &sig), "2.0.0").unwrap().unwrap();
        assert!(matches_release(&r, b"novo").is_ok() && matches_release(&r, b"nov0").is_err() && matches_release(&r, b"novo+").is_err());
        assert!(read_manifest(&key, &text(&data, &sig), "2.1.0").unwrap().is_none());
        // dado mexido, assinatura mexida, outra chave, sem chave
        assert!(read_manifest(&key, &text(&data.replace("2.1.0", "2.2.0"), &sig), "2.0.0").is_err());
        assert!(read_manifest(&key, &text(&data, &sig.replace(&sig[..2], "zz")), "2.0.0").is_err());
        assert!(read_manifest(&sign("x").0, &text(&data, &sig), "2.0.0").is_err());
        assert!(read_manifest("", &text(&data, &sig), "2.0.0").is_err());
    }

    /// Confere o que o release.ps1 gerou: SX_DIST = pasta com latest.json e exe, SX_PUB = chave publica.
    #[test]
    #[ignore]
    fn release_script_output() {
        let dir = PathBuf::from(std::env::var("SX_DIST").unwrap());
        let key = fs::read_to_string(std::env::var("SX_PUB").unwrap()).unwrap();
        let text = fs::read_to_string(dir.join("latest.json")).unwrap();
        let r = read_manifest(&key, &text, "1.0.0").unwrap().unwrap();
        matches_release(&r, &fs::read(dir.join(ASSET)).unwrap()).unwrap();
        println!("OK {} {:?}", r.version, r.notes);
    }

    #[test]
    fn swaps_a_running_program() {
        let dir = std::env::temp_dir().join(format!("sx-swap-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let (exe, new) = (dir.join("a.exe"), dir.join("a.exe.new"));
        fs::copy(sys::system_dir().join("ping.exe"), &exe).unwrap();
        fs::write(&new, b"novo").unwrap();
        let mut run = Command::new(&exe).args(["-n", "20", "127.0.0.1"]).creation_flags(0x0800_0000).spawn().unwrap();
        let old = swap(&exe, &new);
        let ok = fs::read(&exe).unwrap() == b"novo" && old.as_ref().is_ok_and(|o| o.exists()) && !new.exists();
        // sem arquivo novo, o atual fica no lugar
        let kept = swap(&exe, &new).is_err() && fs::read(&exe).unwrap() == b"novo";
        let _ = run.kill();
        let _ = run.wait();
        let _ = fs::remove_dir_all(&dir);
        assert!(ok, "{old:?}");
        assert!(kept);
    }
}
