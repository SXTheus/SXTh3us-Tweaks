//! O que abre junto com o Windows. Ligar e desligar usa a mesma marca do Gerenciador de Tarefas: nada e apagado.

use crate::icons::{self, short_id, split_command};
use crate::{reg, system as sys};
use serde::Serialize;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};
use windows::Win32::UI::Shell::{FOLDERID_CommonStartup, FOLDERID_Startup};

const APPROVED: &str = r"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved";
const STORE: &str = r"HKCU\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData";

enum Place {
    /// marca de ligado ou desligado de uma entrada do registro ou de um atalho
    Mark { key: String, name: String },
    Store { key: String },
    Task { path: String },
}

#[derive(Serialize)]
pub struct Item {
    pub id: String,
    name: String,
    on: bool,
    /// precisa de administrador para mudar
    pub admin: bool,
    /// run, folder, store ou task
    from: &'static str,
    /// o programa nao esta mais no PC
    gone: bool,
    #[serde(skip)]
    icon: String,
    #[serde(skip)]
    place: Place,
}

/// O primeiro byte par quer dizer ligado; sem marca, tambem esta ligado.
fn marked_on(key: &str, name: &str) -> bool {
    reg::read(key, name).is_none_or(|v| v.bytes.first().is_none_or(|b| b % 2 == 0))
}

fn mark(on: bool) -> Vec<u8> {
    let mut v = vec![if on { 2 } else { 3 }, 0, 0, 0];
    // desligado leva a hora, no formato do Windows (100 ns desde 1601)
    let ticks = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_nanos() as u64 / 100 + 116_444_736_000_000_000);
    v.extend(if on { 0 } else { ticks }.to_le_bytes());
    v
}

/// Nome legivel: alguns programas gravam codigos no nome.
fn nice(name: &str) -> String {
    let n = name.strip_prefix("electron.app.").unwrap_or(name);
    n.split_once("AutoLaunch_").map_or(n, |x| x.0).trim().to_string()
}

fn missing(exe: &Path) -> bool {
    exe.is_absolute() && !exe.exists()
}

