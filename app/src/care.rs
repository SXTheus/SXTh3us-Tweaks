//! Manutencao do Windows: ver se vale a pena rodar (so leitura, sem administrador) e rodar tudo em ordem (no worker).
//! Os textos ficam na interface; aqui sai so o que foi visto.

use crate::{hardware, system as sys};
use regex_lite::Regex;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::fs::{self, File};
use std::io::{Read, Seek, SeekFrom};
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::{Command, Stdio};

/// A ordem importa: o SFC conserta com a copia que o DISM acabou de conferir.
pub const STEPS: [&str; 5] = ["CareImage", "CareFiles", "CareDisk", "CareDrive", "CareDns"];

const DAY: u64 = 86_400_000;

// ------------------------------------------------------------ vale a pena?

#[derive(Serialize, Deserialize, Default)]
struct Last {
    at: u64,
}

#[derive(Serialize)]
pub struct Care {
    /// ultima manutencao completa feita pelo app (ms)
    last: Option<u64>,
    /// motivos para rodar agora: (id, quantidade)
    signs: Vec<(&'static str, u64)>,
    /// passou da hora, mesmo sem sinal de problema
    due: bool,
    /// o Windows quer reiniciar antes
    pending: bool,
}

fn last_file() -> Result<PathBuf, String> {
    Ok(sys::data_dir()?.join("care.json"))
}

fn last() -> Option<u64> {
    let text = fs::read_to_string(last_file().ok()?).ok()?;
    serde_json::from_str::<Last>(&text).ok().map(|l| l.at).filter(|a| *a > 0)
}

/// Guarda quando a manutencao terminou. So o worker escreve aqui.
pub fn remember(now: u64) -> Result<(), String> {
    let text = serde_json::to_string(&Last { at: now }).map_err(|e| e.to_string())?;
    fs::write(last_file()?, text).map_err(|e| e.to_string())
}

/// O minimo de vezes para cada sinal contar: um desligamento na tomada ou uma atualizacao que falhou e tentou de novo e normal.
const SIGNS: [(&str, &str, u64); 6] = [
    ("disk", "Disk", 1),
    ("volume", "Volume", 1),
    ("ntfs", "Ntfs", 1),
    ("bsod", "Bsod", 1),
    ("power", "Power", 2),
    ("update", "Update", 3),
];

fn signs(v: &Value) -> Vec<(&'static str, u64)> {
    SIGNS.iter().filter_map(|(key, id, min)| v[*key].as_u64().filter(|n| n >= min).map(|n| (*id, n))).collect()
}

fn is_due(last: Option<u64>, installed: u64, now: u64) -> bool {
    now.saturating_sub(last.unwrap_or(installed)) > 90 * DAY
}

pub fn check(now: u64) -> Result<Care, String> {
    let last = last();
    // o que veio antes da ultima manutencao ja foi tratado
    let since = last.unwrap_or(0).max(now.saturating_sub(30 * DAY));
    let script = "$since = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$env:SX_ARG).LocalDateTime; \
        function Measure-Event($id, $from) { @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = $id; ProviderName = $from; StartTime = $since } -ErrorAction SilentlyContinue).Count }; \
        $vol = Get-Volume -DriveLetter $env:SystemDrive[0] -ErrorAction SilentlyContinue; \
        ConvertTo-Json -Compress @{ \
            disk = @(Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { [string]$_.HealthStatus -in 'Warning', 'Unhealthy' }).Count; \
            volume = [int]($null -ne $vol -and [string]$vol.HealthStatus -in 'Warning', 'Unhealthy'); \
            ntfs = Measure-Event 55 'Microsoft-Windows-Ntfs'; \
            bsod = Measure-Event 1001 'Microsoft-Windows-WER-SystemErrorReporting'; \
            power = Measure-Event 41 'Microsoft-Windows-Kernel-Power'; \
            update = Measure-Event 20 'Microsoft-Windows-WindowsUpdateClient' }";
    let v: Value = serde_json::from_str(&sys::powershell(script, &since.to_string())?).map_err(|e| e.to_string())?;
    let installed = u64::from(crate::reg::read_u32(r"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "InstallDate").unwrap_or(0)) * 1000;
    Ok(Care { last, signs: signs(&v), due: is_due(last, installed, now), pending: crate::health::reboot_pending() })
}

// ------------------------------------------------------------ rodar

/// O que uma etapa encontrou.
#[derive(Serialize, Clone, Copy, PartialEq, Debug)]
#[serde(rename_all = "lowercase")]
pub enum Found {
    /// nada de errado
    Clean,
    /// tinha defeito e foi consertado
    Fixed,
    /// ficou defeito que nao deu para consertar
    Left,
    /// o Windows termina de consertar ao reiniciar
    Restart,
    /// so o instalador do OneDrive, que muita gente apaga de proposito, foi reposto
    OneDrive,
    /// feito, sem nada para relatar
    Done,
    /// nao serve para este PC
    Na,
}

/// A ultima porcentagem escrita no texto. O SFC escreve em UTF-16, entao os zeros saem antes.
fn last_percent(re: &Regex, text: &str) -> Option<u8> {
    re.captures_iter(text).last()?.get(1)?.as_str().parse().ok().filter(|p| *p <= 100)
}

/// Roda um programa do System32 lendo a porcentagem enquanto ele trabalha. Devolve o codigo de saida.
fn run_live(exe: &str, args: &[&str], step: &mut dyn FnMut(u8)) -> Result<i32, String> {
    let re = Regex::new(r"(\d{1,3})(?:[.,]\d+)?\s?%").map_err(|e| e.to_string())?;
    let mut child = Command::new(sys::system_dir().join(exe))
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .creation_flags(0x0800_0000)
        .spawn()
        .map_err(|e| format!("{exe}: {e}"))?;
    let mut out = child.stdout.take().ok_or("sem saída")?;
    let (mut buf, mut tail, mut shown) = ([0u8; 4096], String::new(), 0);
    while let Ok(n) = out.read(&mut buf) {
        if n == 0 {
            break;
        }
        tail.extend(buf[..n].iter().filter(|b| b.is_ascii() && **b != 0).map(|b| *b as char));
        // so linhas completas: o chkdsk mostra a etapa antes do total, e a linha pode vir pela metade
        let Some(end) = tail.rfind(['\r', '\n']) else { continue };
        if let Some(p) = last_percent(&re, &tail[..end]).filter(|p| *p > shown) {
            shown = p;
            step(p);
        }
        tail.drain(..end);
    }
    child.wait().map(|s| s.code().unwrap_or(-1)).map_err(|e| e.to_string())
}

/// Registro do Windows onde o DISM e o SFC contam o que acharam. O texto e sempre em ingles, diferente da tela.
struct Cbs {
    file: PathBuf,
    from: u64,
}

impl Cbs {
    fn now() -> Cbs {
        let windows = sys::system_dir().parent().map(PathBuf::from).unwrap_or_default();
        let file = windows.join(r"Logs\CBS\CBS.log");
        let from = fs::metadata(&file).map_or(0, |m| m.len());
        Cbs { file, from }
    }

    fn since(&self) -> String {
        let read = || -> std::io::Result<Vec<u8>> {
            let mut f = File::open(&self.file)?;
            // ficou menor: o Windows comecou um arquivo novo no meio
            let from = if f.metadata()?.len() < self.from { 0 } else { self.from };
            f.seek(SeekFrom::Start(from))?;
            let mut out = vec![];
            f.take(64 << 20).read_to_end(&mut out)?;
            Ok(out)
        };
        read().map(|b| String::from_utf8_lossy(&b).into_owned()).unwrap_or_default()
    }
}

fn number_after(text: &str, label: &str) -> u32 {
    let last = text.lines().rev().find_map(|l| l.split_once(label));
    last.and_then(|(_, n)| n.trim().split(|c: char| !c.is_ascii_digit()).next()?.parse().ok()).unwrap_or(0)
}

fn image_found(log: &str) -> Found {
    let (bad, fixed) = (number_after(log, "Total Detected Corruption:"), number_after(log, "Total Repaired Corruption:"));
    if bad == 0 {
        Found::Clean
    } else if fixed >= bad {
        Found::Fixed
    } else {
        Found::Left
    }
}

fn files_found(log: &str) -> Found {
    let has = |words: &[&str]| log.lines().any(|l| l.contains("[SR]") && words.iter().any(|w| l.contains(w)));
    if has(&["Cannot repair member file", "Could not reproject corrupted file"]) {
        return Found::Left;
    }
    let mut fixed = log.lines().filter(|l| l.contains("[SR]") && ["Repairing file", "Repaired file", "Repairing corrupted file"].iter().any(|w| l.contains(w))).peekable();
    if fixed.peek().is_none() {
        Found::Clean
    } else if fixed.all(|l| l.contains(r"\OneDriveSetup.exe")) {
        Found::OneDrive
    } else {
        Found::Fixed
    }
}

/// Faz uma etapa. `step` recebe a porcentagem dela.
pub fn run(id: &str, step: &mut dyn FnMut(u8)) -> Result<(Found, bool), String> {
    let drive: String = sys::system_dir().to_string_lossy().chars().take(2).collect();
    let fail = |exe: &str, code: i32| Err(format!("{exe}: código {code}"));
    match id {
        "CareImage" => {
            let cbs = Cbs::now();
            // 3010 = consertou e precisa reiniciar
            match run_live("dism.exe", &["/Online", "/Cleanup-Image", "/RestoreHealth"], step)? {
                code @ (0 | 3010) => Ok((image_found(&cbs.since()), code == 3010)),
                code => fail("dism.exe", code),
            }
        }
        "CareFiles" => {
            let cbs = Cbs::now();
            let code = run_live("sfc.exe", &["/scannow"], step)?;
            let found = files_found(&cbs.since());
            // com defeito que nao consertou, o SFC tambem pode sair com erro
            if code == 0 || found == Found::Left { Ok((found, false)) } else { fail("sfc.exe", code) }
        }
        "CareDisk" => match run_live("chkdsk.exe", &[&drive, "/scan"], step)? {
            0 | 2 => Ok((Found::Clean, false)),
            1 => Ok((Found::Fixed, false)),
            code => {
                // 3 tambem pode ser "nao consegui olhar": so marca se o Windows confirma o defeito
                if !volume_bad(&drive) {
                    return fail("chkdsk.exe", code);
                }
                // o disco do Windows nao da para consertar em uso: fica para o inicio do Windows, como no chkdsk /f
                sys::run("fsutil.exe", &["dirty", "set", &drive])?;
                Ok((Found::Restart, true))
            }
        },
        "CareDrive" => {
            // no HD isto e a desfragmentacao, que leva horas e o Windows ja faz sozinho
            if matches!(hardware::disk(), hardware::Disk::Hdd) {
                return Ok((Found::Na, false));
            }
            match run_live("defrag.exe", &[&drive, "/O", "/U"], step)? {
                0 => Ok((Found::Done, false)),
                code => fail("defrag.exe", code),
            }
        }
        "CareDns" => sys::run("ipconfig.exe", &["/flushdns"]).map(|_| (Found::Done, false)),
        _ => Err("etapa desconhecida".into()),
    }
}

fn volume_bad(drive: &str) -> bool {
    sys::powershell("[string](Get-Volume -DriveLetter $env:SX_ARG[0]).HealthStatus", drive).is_ok_and(|s| s == "Warning" || s == "Unhealthy")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn porcentagem() {
        let re = Regex::new(r"(\d{1,3})(?:[.,]\d+)?\s?%").unwrap();
        assert_eq!(last_percent(&re, "[=====   20.0%   ]\r[=====   62,3%   ]"), Some(62));
        assert_eq!(last_percent(&re, "Verification 7% complete.\rVerification 100% complete."), Some(100));
        assert_eq!(last_percent(&re, "Estagio: 1%; Total: 48 %; ETA:"), Some(48));
        assert_eq!(last_percent(&re, "nada ainda 12"), None);
        assert_eq!(last_percent(&re, "999%"), None);
    }

    #[test]
    fn registro_do_windows() {
        let log = |a: u8, b: u8| format!("x\nCBS    Total Detected Corruption:\t{a}\nCBS    Total Repaired Corruption:\t{b}\n");
        assert_eq!(image_found(""), Found::Clean);
        assert_eq!(image_found(&log(0, 0)), Found::Clean);
        assert_eq!(image_found(&log(2, 2)), Found::Fixed);
        assert_eq!(image_found(&log(2, 1)), Found::Left);
        assert_eq!(files_found("CSI [SR] Verify complete\nCSI [SR] Repairing 0 components"), Found::Clean);
        assert_eq!(files_found("CSI [SR] Repairing corrupted file \\??\\C:\\x"), Found::Fixed);
        // como o Windows 11 escreve de verdade
        let one = r"CSI 00000279 [SR] Repairing file \??\C:\WINDOWS\System32\\OneDriveSetup.exe from store";
        let other = r"CSI 000003b9 [SR] Repairing file \??\C:\WINDOWS\System32\\notepad.exe from store";
        assert_eq!(files_found(one), Found::OneDrive);
        assert_eq!(files_found(&format!("{one}\n{other}\nCSI [SR] Repairing 2 components")), Found::Fixed);
        assert_eq!(files_found("CSI [SR] Repaired file a\nCSI [SR] Cannot repair member file b"), Found::Left);
        // a frase fora de uma linha do SFC nao conta
        assert_eq!(files_found("CBS Cannot repair member file"), Found::Clean);
    }

    #[test]
    fn quando_vale_a_pena() {
        let v = |t: &str| signs(&serde_json::from_str(t).unwrap());
        assert!(v(r#"{"disk":0,"volume":0,"ntfs":0,"bsod":0,"power":1,"update":2}"#).is_empty());
        assert_eq!(v(r#"{"ntfs":1,"power":2,"update":3}"#), [("Ntfs", 1), ("Power", 2), ("Update", 3)]);
        let now = 400 * DAY;
        assert!(is_due(None, 0, now) && !is_due(None, now - 10 * DAY, now));
        assert!(is_due(Some(now - 91 * DAY), 0, now) && !is_due(Some(now - 89 * DAY), 0, now));
    }

    /// So leitura: cargo test manutencao -- --ignored --nocapture
    #[test]
    #[ignore]
    fn manutencao() {
        let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_millis() as u64;
        println!("MANUTENCAO {}", serde_json::to_string(&check(now).unwrap()).unwrap());
    }

    /// So leitura, sem administrador: le a porcentagem de um programa de verdade enquanto ele roda.
    #[test]
    fn le_enquanto_roda() {
        let mut seen = vec![];
        let code = run_live("cmd.exe", &["/c", "echo 5% & echo 40.5% & echo 100%"], &mut |p| seen.push(p)).unwrap();
        assert_eq!(code, 0);
        assert_eq!(seen.last(), Some(&100));
    }
}
