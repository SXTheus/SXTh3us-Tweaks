#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod apps;
mod care;
mod clean;
mod dns;
mod hardware;
mod health;
mod icons;
mod journal;
mod look;
mod programs;
mod reg;
mod startup;
mod system;
mod tweaks;
mod update;
mod worker;

use serde::Serialize;
use serde_json::Value;
use std::collections::HashMap;
use std::os::windows::process::CommandExt;
use std::process::Command;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tauri::{AppHandle, Emitter};
use windows::core::{w, HSTRING, PCWSTR};
use windows::Win32::Foundation::{CloseHandle, ERROR_CANCELLED, WAIT_TIMEOUT};
use windows::Win32::System::Threading::WaitForSingleObject;
use windows::Win32::UI::Shell::{ShellExecuteExW, ShellExecuteW, SEE_MASK_NOCLOSEPROCESS, SHELLEXECUTEINFOW};
use windows::Win32::UI::WindowsAndMessaging::{SW_HIDE, SW_SHOWNORMAL};

static BUSY: AtomicBool = AtomicBool::new(false);

#[derive(Serialize)]
struct Status {
    tweaks: HashMap<String, tweaks::State>,
    /// (ajuste, quando foi aplicado), do mais novo para o mais antigo
    undo: Vec<(String, u64)>,
    /// quando o Windows ligou (ms)
    boot: u64,
    /// ligados que da para devolver ao padrao do Windows, mesmo sem diario
    reset: Vec<String>,
}

#[tauri::command(async)]
fn hardware() -> hardware::Hardware {
    hardware::read()
}

#[tauri::command(async)]
fn status() -> Result<Status, String> {
    let e = tweaks::Engine::new(system::current_sid()?);
    let tweaks: HashMap<String, tweaks::State> = e.ids().map(|i| (i.clone(), e.state(i))).collect();
    let reset = tweaks.iter().filter(|(i, s)| **s == tweaks::State::On && e.can_reset(i)).map(|(i, _)| i.clone()).collect();
    Ok(Status { tweaks, reset, undo: worker::undoable(), boot: now_ms().saturating_sub(system::uptime_ms()) })
}

#[tauri::command(async)]
fn installed() -> HashMap<String, &'static str> {
    apps::installed()
}

#[tauri::command(async)]
fn removable() -> Result<Vec<String>, String> {
    apps::removable_here()
}

#[tauri::command(async)]
fn clean_sizes() -> HashMap<&'static str, Option<u64>> {
    clean::measure()
}

/// O que sairia de um item da limpeza, sem apagar nada.
#[tauri::command(async)]
fn clean_list(id: String) -> clean::Preview {
    clean::preview(&id)
}

#[tauri::command(async)]
fn startup_list() -> Vec<startup::Item> {
    startup::list()
}

/// So o que e da conta; o que e do PC inteiro passa pelo administrador.
#[tauri::command(async)]
fn startup_set(id: String, on: bool) -> Result<(), String> {
    startup::set(&id, on, false)
}

#[tauri::command(async)]
fn program_list() -> Vec<programs::Program> {
    programs::list()
}

/// Pastas que sobraram da ultima desinstalacao.
#[tauri::command(async)]
fn leftovers() -> Vec<programs::Left> {
    programs::leftovers(&programs::last())
}

/// Icone de um programa da lista ou da inicializacao; vazio = nao tem.
#[tauri::command(async)]
fn icon(id: String) -> tauri::ipc::Response {
    tauri::ipc::Response::new(icons::by_id(&id).unwrap_or_default())
}

#[tauri::command(async)]
fn choices_save(text: String) -> Result<bool, String> {
    icons::save_choices(&text)
}

#[tauri::command(async)]
fn choices_open() -> Result<Option<String>, String> {
    icons::open_choices()
}

/// Pagina oficial que explica um ajuste (o endereco vem do catalogo, nunca da tela).
#[tauri::command(async)]
fn open_source(id: String) -> Result<(), String> {
    shell_open(&tweaks::source(&id).ok_or("este ajuste não tem página oficial")?)
}

/// Abre a pagina oficial de um programa do catalogo (nunca um endereco vindo da tela).
#[tauri::command(async)]
fn open_page(id: String) -> Result<(), String> {
    let url = apps::page(&id).ok_or("programa sem página")?;
    shell_open(&url)
}

/// Paginas do projeto.
#[tauri::command(async)]
fn open_link(id: String) -> Result<(), String> {
    let path = match id.as_str() {
        "repo" => "",
        "issues" => "/issues",
        "releases" => "/releases",
        "license" => "/blob/main/LICENSE",
        _ => return Err("página desconhecida".into()),
    };
    shell_open(&format!("{}{path}", update::REPO))
}

/// first = Windows instalado pelo nosso autounattend.xml; auto = entra sem pedir senha.
#[derive(Serialize)]
struct Account {
    first: bool,
    auto: bool,
}

