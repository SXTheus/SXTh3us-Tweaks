//! Todos os programas do PC: listar, desinstalar varios de uma vez e achar as pastas que sobraram.
//! O que e da conta roda na janela, sem administrador; o que e do PC inteiro roda no worker.

use crate::icons::{self, short_id, split_command};
use crate::{apps, reg, system as sys};
use regex_lite::Regex;
use serde::{Deserialize, Serialize};
use std::fs;
use std::io::Read;
use std::os::windows::process::CommandExt;
use std::path::{Component, Path, PathBuf};
use std::process::Command;
use std::sync::Mutex;
use std::time::{Duration, Instant};
use windows::core::HSTRING;
use windows::Win32::System::Com::*;
use windows::Win32::UI::Shell::*;

const ROOTS: [(&str, bool); 3] = [
    (r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall", true),
    (r"HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall", true),
    (r"HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall", false),
];

#[derive(Serialize, Clone)]
pub struct Program {
    pub id: String,
    name: String,
    publisher: String,
    version: String,
    size: u64,
    /// AAAAMMDD, quando o programa informa
    date: String,
    store: bool,
    /// jogos e o proprio Windows costumam precisar
    shared: bool,
    /// abre a janela do proprio desinstalador
    ask: bool,
    pub admin: bool,
    #[serde(skip)]
    key: String,
    #[serde(skip)]
    location: String,
    #[serde(skip)]
    icon: String,
}

#[derive(Debug, PartialEq)]
enum How {
    Msi(String),
    /// programa, argumentos, silencioso
    Run(PathBuf, String, bool),
    /// steam://uninstall/1 e parecidos: quem desinstala e a loja do jogo
    Link(PathBuf, String),
}

fn is_guid(s: &str) -> bool {
    s.len() == 38 && s.starts_with('{') && s.ends_with('}') && s[1..37].bytes().all(|b| b.is_ascii_hexdigit() || b == b'-')
}

/// Instaladores NSIS trazem essa marca no comeco do arquivo.
fn is_nsis(exe: &Path) -> bool {
    let mut buf = vec![];
    let ok = fs::File::open(exe).and_then(|f| f.take(1 << 20).read_to_end(&mut buf)).is_ok();
    ok && [&b"Nullsoft.NSIS"[..], &b"NullsoftInst"[..]].iter().any(|m| buf.windows(m.len()).any(|w| w == *m))
}

fn how(key_name: &str, msi: bool, quiet: Option<String>, line: Option<String>) -> Option<How> {
    if msi && is_guid(key_name) {
        return Some(How::Msi(key_name.into()));
    }
    if let Some((exe, args)) = quiet.as_deref().and_then(split_command) {
        return Some(How::Run(exe, args, true));
    }
    let (exe, args) = split_command(line.as_deref()?)?;
    let file = exe.file_name()?.to_string_lossy().to_lowercase();
    if args.contains("://") {
        return Some(How::Link(exe, args));
    }
    if file == "msiexec.exe" || file == "msiexec" {
        let at = args.find('{')?;
        return args.get(at..at + 38).filter(|g| is_guid(g)).map(|g| How::Msi(g.into()));
    }
    if file.starts_with("unins") && file[5..].starts_with(|c: char| c.is_ascii_digit()) {
        return Some(How::Run(exe, format!("{args} /VERYSILENT /SUPPRESSMSGBOXES /NORESTART").trim().into(), true));
    }
    if is_nsis(&exe) {
        return Some(How::Run(exe, format!("{args} /S").trim().into(), true));
    }
    Some(How::Run(exe, args, false))
}

fn how_of(p: &Program) -> Option<How> {
    let k = &p.key;
    how(k.rsplit('\\').next()?, reg::read_u32(k, "WindowsInstaller") == Some(1), reg::read_text(k, "QuietUninstallString"), reg::read_text(k, "UninstallString"))
}

fn is_shared(name: &str) -> bool {
    Regex::new(r"(?i)visual c\+\+|\.net\b|directx|gameinput|driver|chipset|webview2|vulkan|openal|physx|xna framework|application compatibility|easy anti-cheat|battleye|vanguard")
        .is_ok_and(|r| r.is_match(name))
}

/// GUID como o Windows Installer guarda: cada parte ao contrario.
fn packed(guid: &str) -> String {
    let h: Vec<char> = guid.chars().filter(char::is_ascii_hexdigit).collect();
    let (mut out, mut at) = (String::new(), 0);
    for n in [8, 4, 4, 2, 2, 2, 2, 2, 2, 2, 2] {
        out.extend(h[at..at + n].iter().rev());
        at += n;
    }
    out
}

fn icon_of(key: &str, key_name: &str, location: &str) -> String {
    let clean = |s: String| {
        let s = s.trim().trim_matches('"').to_string();
        let cut = s.rsplit_once(',').filter(|x| x.1.trim().trim_start_matches('-').bytes().all(|b| b.is_ascii_digit())).map(|x| x.0.trim_matches('"').to_string());
        icons::expand(&cut.unwrap_or(s))
    };
    let mut list = vec![reg::read_text(key, "DisplayIcon").map(clean)];
    if is_guid(key_name) {
        list.push(reg::read_text(&format!(r"HKLM\SOFTWARE\Classes\Installer\Products\{}", packed(key_name)), "ProductIcon").map(clean));
    }
    let found = list.into_iter().flatten().find(|p| Path::new(p).is_file());
    // sem icone declarado: o primeiro programa da pasta que nao seja desinstalador
    found
        .or_else(|| {
            let exe = |p: &PathBuf| {
                let n = p.file_name().unwrap_or_default().to_string_lossy().to_lowercase();
                n.ends_with(".exe") && !["unins", "setup", "crash", "update", "helper"].iter().any(|w| n.contains(w))
            };
            let dir = Path::new(location);
            if !dir.is_absolute() {
                return None;
            }
            fs::read_dir(dir).ok()?.flatten().map(|e| e.path()).find(exe).map(|p| p.to_string_lossy().into_owned())
        })
        .unwrap_or_default()
}

fn desktop() -> Vec<Program> {
    let mut out: Vec<Program> = vec![];
    for (root, machine) in ROOTS {
        for k in reg::subkeys(root) {
            let key = format!("{root}\\{k}");
            let text = |n: &str| reg::read_text(&key, n).map(|s| s.trim().to_string()).unwrap_or_default();
            let flag = |n: &str| reg::read_u32(&key, n) == Some(1);
            let name = text("DisplayName");
            if name.is_empty() || flag("SystemComponent") || flag("NoRemove") || !text("ParentKeyName").is_empty() || k.starts_with("KB") {
                continue;
            }
            let mut p = Program {
                id: short_id('P', &key),
                publisher: text("Publisher"),
                version: text("DisplayVersion"),
                size: u64::from(reg::read_u32(&key, "EstimatedSize").unwrap_or(0)) * 1024,
                date: Some(text("InstallDate")).filter(|d| d.len() == 8 && d.bytes().all(|b| b.is_ascii_digit())).unwrap_or_default(),
                store: false,
                shared: is_shared(&name),
                ask: false,
                admin: machine,
                location: icons::expand(text("InstallLocation").trim_matches('"')).trim_end_matches('\\').to_string(),
                icon: String::new(),
                name,
                key,
            };
            let Some(h) = how_of(&p) else { continue };
            p.ask = matches!(h, How::Link(..) | How::Run(_, _, false));
            p.admin = machine && !matches!(h, How::Link(..));
            p.icon = icon_of(&p.key, &k, &p.location);
            if !out.iter().any(|o| o.name == p.name && o.version == p.version) {
                out.push(p);
            }
        }
    }
    out
}

/// Apps da Loja que nao estao na lista de fabrica do app.
fn store() -> Vec<Program> {
    let Ok(text) = sys::powershell(
        "Get-AppxPackage | Where-Object { -not $_.NonRemovable -and -not $_.IsFramework -and $_.SignatureKind -ne 'System' } | ForEach-Object { '{0}|{1}|{2}|{3}' -f $_.PackageFamilyName, $_.PackageFullName, $_.Name, $_.Version }",
        "",
    ) else {
        return vec![];
    };
    // sem estes a Loja e o instalador oficial param de funcionar
    const KEEP: [&str; 5] = ["Microsoft.WindowsStore", "Microsoft.StorePurchaseApp", "Microsoft.DesktopAppInstaller", "Microsoft.SecHealthUI", "Microsoft.Services.Store.Engagement"];
    let known = icons::store_apps();
    text.lines()
        .filter_map(|l| {
            let [family, full, name, version] = l.trim().split('|').collect::<Vec<_>>()[..] else { return None };
            // sem nome no menu Iniciar e peca de outro app
            let a = known.iter().find(|a| a.family.eq_ignore_ascii_case(family))?;
            (!apps::in_factory_list(name) && !KEEP.contains(&name)).then(|| Program {
                id: short_id('S', family),
                name: a.name.clone(),
                publisher: String::new(),
                version: version.into(),
                size: 0,
                date: String::new(),
                store: true,
                shared: name.starts_with("Microsoft.") || name.starts_with("NVIDIACorp."),
                ask: false,
                admin: false,
                key: full.into(),
                location: String::new(),
                icon: a.icon.clone(),
            })
        })
        .collect()
}

pub fn list() -> Vec<Program> {
    let mut all = desktop();
    all.extend(store());
    all.sort_by_key(|p| p.name.to_lowercase());
    // os icones sao pedidos um a um logo depois: guarda onde eles estao
    icons::keep(all.iter().map(|p| (p.id.clone(), p.icon.clone())));
    all
}

pub fn is_program(id: &str) -> bool {
    id.len() == 17 && id.starts_with(['P', 'S']) && id[1..].bytes().all(|b| b.is_ascii_hexdigit())
}

/// ids que a parte de administrador precisa tratar.
pub fn admin_ids() -> Vec<String> {
    desktop().into_iter().filter(|p| p.admin).map(|p| p.id).collect()
}

// ------------------------------------------------------------ desinstalar

#[derive(PartialEq, Debug, Clone, Copy)]
pub enum Out {
    Gone,
    Reboot,
    /// a loja do jogo abriu para terminar por la
    Opened,
}

/// O desinstalador ja saiu da frente, mas pode ter deixado uma copia dele terminando o trabalho.
fn wait_gone(key: &str) -> bool {
    let start = Instant::now();
    loop {
        if !reg::exists(key) {
            return true;
        }
        let busy = ["Un_A.exe", "Un_B.exe", "Au_.exe", "_iu14D2N.tmp"].iter().any(|n| sys::process_running(n));
        if start.elapsed() > Duration::from_secs(if busy { 300 } else { 12 }) {
            return false;
        }
        std::thread::sleep(Duration::from_millis(400));
    }
}

/// Desinstala um programa. `admin` diz de que lado estamos.
pub fn uninstall(id: &str, admin: bool, gone: &mut Vec<Gone>) -> Result<Out, String> {
    const STILL: &str = "o programa continua instalado: o desinstalador dele foi cancelado ou não terminou";
    let all = if id.starts_with('S') { store() } else { desktop() };
    let p = all.into_iter().find(|p| p.id == id && p.admin == admin).ok_or("este programa não está mais no PC")?;
    if p.store {
        sys::powershell("Remove-AppxPackage -Package $env:SX_ARG", &p.key)?;
        return Ok(Out::Gone);
    }
    let mut reboot = false;
    match how_of(&p).ok_or("este programa não diz como sair")? {
        How::Msi(guid) => {
            let code = sys::run_any("msiexec.exe", &["/x", &guid, "/qn", "/norestart"], &[0, 1605, 1614, 1641, 3010])?;
            reboot = matches!(code, 1641 | 3010);
        }
        How::Link(exe, args) => {
            let mut c = Command::new(exe);
            c.raw_arg(args).spawn().map_err(|e| e.to_string())?;
            return Ok(Out::Opened);
        }
        How::Run(exe, args, _) => {
            if !exe.is_file() && exe.is_absolute() {
                return Err("o desinstalador dele não está mais no PC".into());
            }
            let mut c = Command::new(&exe);
            if let Some(d) = exe.parent().filter(|d| d.is_dir()) {
                c.current_dir(d);
            }
            c.raw_arg(args).spawn().and_then(|mut c| c.wait()).map_err(|e| e.to_string())?;
        }
    }
    if !wait_gone(&p.key) && !reboot {
        return Err(STILL.into());
    }
    gone.push(Gone { name: p.name, publisher: p.publisher, location: p.location });
    Ok(if reboot { Out::Reboot } else { Out::Gone })
}

// ------------------------------------------------------------ sobras

/// O que foi desinstalado agora: serve para achar as pastas que ficaram.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
pub struct Gone {
    name: String,
    publisher: String,
    location: String,
}

#[derive(Serialize, Debug)]
pub struct Left {
    pub id: String,
    pub path: String,
    size: u64,
    pub admin: bool,
}

fn norm(s: &str) -> String {
    s.chars().filter(|c| c.is_alphanumeric()).flat_map(char::to_lowercase).collect()
}

/// "7-Zip 26.06 (x64 edition)" -> "7zip": sem parenteses e sem numero de versao.
fn base_name(name: &str) -> String {
    let name = name.split(" (").next().unwrap_or(name);
    let version = |w: &str| {
        let w = w.trim_start_matches(['v', 'V']);
        w.starts_with(|c: char| c.is_ascii_digit()) && w.bytes().all(|b| b.is_ascii_digit() || b == b'.') && w.contains('.')
    };
    norm(&name.split_whitespace().filter(|w| !version(w)).collect::<Vec<_>>().join(" "))
}

fn company(name: &str) -> String {
    let words: Vec<&str> = name.split([' ', ',']).filter(|w| !["inc", "inc.", "llc", "ltd", "ltd.", "gmbh", "corporation", "corp", "corp.", "co.", "s.a.", "software"].contains(&w.to_lowercase().as_str())).collect();
    norm(&words.join(" "))
}

/// Nomes de pastas que varios programas dividem: nunca contam como sobra.
const COMMON: [&str; 22] = [
    "microsoft", "windows", "commonfiles", "google", "adobe", "temp", "packages", "programs", "nvidia", "nvidiacorporation", "intel", "amd", "data", "app", "apps", "game",
    "games", "launcher", "update", "system", "users", "java",
];

fn dirs(p: &Path) -> Vec<PathBuf> {
    fs::read_dir(p).into_iter().flatten().flatten().filter(|e| e.file_type().is_ok_and(|t| t.is_dir())).map(|e| e.path()).collect()
}

fn folder_name(p: &Path) -> String {
    norm(&p.file_name().unwrap_or_default().to_string_lossy())
}

/// A pasta "Empresa_LLC" e da "Empresa LLC".
fn of_maker(d: &Path, maker: &str) -> bool {
    company(&d.file_name().unwrap_or_default().to_string_lossy().replace('_', " ")) == maker
}

/// Pastas com exatamente o nome do programa, soltas ou dentro da pasta da empresa.
fn matches(root: &Path, g: &Gone) -> Vec<PathBuf> {
    let (name, maker) = (base_name(&g.name), company(&g.publisher));
    let own = folder_name(Path::new(&g.location));
    let hit = |n: &str| n.len() >= 3 && !COMMON.contains(&n) && (n == name.as_str() || (n == own && name.contains(n)));
    let mut out = vec![];
    for d in dirs(root) {
        let n = folder_name(&d);
        if hit(&n) {
            out.push(d);
        } else if maker.len() >= 3 && !COMMON.contains(&maker.as_str()) && fs::read_dir(&d).is_ok_and(|mut l| l.next().is_none()) && of_maker(&d, &maker) {
            out.push(d); // a pasta da empresa ficou vazia
        } else if maker.len() >= 3 && of_maker(&d, &maker) {
            // programas em .NET guardam em "Empresa_LLC\Programa.exe_Url_codigo"
            let short = |s: &Path| norm(s.file_name().unwrap_or_default().to_string_lossy().split(".exe_Url_").next().unwrap_or_default());
            out.extend(dirs(&d).into_iter().filter(|s| hit(&short(s))));
        }
    }
    out
}

/// A pasta informada pelo instalador so vale se for mesmo dele: nada de raiz de disco nem pasta do Windows.
fn own_folder(g: &Gone, win: &Path) -> Option<PathBuf> {
    let p = PathBuf::from(&g.location);
    let deep = p.components().filter(|c| matches!(c, Component::Normal(_))).count();
    let n = folder_name(&p);
    let safe = p.is_absolute() && !p.components().any(|c| c == Component::ParentDir) && deep >= 1 && !p.starts_with(win) && n.len() >= 3 && !COMMON.contains(&n.as_str());
    let base = base_name(&g.name);
    (safe && p.is_dir() && (base.contains(&n) || n.contains(&base))).then_some(p)
}

fn lower(p: &Path) -> PathBuf {
    PathBuf::from(p.to_string_lossy().to_lowercase())
}

fn find_left(gone: &[Gone], admin_roots: &[PathBuf], user_roots: &[PathBuf], alive: &[(String, PathBuf)], win: &Path) -> Vec<Left> {
    let mut out: Vec<Left> = vec![];
    for g in gone {
        // outro programa com o mesmo nome continua instalado
        if alive.iter().any(|a| a.0 == base_name(&g.name)) {
            continue;
        }
        let mut found: Vec<(PathBuf, bool)> = vec![];
        if let Some(p) = own_folder(g, win) {
            let admin = !user_roots.iter().any(|r| lower(&p).starts_with(lower(r)));
            found.push((p, admin));
        }
        for (roots, admin) in [(admin_roots, true), (user_roots, false)] {
            found.extend(roots.iter().flat_map(|r| matches(r, g)).map(|p| (p, admin)));
        }
        for (p, admin) in found {
            let low = lower(&p);
            // nunca leva junto a pasta de um programa que ficou (jogos dentro da pasta da loja, por exemplo)
            let holds = alive.iter().any(|a| lower(&a.1).starts_with(&low));
            let link = fs::symlink_metadata(&p).map_or(true, |m| m.file_type().is_symlink());
            if !holds && !link && !out.iter().any(|o| low.starts_with(lower(Path::new(&o.path)))) {
                let path = p.to_string_lossy().into_owned();
                out.push(Left { id: short_id('L', &path), size: crate::clean::size(&p), path, admin });
            }
        }
    }
    out
}

pub fn leftovers(gone: &[Gone]) -> Vec<Left> {
    if gone.is_empty() {
        return vec![];
    }
    let env = |n: &str| std::env::var_os(n).map(PathBuf::from);
    let admin: Vec<PathBuf> = ["ProgramFiles", "ProgramFiles(x86)", "ProgramData"].iter().filter_map(|n| env(n)).collect();
    let mut user: Vec<PathBuf> = ["APPDATA", "LOCALAPPDATA"].iter().filter_map(|n| env(n)).collect();
    if let (Some(h), Some(l)) = (env("USERPROFILE"), env("LOCALAPPDATA")) {
        user.extend([h.join(r"AppData\LocalLow"), l.join("Programs")]);
    }
    let alive: Vec<(String, PathBuf)> = desktop().into_iter().map(|p| (base_name(&p.name), PathBuf::from(p.location))).collect();
    let win = sys::system_dir().parent().map(Path::to_path_buf).unwrap_or_default();
    find_left(gone, &admin, &user, &alive, &win)
}

/// Manda uma pasta para a Lixeira: da para restaurar.
pub fn recycle(path: &str) -> Result<(), String> {
    let run = || -> windows::core::Result<()> {
        unsafe {
            let _ = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
            let op: IFileOperation = CoCreateInstance(&FileOperation, None, CLSCTX_ALL)?;
            op.SetOperationFlags(FOF_ALLOWUNDO | FOFX_RECYCLEONDELETE | FOF_NOCONFIRMATION | FOF_SILENT | FOF_NOERRORUI | FOF_WANTNUKEWARNING)?;
            let item: IShellItem = SHCreateItemFromParsingName(&HSTRING::from(path), None)?;
            op.DeleteItem(&item, None)?;
            op.PerformOperations()
        }
    };
    let r = run();
    if Path::new(path).exists() {
        return Err(r.err().map_or("algum arquivo está em uso".into(), |e| e.message()));
    }
    Ok(())
}

// ------------------------------------------------------------ memoria da ultima desinstalacao

static LAST: Mutex<Vec<Gone>> = Mutex::new(vec![]);

pub fn remember(gone: Vec<Gone>) {
    *LAST.lock().unwrap_or_else(|e| e.into_inner()) = gone;
}

pub fn last() -> Vec<Gone> {
    LAST.lock().unwrap_or_else(|e| e.into_inner()).clone()
}

/// O worker grava aqui, numa pasta que so administrador altera; a janela so le.
fn gone_file() -> Result<PathBuf, String> {
    Ok(sys::data_dir()?.join("log").join("desinstalados.json"))
}

pub fn write_gone(gone: &[Gone]) -> Result<(), String> {
    fs::write(gone_file()?, serde_json::to_string(gone).map_err(|e| e.to_string())?).map_err(|e| e.to_string())
}

pub fn read_gone() -> Vec<Gone> {
    gone_file().ok().and_then(|f| fs::read_to_string(f).ok()).and_then(|t| serde_json::from_str(&t).ok()).unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn picks_the_right_uninstaller() {
        const G: &str = "{23170F69-40C1-2702-2606-000001000000}";
        assert!(is_guid(G) && !is_guid("Steam App 10"));
        assert_eq!(how(G, true, None, None), Some(How::Msi(G.into())));
        assert_eq!(how("x", false, None, Some(format!("MsiExec.exe /I{G}"))), Some(How::Msi(G.into())));
        assert_eq!(how("x", false, Some(r#""C:\a\u.exe" /quiet"#.into()), Some("y".into())), Some(How::Run(r"C:\a\u.exe".into(), "/quiet".into(), true)));
        assert_eq!(how("x", false, None, Some(r#""C:\a\unins000.exe""#.into())), Some(How::Run(r"C:\a\unins000.exe".into(), "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART".into(), true)));
        assert_eq!(how("x", false, None, Some(r#""C:\S\steam.exe" steam://uninstall/10"#.into())), Some(How::Link(r"C:\S\steam.exe".into(), "steam://uninstall/10".into())));
        assert_eq!(how("x", false, None, Some(r#""C:\a\outro.exe" -u"#.into())), Some(How::Run(r"C:\a\outro.exe".into(), "-u".into(), false)));
        assert_eq!(packed(G), "96F071321C0420726260000010000000");
    }

    #[test]
    fn names() {
        assert_eq!(base_name("7-Zip 26.06 (x64 edition)"), "7zip");
        assert_eq!(base_name("Windhawk v1.7.3"), "windhawk");
        assert_eq!(company("Valve Corporation"), "valve");
        assert!(is_program(&short_id('P', "a")) && is_program(&short_id('S', "a")) && !is_program("OneDrive") && !is_program("MicrosoftCopilot"));
        assert!(is_shared("Microsoft Visual C++ 2013 Redistributable (x64)") && !is_shared("Discord"));
    }

    /// Manda uma pasta de teste para a Lixeira: cargo test lixeira -- --ignored
    #[test]
    #[ignore]
    fn lixeira() {
        let d = std::env::temp_dir().join(format!("sx-lixeira-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        std::fs::write(d.join("a.txt"), "teste do SXTh3us Tweaks").unwrap();
        super::recycle(&d.to_string_lossy()).unwrap();
        assert!(!d.exists());
        println!("{}", d.display());
    }

    #[test]
    fn leftovers_only_match_the_program() {
        let base = std::env::temp_dir().join(format!("sx-sobras-{}", std::process::id()));
        let _ = fs::remove_dir_all(&base);
        let (pf, app) = (base.join("pf"), base.join("appdata"));
        for d in ["pf/Editor Legal", "pf/Editor Legal Dois", "pf/Loja/jogos/Corrida", "pf/Microsoft", "appdata/Empresa/Editor Legal", "appdata/Empresa/Outro", "appdata/Temp"] {
            fs::create_dir_all(base.join(d)).unwrap();
        }
        fs::write(pf.join("Editor Legal").join("a.bin"), [0u8; 64]).unwrap();
        let g = |name: &str, publisher: &str, location: PathBuf| Gone { name: name.into(), publisher: publisher.into(), location: location.to_string_lossy().into_owned() };
        let win = base.join("windows");
        let find = |g: Gone, alive: &[(String, PathBuf)]| {
            let mut v: Vec<(String, bool, u64)> = find_left(&[g], &[pf.clone()], &[app.clone()], alive, &win).into_iter().map(|l| (l.path.replace(&base.to_string_lossy().into_owned(), ""), l.admin, l.size)).collect();
            v.sort();
            v
        };
        let editor = || g("Editor Legal 1.2", "Empresa Inc.", pf.join("Editor Legal"));
        assert_eq!(find(editor(), &[]), [(r"\appdata\Empresa\Editor Legal".into(), false, 0), (r"\pf\Editor Legal".into(), true, 64)]);
        for d in ["appdata/Marca_LLC", "appdata/Fabrica_Inc/Pintor.exe_Url_abc123", "appdata/Fabrica_Inc/Outro.exe_Url_abc123"] {
            fs::create_dir_all(base.join(d)).unwrap();
        }
        assert_eq!(find(g("Medidor", "Marca LLC", PathBuf::new()), &[]), [(r"\appdata\Marca_LLC".into(), false, 0)], "pasta vazia da empresa");
        assert_eq!(find(g("Pintor", "Fabrica Inc", PathBuf::new()), &[]), [(r"\appdata\Fabrica_Inc\Pintor.exe_Url_abc123".into(), false, 0)], "so a do programa");
        assert!(find(editor(), &[("editorlegal".into(), PathBuf::new())]).is_empty(), "ainda ha um com o mesmo nome");
        assert!(find(g("Loja", "", pf.join("Loja")), &[("corrida".into(), pf.join(r"Loja\jogos\Corrida"))]).is_empty(), "jogos ficam");
        assert!(find(g("Microsoft", "", pf.join("Microsoft")), &[]).is_empty() && find(g("Temp", "", app.join("Temp")), &[]).is_empty());
        assert!(find(g("Raiz", "", PathBuf::from("C:\\")), &[]).is_empty());
        fs::remove_dir_all(&base).unwrap();
    }

    /// So leitura: cargo test programas -- --ignored --nocapture
    #[test]
    #[ignore]
    fn programas() {
        for p in list() {
            println!("{} | {} | {} MB | loja={} pecas={} pergunta={} admin={} icone={}", p.name, p.publisher, p.size >> 20, p.store, p.shared, p.ask, p.admin, icons::by_id(&p.id).is_some());
        }
    }
}
