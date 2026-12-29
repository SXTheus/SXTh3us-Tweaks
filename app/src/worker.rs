//! Parte que roda como administrador: o mesmo .exe chamado com --worker.
//! O andamento sai em <Program Files>\SXTh3us\log\<run>.jsonl, que a janela acompanha.

use crate::journal::{Journal, Line};
use crate::tweaks::{Engine, State};
use crate::{apps, care, clean, dns, health, programs, reg, startup, system as sys};
use serde_json::{json, Value};
use std::fs::{self, File};
use std::io::Write;
use std::path::{Path, PathBuf};

pub const OPS: [&str; 10] = ["apply", "undo", "clean", "install", "remove", "fix", "tool", "startup", "sweep", "care"];

fn undo_files() -> Vec<PathBuf> {
    let Ok(dir) = sys::data_dir() else { return vec![] };
    let mut v: Vec<PathBuf> = fs::read_dir(dir.join("undo"))
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|x| x == "jsonl"))
        .collect();
    v.sort();
    v
}

/// A ultima linha pode estar cortada se o PC desligou no meio: nesse caso a mudanca nem aconteceu.
fn read_lines(f: &Path) -> Vec<Line> {
    fs::read_to_string(f).unwrap_or_default().lines().filter_map(|l| serde_json::from_str(l).ok()).collect()
}

/// O que da para desfazer: (ajuste, quando foi aplicado em ms), do mais novo para o mais antigo.
pub fn undoable() -> Vec<(String, u64)> {
    let mut out: Vec<(String, u64)> = vec![];
    for f in undo_files().iter().rev() {
        let when = f.file_stem().and_then(|s| s.to_str()).and_then(|s| s.parse().ok()).unwrap_or(0);
        for l in read_lines(f) {
            if !out.iter().any(|o| o.0 == l.id) {
                out.push((l.id, when));
            }
        }
    }
    out
}

pub fn log_path(run: &str) -> Result<PathBuf, String> {
    Ok(sys::data_dir()?.join("log").join(format!("{run}.jsonl")))
}

struct Log(File);
impl Log {
    fn send(&mut self, v: Value) {
        let _ = self.0.write_all(format!("{v}\n").as_bytes());
    }
}

#[derive(Default)]
struct End {
    reboot: bool,
    explorer: bool,
}

/// --worker <operacao> <run> <sid> <ponto de restauracao 0|1> <ids separados por virgula, ou ->
pub fn main(args: &[String]) -> i32 {
    match start(args) {
        Ok(()) => 0,
        Err(_) => 2,
    }
}

fn start(args: &[String]) -> Result<(), String> {
    let [op, run, sid, restore, ids] = args else { return Err("argumentos".into()) };
    let run_ok = !run.is_empty() && run.len() < 20 && run.bytes().all(|b| b.is_ascii_digit());
    let sid_ok = sid.starts_with("S-1-") && sid.bytes().all(|b| b.is_ascii_digit() || b == b'-' || b == b'S');
    if !OPS.contains(&op.as_str()) || !run_ok || !sid_ok || !reg::exists(&format!("HKU\\{sid}\\Software")) {
        return Err("argumentos".into());
    }
    let dir = sys::data_dir()?;
    for d in ["undo", "log"] {
        fs::create_dir_all(dir.join(d)).map_err(|e| e.to_string())?;
    }
    let mut log = Log(File::options().create_new(true).append(true).open(log_path(run)?).map_err(|e| e.to_string())?);
    let ids: Vec<&str> = ids.split(',').filter(|i| *i != "-").collect();
    let journal = dir.join("undo").join(format!("{run}.jsonl"));
    let end = match op.as_str() {
        "apply" => apply(&Engine::new(sid.clone()), &mut log, &journal, restore == "1", ids),
        "undo" => undo(&Engine::new(sid.clone()), &mut log, &ids),
        "clean" => clean_all(&mut log, &ids),
        "install" => install(&mut log, &ids, sid),
        "remove" => remove(&mut log, &journal, &ids, sid),
        "startup" => switch_startup(&mut log, &ids),
        "sweep" => sweep(&mut log, &ids),
        "fix" => fix(&mut log, &journal, &ids),
        "care" => maintain(&mut log),
        _ => tools(&mut log, &journal, &ids),
    };
    match end {
        Ok(e) => log.send(json!({ "end": true, "reboot": e.reboot, "explorer": e.explorer })),
        Err(e) => log.send(json!({ "end": true, "error": e, "reboot": false, "explorer": false })),
    }
    Ok(())
}