#[tauri::command(async)]
fn account() -> Account {
    Account { first: reg::read_u32(r"HKLM\SOFTWARE\SXTh3us", "FirstRun") == Some(1), auto: worker::auto_logon() }
}

#[tauri::command]
fn version() -> &'static str {
    update::current()
}

#[tauri::command(async)]
fn update_check() -> Result<Option<update::Release>, String> {
    update::check()
}

/// Confere de novo com o GitHub (nada vem da tela), troca o programa e abre a versao nova.
#[tauri::command(async)]
fn update_install(app: AppHandle) -> Result<(), String> {
    if BUSY.swap(true, Ordering::SeqCst) {
        return Err("espere a operação atual terminar".into());
    }
    let _busy = Busy;
    let r = update::check()?.ok_or("você já está na versão mais recente")?;
    update::install(&r, |pct| {
        let _ = app.emit("update", pct);
    })?;
    app.exit(0);
    Ok(())
}

#[tauri::command(async)]
fn health_scan() -> Vec<health::Check> {
    health::scan()
}

/// Se vale a pena fazer a manutencao agora. So leitura.
#[tauri::command(async)]
fn care_check() -> Result<care::Care, String> {
    care::check(now_ms())
}

#[tauri::command(async)]
fn dns_test() -> Vec<dns::Row> {
    dns::test()
}

/// Telas do Windows que o app pode abrir.
#[tauri::command(async)]
fn open_settings(id: String) -> Result<(), String> {
    let uri = match id.as_str() {
        "antivirus" => "windowsdefender://threat",
        "display" => "ms-settings:display-advanced",
        "update" => "ms-settings:windowsupdate",
        "startup" => "ms-settings:startupapps",
        "colors" => "ms-settings:colors",
        "bin" => "shell:RecycleBinFolder",
        "password" => "ms-settings:signinoptions",
        "account" => "shell:::{60632754-c523-4b62-b45c-4172da012619}",
        _ => return Err("tela desconhecida".into()),
    };
    shell_open(uri)
}

fn shell_open(target: &str) -> Result<(), String> {
    let r = unsafe { ShellExecuteW(None, w!("open"), &HSTRING::from(target), None, None, SW_SHOWNORMAL) };
    if r.0 as usize > 32 { Ok(()) } else { Err("o Windows não conseguiu abrir".into()) }
}

#[tauri::command(async)]
fn explorer() {
    restart_explorer();
}

#[tauri::command(async)]
fn look() -> look::Look {
    look::read()
}

#[tauri::command(async)]
fn look_dark(on: bool) -> Result<(), String> {
    look::set_dark(on)
}

#[tauri::command(async)]
fn look_transparency(on: bool) -> Result<(), String> {
    look::set_transparency(on)
}

#[tauri::command(async)]
fn look_accent(color: String, bar: bool, title: bool) -> Result<(), String> {
    look::set_accent(&color, bar, title)
}

#[tauri::command(async)]
fn look_wallpaper(request: tauri::ipc::Request<'_>) -> Result<(), String> {
    match request.body() {
        tauri::ipc::InvokeBody::Raw(png) => look::set_wallpaper(png),
        _ => Err("imagem inválida".into()),
    }
}

#[tauri::command(async)]
fn look_undo() -> Result<(), String> {
    look::undo()
}

fn now_ms() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64)
}

struct Busy;

impl Drop for Busy {
    fn drop(&mut self) {
        BUSY.store(false, Ordering::SeqCst);
    }
}

/// Executa uma operacao. Emite "progress" a cada passo e devolve a linha final ou {"cancelled": true}.
#[tauri::command(async)]
fn run(app: AppHandle, op: String, ids: Vec<String>, restore: bool) -> Result<Value, String> {
    if BUSY.swap(true, Ordering::SeqCst) {
        return Err("já existe uma operação em andamento".into());
    }
    let _busy = Busy;
    // cada operacao separa o que e da conta (feito aqui) do que e do PC inteiro (feito pelo administrador)
    let admin: Vec<String> = match op.as_str() {
        "clean" => ids.iter().filter(|i| clean::needs_admin(i)).cloned().collect(),
        "remove" => {
            let system = if ids.iter().any(|i| programs::is_program(i)) { programs::admin_ids() } else { vec![] };
            ids.iter().filter(|i| !programs::is_program(i) || system.contains(i)).cloned().collect()
        }
        "sweep" => programs::leftovers(&programs::last()).into_iter().filter(|l| l.admin && ids.contains(&l.id)).map(|l| l.id).collect(),
        _ => ids.clone(),
    };
    let split = ["clean", "remove", "sweep"].contains(&op.as_str());
    let mut end = serde_json::json!({ "end": true, "reboot": false, "explorer": false });
    if !split || !admin.is_empty() {

        end = elevate(&app, &op, &admin, restore)?;
        if end["cancelled"] == true {
            return Ok(end);
        }
    }
    if op == "clean" {
        for id in &ids {
            let _ = app.emit("progress", serde_json::json!({ "now": id }));
            let c = clean::clean_user(id);
            let st = if c.open.is_empty() { "ok" } else { "partial" };
            let _ = app.emit("progress", serde_json::json!({ "id": id, "st": st, "freed": c.freed, "open": c.open }));
        }
    }
    let mine = ids.iter().filter(|i| !admin.contains(i));
    if op == "remove" {
        let mut gone = if admin.is_empty() { vec![] } else { programs::read_gone() };
        for id in mine {
            let _ = app.emit("progress", serde_json::json!({ "now": id }));
            let (line, reboot) = worker::uninstall(id, false, &mut gone);
            if reboot {
                end["reboot"] = true.into();
            }
            let _ = app.emit("progress", line);
        }
        programs::remember(gone);
    } else if op == "sweep" {
        let list = programs::leftovers(&programs::last());
        for id in mine {
            let _ = app.emit("progress", serde_json::json!({ "now": id }));
            let r = list.iter().find(|l| l.id == *id && !l.admin).map_or(Err("esta pasta não está mais na lista".into()), |l| programs::recycle(&l.path));
            let _ = app.emit("progress", match r {
                Ok(()) => serde_json::json!({ "id": id, "st": "ok" }),
                Err(m) => serde_json::json!({ "id": id, "st": "error", "msg": m }),
            });
        }
    }
    if end["explorer"] == true {
        restart_explorer();
    }
    Ok(end)
}