fn from_registry(out: &mut Vec<Item>) {
    for (run, approved, admin) in [
        (r"HKCU\Software\Microsoft\Windows\CurrentVersion\Run", format!(r"HKCU\{APPROVED}\Run"), false),
        (r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run", format!(r"HKLM\{APPROVED}\Run"), true),
        (r"HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run", format!(r"HKLM\{APPROVED}\Run32"), true),
    ] {
        for name in reg::value_names(run).into_iter().filter(|n| !n.is_empty()) {
            let Some((exe, _)) = reg::read_text(run, &name).and_then(|c| split_command(&c)) else { continue };
            out.push(Item {
                id: short_id('B', &format!("{run}|{name}")),
                name: nice(&name),
                on: marked_on(&approved, &name),
                admin,
                from: "run",
                gone: missing(&exe),
                icon: exe.to_string_lossy().into_owned(),
                place: Place::Mark { key: approved.clone(), name },
            });
        }
    }
}

fn from_folders(out: &mut Vec<Item>) {
    for (id, hive, admin) in [(FOLDERID_Startup, "HKCU", false), (FOLDERID_CommonStartup, "HKLM", true)] {
        let Ok(dir) = sys::known_folder(&id) else { continue };
        let approved = format!(r"{hive}\{APPROVED}\StartupFolder");
        for path in std::fs::read_dir(dir).into_iter().flatten().flatten().map(|e| e.path()) {
            let file = path.file_name().unwrap_or_default().to_string_lossy().into_owned();
            if file.eq_ignore_ascii_case("desktop.ini") || path.is_dir() {
                continue;
            }
            out.push(Item {
                id: short_id('B', &format!("{hive}|{file}")),
                name: path.file_stem().unwrap_or_default().to_string_lossy().into_owned(),
                on: marked_on(&approved, &file),
                admin,
                from: "folder",
                gone: false,
                icon: path.to_string_lossy().into_owned(),
                place: Place::Mark { key: approved.clone(), name: file },
            });
        }
    }
}

fn from_store(out: &mut Vec<Item>) {
    let tasks: Vec<(String, String, u32)> = reg::subkeys(STORE)
        .into_iter()
        .flat_map(|family| {
            let key = format!("{STORE}\\{family}");
            reg::subkeys(&key).into_iter().filter_map(move |t| {
                let k = format!("{key}\\{t}");
                reg::read_u32(&k, "State").map(|s| (family.clone(), k, s))
            })
        })
        .collect();
    if tasks.is_empty() {
        return;
    }
    let apps = icons::store_apps();
    for (family, key, state) in tasks {
        // 3 e 4 = decidido por uma regra da empresa
        let (Some(a), 0..=2) = (apps.iter().find(|a| a.family.eq_ignore_ascii_case(&family)), state) else { continue };
        out.push(Item {
            id: short_id('B', &key),
            name: a.name.clone(),
            on: state == 2,
            admin: false,
            from: "store",
            gone: false,
            icon: a.icon.clone(),
            place: Place::Store { key },
        });
    }
}

pub fn list() -> Vec<Item> {
    let mut out = vec![];
    from_registry(&mut out);
    from_folders(&mut out);
    from_store(&mut out);
    if let Ok(t) = sys::Tasks::open() {
        for l in t.at_logon() {
            let exe = split_command(&l.exe).map(|x| x.0).unwrap_or_default();
            out.push(Item {
                id: short_id('B', &l.path),
                name: l.path.rsplit('\\').next().unwrap_or_default().to_string(),
                on: l.on,
                admin: true,
                from: "task",
                gone: missing(&exe),
                icon: exe.to_string_lossy().into_owned(),
                place: Place::Task { path: l.path },
            });
        }
    }
    out.sort_by_key(|i| (!i.on, i.name.to_lowercase()));
    icons::keep(out.iter().map(|i| (i.id.clone(), i.icon.clone())));
    out
}

/// Quantos programas abrem de verdade com o Windows.
pub fn count_on() -> usize {
    list().iter().filter(|i| i.on && !i.gone).count()
}

/// `admin` diz de que lado estamos: a janela so muda o que e da conta, o worker so o que e do Windows.
pub fn set(id: &str, on: bool, admin: bool) -> Result<(), String> {
    let i = list().into_iter().find(|i| i.id == id && i.admin == admin).ok_or("este programa não está mais na lista")?;
    match i.place {
        Place::Mark { key, name } => reg::set_plain(&key, &name, &reg::binary(&mark(on))),
        Place::Store { key } => reg::set_plain(&key, "State", &reg::dword(if on { 2 } else { 1 })),
        Place::Task { path } => sys::Tasks::open()?.switch(&path, on),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn marks_match_task_manager() {
        assert_eq!(mark(true), [2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
        let off = mark(false);
        assert_eq!((off.len(), off[0]), (12, 3));
        assert!(off[4..].iter().any(|b| *b != 0));
        let key = format!("HKCU\\Software\\SXTh3usMarca{}", std::process::id());
        reg::set_plain(&key, "x", &reg::binary(&off)).unwrap();
        assert!(!marked_on(&key, "x") && marked_on(&key, "outro"));
        reg::restore(&key, "x", &None).unwrap();
        reg::remove_if_empty(&key).unwrap();
    }

    #[test]
    fn readable_names() {
        assert_eq!(nice("MicrosoftEdgeAutoLaunch_0123ABC"), "MicrosoftEdge");
        assert_eq!(nice("electron.app.Teste"), "Teste");
        assert_eq!(nice("Steam"), "Steam");
    }

    /// So leitura: cargo test inicializacao -- --ignored --nocapture
    #[test]
    #[ignore]
    fn inicializacao() {
        for i in list() {
            println!("{} | {} | ligado={} admin={} sumiu={} icone={}", i.from, i.name, i.on, i.admin, i.gone, icons::by_id(&i.id).is_some());
        }
    }
}