fn failed(id: &str, msg: String) -> Value {
    json!({ "id": id, "st": "error", "msg": msg })
}

/// A compressao de memoria precisa do SysMain ligado, entao vai antes; otimizar o disco vai por ultimo.
fn rank(id: &str) -> u8 {
    match id {
        "MemCompression" => 0,
        "OptimizeDrive" => 2,
        _ => 1,
    }
}

fn open_journal(file: &Path) -> Result<Journal, String> {
    Journal::create(file).map_err(|e| e.to_string())
}

fn close_journal(j: Journal, file: &Path) {
    let empty = j.is_empty();
    drop(j);
    if empty {
        let _ = fs::remove_file(file);
    }
}

/// "Ads" liga o ajuste; "-Ads" desliga: desfaz o que nos fizemos ou, se nao fomos nos, volta ao
/// padrao do Windows (no diario fica "offAds", para dar para voltar atras). Assim uma revisao so pede administrador uma vez.
fn apply(e: &Engine, log: &mut Log, file: &Path, restore: bool, mut ids: Vec<&str>) -> Result<End, String> {
    let back: Vec<&str> = ids.iter().filter_map(|i| i.strip_prefix('-')).collect();
    ids.retain(|i| e.def(i).is_some());
    ids.sort_by_key(|i| rank(i));
    if restore {
        log.send(json!({ "now": "restore" }));
        match restore_point() {
            Ok(()) => log.send(json!({ "id": "restore", "st": "ok" })),
            Err(m) => log.send(failed("restore", m)),
        }
    }
    let ours = undoable();
    let (mine, mut others): (Vec<&str>, Vec<&str>) = back.into_iter().partition(|b| ours.iter().any(|o| o.0 == *b));
    // undo sem ids desfaria tudo
    let mut end = if mine.is_empty() { End::default() } else { undo(e, log, &mine)? };
    let mut j = open_journal(file)?;
    others.sort_by_key(|i| *i != "SysMain"); // a compressao de memoria depende dele
    for id in others {
        log.send(json!({ "now": id }));
        if e.state(id) != State::On {
            log.send(json!({ "id": id, "st": "already" }));
            continue;
        }
        j.id = format!("off{id}");
        log.send(match e.reset(id, &mut j) {
            Ok(()) => {
                let reboot = e.def(id).is_some_and(|d| d.reboot);
                end.reboot |= reboot;
                end.explorer |= e.def(id).is_some_and(|d| d.explorer);
                json!({ "id": id, "st": "off", "reboot": reboot })
            }
            Err(m) => failed(id, m),
        });
    }
    for id in ids {
        log.send(json!({ "now": id }));
        let line = match e.state(id) {
            State::On => json!({ "id": id, "st": "already" }),
            State::Na => json!({ "id": id, "st": "na" }),
            _ => {
                j.id = id.into();
                match e.apply(id, &mut j) {
                    Ok(done) => {
                        end.reboot |= done.reboot;
                        end.explorer |= e.def(id).is_some_and(|d| d.explorer);
                        let partial = done.kept > 0 || (!done.reboot && e.state(id) == State::Off);
                        json!({ "id": id, "st": if partial { "partial" } else { "ok" }, "reboot": done.reboot })
                    }
                    Err(m) => failed(id, m),
                }
            }
        };
        log.send(line);
    }
    close_journal(j, file);
    Ok(end)
}