fn elevate(app: &AppHandle, op: &str, ids: &[String], restore: bool) -> Result<Value, String> {
    let safe = |s: &str| {
        let s = s.strip_prefix('-').unwrap_or(s);
        !s.is_empty() && s.bytes().all(|b| b.is_ascii_alphanumeric())
    };
    if !worker::OPS.contains(&op) || !ids.iter().all(|i| safe(i)) {
        return Err("pedido inválido".into());
    }
    let run = now_ms().to_string();
    let ids = if ids.is_empty() { "-".to_string() } else { ids.join(",") };
    let args = HSTRING::from(format!("--worker {op} {run} {} {} {ids}", system::current_sid()?, u8::from(restore)));
    let exe = HSTRING::from(std::env::current_exe().map_err(|e| e.to_string())?.as_os_str());
    let log = worker::log_path(&run)?;
    unsafe {
        let mut info = SHELLEXECUTEINFOW {
            cbSize: size_of::<SHELLEXECUTEINFOW>() as u32,
            fMask: SEE_MASK_NOCLOSEPROCESS,
            lpVerb: w!("runas"),
            lpFile: PCWSTR(exe.as_ptr()),
            lpParameters: PCWSTR(args.as_ptr()),
            nShow: SW_HIDE.0,
            ..Default::default()
        };
        if let Err(e) = ShellExecuteExW(&mut info) {
            return if e.code() == ERROR_CANCELLED.to_hresult() { Ok(serde_json::json!({ "cancelled": true })) } else { Err(e.message()) };
        }
        let mut sent = 0;
        let end = loop {
            let alive = WaitForSingleObject(info.hProcess, 150) == WAIT_TIMEOUT;
            let text = std::fs::read_to_string(&log).unwrap_or_default();
            // so linhas completas; a ultima pode estar sendo escrita
            let whole = text.rfind('\n').map_or("", |i| &text[..i]);
            let lines: Vec<&str> = whole.lines().collect();
            let mut end = None;
            for l in lines.iter().skip(sent) {
                let v: Value = serde_json::from_str(l).unwrap_or_default();
                if v["end"] == true {
                    end = Some(v);
                } else {
                    let _ = app.emit("progress", v);
                }
            }
            sent = lines.len();
            if end.is_some() || !alive {
                break end;
            }
        };
        let _ = CloseHandle(info.hProcess);
        end.ok_or_else(|| "a parte de administrador fechou antes de terminar".into())
    }
}

/// Feito aqui (sem administrador) para o Explorer nao voltar elevado.
fn restart_explorer() {
    let _ = system::run("taskkill.exe", &["/f", "/im", "explorer.exe"]);
    for _ in 0..16 {
        std::thread::sleep(Duration::from_millis(250));
        if system::process_running("explorer.exe") {
            return;
        }
    }
    if let Some(windir) = system::system_dir().parent() {
        let _ = Command::new(windir.join("explorer.exe")).creation_flags(0x0800_0000).spawn();
    }
}

#[tauri::command(async)]
fn reboot() -> Result<(), String> {
    system::run("shutdown.exe", &["/r", "/t", "3"]).map(drop)
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().is_some_and(|a| a == "--worker") {
        std::process::exit(worker::main(&args[1..]));
    }
    update::cleanup();
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![hardware, status, health_scan, care_check, dns_test, open_settings, explorer, look, look_dark, look_transparency, look_accent, look_wallpaper, look_undo, installed, removable, clean_sizes, clean_list, startup_list, startup_set, program_list, leftovers, icon, choices_save, choices_open, open_source, open_page, open_link, account, version, update_check, update_install, run, reboot])
        .run(tauri::generate_context!())
        .expect("não foi possível abrir a janela");
}
