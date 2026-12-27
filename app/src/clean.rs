//! Limpeza. O que e da conta do usuario roda sem administrador; o que e do Windows roda no worker.
//! Nada segue atalhos ou juncoes: se um item for um link, so o link sai.

use crate::system as sys;
use crate::reg;
use serde::Serialize;
use std::collections::HashMap;
use std::fs;
use std::os::windows::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime};

const DAY: Duration = Duration::from_secs(24 * 3600);
const REPARSE: u32 = 0x400;
const DIRECTORY: u32 = 0x10;

pub const BROWSER_IDS: [&str; 4] = ["BrCache", "BrCookies", "BrHistory", "BrSession"];
/// Partes que precisam de administrador.
pub const ADMIN_IDS: [&str; 10] = [
    "Temp", "WuCache", "DeliveryOpt", "Shaders", "ErrorReports", "Dumps", "Logs", "Components", "OldDrivers", "WindowsOld",
];

fn env(n: &str) -> PathBuf {
    PathBuf::from(std::env::var_os(n).unwrap_or_default())
}

fn windir() -> PathBuf {
    sys::system_dir().parent().map(Path::to_path_buf).unwrap_or_default()
}

fn is_link(m: &fs::Metadata) -> bool {
    m.file_attributes() & REPARSE != 0
}

pub fn size(p: &Path) -> u64 {
    let Ok(m) = fs::symlink_metadata(p) else { return 0 };
    if is_link(&m) {
        return 0;
    }
    if m.is_file() {
        return m.len();
    }
    fs::read_dir(p).into_iter().flatten().flatten().map(|e| size(&e.path())).sum()
}

/// Apaga o que der; arquivo em uso fica. Devolve quantos bytes sairam.
fn remove(p: &Path) -> u64 {
    let Ok(m) = fs::symlink_metadata(p) else { return 0 };
    if is_link(&m) {
        let _ = if m.file_attributes() & DIRECTORY != 0 { fs::remove_dir(p) } else { fs::remove_file(p) };
        return 0;
    }
    if m.is_file() {
        if m.permissions().readonly() {
            let mut w = m.permissions();
            #[allow(clippy::permissions_set_readonly_false)]
            w.set_readonly(false);
            let _ = fs::set_permissions(p, w);
        }
        return if fs::remove_file(p).is_ok() { m.len() } else { 0 };
    }
    let freed = fs::read_dir(p).into_iter().flatten().flatten().map(|e| remove(&e.path())).sum();
    let _ = fs::remove_dir(p);
    freed
}

/// Itens dentro da pasta. `old_only` pula o que mudou no ultimo dia (instaladores e programas abertos).
fn entries(dir: &Path, old_only: bool) -> Vec<PathBuf> {
    if fs::symlink_metadata(dir).map_or(true, |m| is_link(&m)) {
        return vec![];
    }
    fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| !old_only || e.metadata().and_then(|m| m.modified()).is_ok_and(|t| SystemTime::now().duration_since(t).is_ok_and(|d| d > DAY)))
        .map(|e| e.path())
        .collect()
}

struct Target {
    path: PathBuf,
    old_only: bool,
}

impl Target {
    /// Pasta: so o conteudo. Arquivo: ele mesmo.
    fn items(&self) -> Vec<PathBuf> {
        if self.path.is_file() { vec![self.path.clone()] } else { entries(&self.path, self.old_only) }
    }
}

fn all(paths: Vec<PathBuf>) -> Vec<Target> {
    paths.into_iter().map(|path| Target { path, old_only: false }).collect()
}

fn admin_targets(id: &str) -> Vec<Target> {
    let (w, pd) = (windir(), env("ProgramData"));
    let wer = pd.join(r"Microsoft\Windows\WER");
    match id {
        "Temp" => vec![Target { path: w.join("Temp"), old_only: true }],
        "WuCache" => all(vec![w.join(r"SoftwareDistribution\Download")]),
        "DeliveryOpt" => all(vec![w.join(r"ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache")]),
        "Shaders" => all(vec![pd.join(r"NVIDIA Corporation\NV_Cache")]),
        "ErrorReports" => all(vec![wer.join("ReportArchive"), wer.join("ReportQueue"), wer.join("Temp")]),
        "Dumps" => all(vec![w.join("Minidump"), w.join("MEMORY.DMP"), w.join("LiveKernelReports")]),
        "Logs" => all(["CBS", "DISM", "NetSetup", "SIH", "WindowsUpdate", "waasmedic"].iter().map(|d| w.join("Logs").join(d)).chain([w.join(r"Panther\UnattendGC")]).collect()),
        _ => vec![],
    }
}