/// Sem ids, desfaz tudo; com ids, so aqueles ajustes. Sempre do mais novo para o mais antigo.
fn undo(e: &Engine, log: &mut Log, ids: &[&str]) -> Result<End, String> {
    let mut end = End::default();
    let mut errors: Vec<(String, String)> = vec![];
    let mut touched: Vec<String> = vec![];
    for f in undo_files().iter().rev() {
        let lines = read_lines(f);
        let mut keep = vec![];
        for l in lines.iter().rev() {
            if !ids.is_empty() && !ids.contains(&l.id.as_str()) {
                keep.push(l);
                continue;
            }
            if !touched.contains(&l.id) {
                log.send(json!({ "now": l.id }));
                touched.push(l.id.clone());
            }
            if let Err(m) = e.undo(&l.undo) {
                // o que falhou continua no diario, para tentar de novo
                keep.push(l);
                errors.push((l.id.clone(), m));
            }
            let id = l.id.strip_prefix("off").unwrap_or(&l.id);
            end.reboot |= e.def(id).is_some_and(|d| d.reboot);
            end.explorer |= e.def(id).is_some_and(|d| d.explorer);
        }
        if keep.len() == lines.len() {
            continue;
        }
        keep.reverse();
        let left: String = keep.iter().filter_map(|l| serde_json::to_string(l).ok()).map(|l| l + "\n").collect();
        if left.is_empty() {
            fs::rename(f, f.with_extension("done")).map_err(|e| e.to_string())?;
        } else {
            // troca de uma vez so, para nunca ficar um diario pela metade
            let tmp = f.with_extension("tmp");
            fs::write(&tmp, left).and_then(|_| fs::rename(&tmp, f)).map_err(|e| e.to_string())?;
        }
    }
    for id in &touched {
        match errors.iter().find(|x| x.0 == *id) {
            Some((_, m)) => log.send(failed(id, m.clone())),
            None => log.send(json!({ "id": id, "st": "undone" })),
        }
    }
    e.refresh_after_undo();
    Ok(end)
}

fn clean_all(log: &mut Log, ids: &[&str]) -> Result<End, String> {
    for id in ids.iter().filter(|i| clean::ADMIN_IDS.contains(i)) {
        log.send(json!({ "now": id }));
        match clean::clean_admin(id) {
            Ok(freed) => log.send(json!({ "id": id, "st": "ok", "freed": freed })),
            Err(m) => log.send(failed(id, m)),
        }
    }
    Ok(End::default())
}

fn install(log: &mut Log, ids: &[&str], sid: &str) -> Result<End, String> {
    let winget = if apps::needs_winget(ids) { apps::winget()? } else { String::new() };
    let lang = reg::read_text(&format!("HKU\\{sid}\\Control Panel\\International"), "LocaleName").unwrap_or_default();
    let mut end = End::default();
    for id in ids {
        log.send(json!({ "now": id }));
        match apps::install(id, &winget, lang.starts_with("pt")) {
            Ok((already, reboot)) => {
                end.reboot |= reboot;
                log.send(json!({ "id": id, "st": if already { "already" } else { "ok" }, "reboot": reboot }));
            }
            Err(m) => log.send(failed(id, m)),
        }
    }
    Ok(end)
}

fn remove(log: &mut Log, file: &Path, ids: &[&str], sid: &str) -> Result<End, String> {
    let mut j = open_journal(file)?;
    let (mut end, mut gone) = (End { reboot: false, explorer: ids.contains(&"OneDrive") }, vec![]);
    for id in ids {
        log.send(json!({ "now": id }));
        j.id = (*id).into();
        if programs::is_program(id) {
            let (line, reboot) = uninstall(id, true, &mut gone);
            end.reboot |= reboot;
            log.send(line);
            continue;
        }
        match apps::remove(id, sid, &mut j) {
            Ok(()) => log.send(json!({ "id": id, "st": "ok" })),
            Err(m) => log.send(failed(id, m)),
        }
    }
    close_journal(j, file);
    programs::write_gone(&gone)?;
    Ok(end)
}

/// Desinstala e devolve a linha do andamento e se precisa reiniciar. A janela usa a mesma funcao.
pub fn uninstall(id: &str, admin: bool, gone: &mut Vec<programs::Gone>) -> (Value, bool) {
    match programs::uninstall(id, admin, gone) {
        Ok(o) => (json!({ "id": id, "st": if o == programs::Out::Opened { "opened" } else { "ok" } }), o == programs::Out::Reboot),
        Err(m) => (failed(id, m), false),
    }
}