fn user_targets(id: &str) -> Vec<Target> {
    let la = env("LOCALAPPDATA");
    let low = env("USERPROFILE").join(r"AppData\LocalLow\NVIDIA\PerDriverVersion");
    match id {
        "Temp" => vec![Target { path: la.join("Temp"), old_only: true }],
        "Shaders" => all(["D3DSCache", r"NVIDIA\DXCache", r"NVIDIA\GLCache", r"AMD\DxCache", r"AMD\DxcCache", r"AMD\GLCache", r"AMD\VkCache"]
            .iter()
            .map(|d| la.join(d))
            .chain([low.join("DXCache"), low.join("GLCache")])
            .collect()),
        "Thumbs" => all(entries(&la.join(r"Microsoft\Windows\Explorer"), false)
            .into_iter()
            .filter(|p| p.file_name().and_then(|n| n.to_str()).is_some_and(|n| (n.starts_with("thumbcache_") || n.starts_with("iconcache_")) && n.ends_with(".db")))
            .collect()),
        "ErrorReports" => all(vec![la.join(r"Microsoft\Windows\WER")]),
        "Dumps" => all(vec![la.join("CrashDumps")]),
        _ => vec![],
    }
}

// ------------------------------------------------------------ navegadores

struct Browser {
    name: &'static str,
    exe: &'static str,
    data: PathBuf,
    cache: Option<PathBuf>, // so o Firefox separa
}

fn browsers() -> Vec<Browser> {
    let la = env("LOCALAPPDATA");
    let b = |name, exe, data: &str| Browser { name, exe, data: la.join(data), cache: None };
    vec![
        b("Edge", "msedge.exe", r"Microsoft\Edge\User Data"),
        b("Chrome", "chrome.exe", r"Google\Chrome\User Data"),
        b("Brave", "brave.exe", r"BraveSoftware\Brave-Browser\User Data"),
        Browser { name: "Firefox", exe: "firefox.exe", data: env("APPDATA").join(r"Mozilla\Firefox\Profiles"), cache: Some(la.join(r"Mozilla\Firefox\Profiles")) },
    ]
}

fn browser_targets(b: &Browser, id: &str) -> Vec<Target> {
    let mut out = vec![];
    let mut add = |base: &Path, list: &[&str]| out.extend(list.iter().map(|r| base.join(r)).filter(|p| p.exists()));
    if let Some(cache) = &b.cache {
        for p in entries(cache, false) {
            if id == "BrCache" {
                add(&p, &["cache2", "startupCache", "thumbnails", "jumpListCache"]);
            }
        }
        for p in entries(&b.data, false) {
            match id {
                "BrCookies" => add(&p, &["cookies.sqlite", "cookies.sqlite-wal", "cookies.sqlite-shm"]),
                "BrSession" => add(&p, &["sessionstore.jsonlz4", "sessionstore-backups"]),
                _ => {}
            }
        }
        return all(out);
    }
    if id == "BrCache" {
        add(&b.data, &["ShaderCache", "GrShaderCache", "GraphiteDawnCache"]);
    }
    for p in entries(&b.data, false) {
        let name = p.file_name().and_then(|n| n.to_str()).unwrap_or_default();
        if !(name == "Default" || name == "Guest Profile" || name.starts_with("Profile ")) {
            continue;
        }
        match id {
            "BrCache" => add(&p, &["Cache", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache", r"Service Worker\CacheStorage", r"Service Worker\ScriptCache"]),
            "BrCookies" => add(&p, &[r"Network\Cookies", r"Network\Cookies-journal"]),
            "BrHistory" => add(
                &p,
                &["History", "History-journal", "Visited Links", "Top Sites", "Top Sites-journal", "Shortcuts", "Shortcuts-journal", "Network Action Predictor", "Network Action Predictor-journal"],
            ),
            "BrSession" => add(&p, &["Sessions"]),
            _ => {}
        }
    }
    all(out)
}

// ------------------------------------------------------------ cache por programa

struct AppCache {
    id: &'static str,
    name: &'static str,
    /// se algum destes estiver aberto, o cache fica
    exes: &'static [&'static str],
}

const APP_CACHES: [AppCache; 7] = [
    AppCache { id: "AppDiscord", name: "Discord", exes: &["Discord.exe"] },
    AppCache { id: "AppSteam", name: "Steam", exes: &["steam.exe", "steamwebhelper.exe"] },
    AppCache { id: "AppEpic", name: "Epic Games", exes: &["EpicGamesLauncher.exe", "EpicWebHelper.exe"] },
    AppCache { id: "AppRoblox", name: "Roblox", exes: &["RobloxPlayerBeta.exe", "RobloxStudioBeta.exe"] },
    AppCache { id: "AppSpotify", name: "Spotify", exes: &["Spotify.exe"] },
    AppCache { id: "AppTeams", name: "Teams", exes: &["ms-teams.exe"] },
    AppCache { id: "AppVsCode", name: "VS Code", exes: &["Code.exe"] },
];

/// So pastas de cache: login, mensagens, jogos e configuracoes ficam em outras pastas.
fn app_targets(id: &str) -> Vec<Target> {
    const WEB: [&str; 8] = ["Cache", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache", "GrShaderCache", "GraphiteDawnCache", "ShaderCache"];
    let (la, ra) = (env("LOCALAPPDATA"), env("APPDATA"));
    let web = |base: PathBuf| WEB.iter().map(move |c| base.join(c)).collect::<Vec<_>>();
    all(match id {
        "AppDiscord" => ["discord", "discordptb", "discordcanary"].iter().flat_map(|d| web(ra.join(d))).collect(),
        "AppSteam" => {
            let html = la.join(r"Steam\htmlcache");
            [web(html.clone()), web(html.join("Default"))].concat()
        }
        "AppEpic" => {
            let saved = la.join(r"EpicGamesLauncher\Saved");
            let caches = entries(&saved, false).into_iter().filter(|p| p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("webcache")));
            caches.flat_map(web).chain([saved.join("Logs")]).collect()
        }
        "AppRoblox" => vec![la.join(r"Roblox\logs"), la.join(r"Temp\Roblox")],
        // as musicas baixadas ficam em Storage, que nao entra aqui
        "AppSpotify" => [web(la.join(r"Spotify\Browser")), vec![la.join(r"Spotify\Data")]].concat(),
        "AppTeams" => web(la.join(r"Packages\MSTeams_8wekyb3d8bbwe\LocalCache\Microsoft\MSTeams\EBWebView\Default")),
        "AppVsCode" => [web(ra.join("Code")), ["CachedData", "CachedExtensionVSIXs", "logs"].iter().map(|d| ra.join("Code").join(d)).collect()].concat(),
        _ => vec![],
    })
}

// ------------------------------------------------------------ medir e limpar

#[derive(Serialize)]
pub struct Entry {
    path: String,
    size: u64,
}

#[derive(Serialize, Default)]
pub struct Preview {
    /// os maiores primeiro
    items: Vec<Entry>,
    more: usize,
    /// parte que so o administrador consegue ver
    hidden: bool,
}

/// O que sairia de cada item, sem apagar nada.
pub fn preview(id: &str) -> Preview {
    const SHOW: usize = 60;
    let mut out = Preview::default();
    let mut targets = admin_targets(id);
    out.hidden = ["Components", "OldDrivers", "WindowsOld"].contains(&id) || targets.iter().any(|t| fs::read_dir(&t.path).is_err_and(|e| e.kind() == std::io::ErrorKind::PermissionDenied));
    targets.extend(user_targets(id));
    targets.extend(app_targets(id));
    if BROWSER_IDS.contains(&id) {
        targets.extend(browsers().iter().flat_map(|b| browser_targets(b, id)));
    }
    let home = env("USERPROFILE").to_string_lossy().into_owned();
    let mut all: Vec<Entry> = targets
        .iter()
        .flat_map(Target::items)
        .map(|p| {
            let path = p.to_string_lossy().into_owned();
            let short = path.strip_prefix(&home).filter(|_| !home.is_empty()).map(|r| format!("~{r}"));
            Entry { size: size(&p), path: short.unwrap_or(path) }
        })
        .collect();
    all.sort_by_key(|e| std::cmp::Reverse(e.size));
    out.more = all.len().saturating_sub(SHOW);
    all.truncate(SHOW);
    out.items = all;
    out
}


fn measure_targets(list: &[Target]) -> u64 {
    list.iter().flat_map(Target::items).map(|p| size(&p)).sum()
}

fn clean_targets(list: &[Target]) -> u64 {
    list.iter().flat_map(Target::items).map(|p| remove(&p)).sum()
}

/// Tamanho de cada item. None = so da para saber como administrador ou depois de limpar.
pub fn measure() -> HashMap<&'static str, Option<u64>> {
    let mut m: HashMap<&'static str, Option<u64>> = HashMap::new();
    for id in ["Temp", "WuCache", "DeliveryOpt", "Shaders", "Thumbs", "ErrorReports", "Dumps", "Logs"] {
        let admin = admin_targets(id);
        let user = user_targets(id);
        let hidden = user.is_empty() && admin.iter().any(|t| fs::read_dir(&t.path).is_err_and(|e| e.kind() == std::io::ErrorKind::PermissionDenied));
        m.insert(id, (!hidden).then(|| measure_targets(&admin) + measure_targets(&user)));
    }
    m.insert("Recycle", Some(sys::recycle_bin_size()));
    let all = browsers();
    for id in BROWSER_IDS {
        m.insert(id, Some(all.iter().map(|b| measure_targets(&browser_targets(b, id))).sum()));
    }
    for a in &APP_CACHES {
        m.insert(a.id, Some(measure_targets(&app_targets(a.id))));
    }
    let drive = env("SystemDrive").join("\\");
    let old = ["Windows.old", "$WINDOWS.~BT", "$WINDOWS.~WS"].iter().any(|d| drive.join(d).exists());
    m.insert("WindowsOld", if old { None } else { Some(0) });
    m.insert("Components", None);
    m.insert("OldDrivers", None);
    m
}