/// Pastas que sobraram dos programas que este mesmo worker desinstalou, para a Lixeira.
fn sweep(log: &mut Log, ids: &[&str]) -> Result<End, String> {
    let list = programs::leftovers(&programs::read_gone());
    for id in ids {
        log.send(json!({ "now": id }));
        log.send(match list.iter().find(|l| l.id == *id && l.admin).map(|l| programs::recycle(&l.path)) {
            Some(Ok(())) => json!({ "id": id, "st": "ok" }),
            Some(Err(m)) => failed(id, m),
            None => failed(id, "esta pasta não está mais na lista".into()),
        });
    }
    Ok(End::default())
}

/// "B..." liga; "-B..." desliga.
fn switch_startup(log: &mut Log, ids: &[&str]) -> Result<End, String> {
    for raw in ids {
        let (id, on) = raw.strip_prefix('-').map_or((*raw, true), |i| (i, false));
        log.send(json!({ "now": id }));
        log.send(match startup::set(id, on, true) {
            Ok(()) => json!({ "id": id, "st": "ok" }),
            Err(m) => failed(id, m),
        });
    }
    Ok(End::default())
}


fn fix(log: &mut Log, file: &Path, ids: &[&str]) -> Result<End, String> {
    let mut j = open_journal(file)?;
    let mut end = End::default();
    for id in ids {
        log.send(json!({ "now": id }));
        j.id = format!("fix{id}");
        match health::fix(id, &mut j) {
            Ok(reboot) => {
                end.reboot |= reboot;
                log.send(json!({ "id": id, "st": "ok", "reboot": reboot }));
            }
            Err(m) => log.send(failed(id, m)),
        }
    }
    close_journal(j, file);
    Ok(end)
}

/// Manutencao completa, sempre com todas as etapas e na mesma ordem. Uma que falha nao impede as outras.
fn maintain(log: &mut Log) -> Result<End, String> {
    let _awake = sys::keep_awake();
    let (mut end, mut core) = (End::default(), 0);
    for id in care::STEPS {
        log.send(json!({ "now": id }));
        match care::run(id, &mut |pct| log.send(json!({ "pct": pct }))) {
            Ok((found, reboot)) => {
                end.reboot |= reboot;
                core += i32::from(id == "CareImage" || id == "CareFiles");
                log.send(json!({ "id": id, "st": "ok", "found": found }));
            }
            Err(m) => log.send(failed(id, m)),
        }
    }
    // so conta como feita se os arquivos do Windows foram mesmo conferidos
    if core == 2 {
        care::remember(crate::now_ms())?;
    }
    Ok(end)
}

fn tools(log: &mut Log, file: &Path, ids: &[&str]) -> Result<End, String> {
    let mut j = open_journal(file)?;
    for id in ids {
        log.send(json!({ "now": id }));
        let r = match *id {
            "RestorePoint" => restore_point(),
            // fora do Historico de proposito: religar com uma senha ja criada daria erro a cada entrada
            "AutoLogonOff" => reg::set_plain(WINLOGON, "AutoAdminLogon", &reg::text("0")),
            _ => {
                j.id = "Dns".into();
                dns::apply(id, &mut j)
            }
        };
        match r {
            Ok(()) => log.send(json!({ "id": id, "st": "ok" })),
            Err(m) => log.send(failed(id, m)),
        }
    }
    close_journal(j, file);
    Ok(End::default())
}

const WINLOGON: &str = r"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon";

/// O PC entra sozinho, sem pedir senha.
pub fn auto_logon() -> bool {
    reg::read_text(WINLOGON, "AutoAdminLogon").is_some_and(|v| v == "1")
}

fn restore_point() -> Result<(), String> {
    const KEY: &str = r"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore";
    const NAME: &str = "SystemRestorePointCreationFrequency";
    // sem isso o Windows ignora o pedido se ja houve um ponto nas ultimas 24 horas
    let old = reg::read(KEY, NAME);
    reg::set_plain(KEY, NAME, &reg::dword(0))?;
    let r = sys::powershell(
        "Enable-ComputerRestore -Drive ($env:SystemDrive + '\\'); Checkpoint-Computer -Description 'SXTh3us Tweaks' -RestorePointType MODIFY_SETTINGS",
        "",
    );
    match old {
        Some(v) => reg::set_plain(KEY, NAME, &v)?,
        None => reg::restore(KEY, NAME, &None)?,
    }
    r.map(drop)
}