#[derive(Default, Serialize)]
pub struct Cleaned {
    pub freed: u64,
    /// navegadores e programas que estavam abertos
    pub open: Vec<&'static str>,
}

/// So pede administrador se houver algo do Windows para limpar nesse item.
pub fn needs_admin(id: &str) -> bool {
    let t = admin_targets(id);
    ADMIN_IDS.contains(&id) && (t.is_empty() || t.iter().any(|t| t.path.exists()))
}

/// Parte da conta do usuario, sem administrador.
pub fn clean_user(id: &str) -> Cleaned {
    let mut out = Cleaned::default();
    if id == "Recycle" {
        let before = sys::recycle_bin_size();
        if before > 0 {
            sys::empty_recycle_bin();
            out.freed = before.saturating_sub(sys::recycle_bin_size());
        }
    } else if BROWSER_IDS.contains(&id) {
        for b in browsers() {
            let list = browser_targets(&b, id);
            if list.is_empty() {
                continue;
            }
            if sys::process_running(b.exe) {
                out.open.push(b.name);
                continue;
            }
            // cookies e historico sao arquivos soltos; cache sao pastas
            out.freed += clean_targets(&list);
        }
    } else if let Some(a) = APP_CACHES.iter().find(|a| a.id == id) {
        if a.exes.iter().any(|e| sys::process_running(e)) {
            out.open.push(a.name);
        } else {
            out.freed = clean_targets(&app_targets(id));
        }
    } else {
        out.freed = clean_targets(&user_targets(id));
    }
    out
}

/// Parte do Windows, dentro do worker. Devolve bytes liberados.
pub fn clean_admin(id: &str) -> Result<u64, String> {
    match id {
        "WuCache" => {
            let running = sys::stop_service("wuauserv")?;
            let freed = clean_targets(&admin_targets(id));
            if running {
                let _ = sys::start_service("wuauserv");
            }
            Ok(freed)
        }
        "DeliveryOpt" => {
            let t = admin_targets(id);
            let before = measure_targets(&t);
            sys::powershell("Delete-DeliveryOptimizationCache -Force | Out-Null", "")?;
            Ok(before.saturating_sub(measure_targets(&t)))
        }
        "Components" => by_free_space(|| sys::run_any("dism.exe", &["/Online", "/Cleanup-Image", "/StartComponentCleanup"], &[0, 3010]).map(drop)),
        "OldDrivers" => by_free_space(old_drivers),
        "WindowsOld" => by_free_space(windows_old),
        _ => Ok(clean_targets(&admin_targets(id))),
    }
}

fn by_free_space(f: impl FnOnce() -> Result<(), String>) -> Result<u64, String> {
    let before = sys::free_bytes()?;
    f()?;
    Ok(sys::free_bytes()?.saturating_sub(before))
}

/// Versoes antigas do mesmo driver. Sem /force, o Windows recusa apagar o que esta em uso.
fn old_drivers() -> Result<(), String> {
    sys::powershell(
        "Get-WindowsDriver -Online | Group-Object { '{0}|{1}|{2}' -f (Split-Path $_.OriginalFileName -Leaf), $_.ProviderName, $_.ClassName } | Where-Object Count -gt 1 | ForEach-Object { \
           $_.Group | Sort-Object @{ Expression = { try { [version]$_.Version } catch { [version]'0.0' } } }, Date -Descending | Select-Object -Skip 1 | ForEach-Object { & \"$env:SystemRoot\\System32\\pnputil.exe\" /delete-driver $_.Driver | Out-Null } }; exit 0",
        "",
    )
    .map(drop)
}

/// Usa a Limpeza de Disco do proprio Windows, que sabe lidar com as permissoes dessas pastas.
fn windows_old() -> Result<(), String> {
    const CACHES: &str = r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches";
    const FLAG: &str = "StateFlags0077";
    let wanted = ["Previous Installations", "Temporary Setup Files", "Windows Upgrade Log Files"];
    for name in wanted {
        let k = format!("{CACHES}\\{name}");
        if reg::exists(&k) {
            reg::set_plain(&k, FLAG, &reg::dword(2))?;
        }
    }
    let r = sys::run("cleanmgr.exe", &["/sagerun:77"]);
    for name in wanted {
        let k = format!("{CACHES}\\{name}");
        if reg::exists(&k) {
            let _ = reg::restore(&k, FLAG, &None);
        }
    }
    r.map(drop)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn never_follows_links_and_keeps_recent_files() {
        let base = std::env::temp_dir().join(format!("sx-clean-{}", std::process::id()));
        let _ = fs::remove_dir_all(&base);
        let (dir, outside) = (base.join("alvo"), base.join("fora"));
        fs::create_dir_all(dir.join("sub")).unwrap();
        fs::create_dir_all(&outside).unwrap();
        fs::write(outside.join("importante.txt"), b"nao apagar").unwrap();
        fs::write(dir.join("sub").join("a.bin"), [0u8; 100]).unwrap();
        let junction = dir.join("atalho");
        let ok = std::process::Command::new("cmd").args(["/c", "mklink", "/J"]).arg(&junction).arg(&outside).output().unwrap();
        assert!(ok.status.success());

        let recent = Target { path: dir.clone(), old_only: true };
        assert!(recent.items().is_empty(), "arquivos de hoje ficam");

        let t = [Target { path: dir.clone(), old_only: false }];
        assert_eq!(measure_targets(&t), 100);
        assert_eq!(clean_targets(&t), 100);
        assert!(dir.exists() && fs::read_dir(&dir).unwrap().next().is_none());
        assert_eq!(fs::read(outside.join("importante.txt")).unwrap(), b"nao apagar");
        fs::remove_dir_all(&base).unwrap();
    }

    #[test]
    fn every_clean_item_is_handled() {
        let list: Vec<serde_json::Value> = serde_json::from_str(include_str!("../ui/clean.json")).unwrap();
        for v in list {
            let id = v["id"].as_str().unwrap();
            assert!(ADMIN_IDS.contains(&id) || BROWSER_IDS.contains(&id) || ["Recycle", "Thumbs"].contains(&id) || APP_CACHES.iter().any(|a| a.id == id), "{id}");
        }
        // nenhum cache de programa pode apontar para a pasta inteira dele
        for a in &APP_CACHES {
            for t in app_targets(a.id) {
                let last = t.path.file_name().unwrap().to_string_lossy().to_lowercase();
                assert!(["cache", "data", "logs", "vsix", "roblox"].iter().any(|w| last.contains(w)) && t.path.components().count() > 5, "{:?}", t.path);
            }
        }
    }
}
