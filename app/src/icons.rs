//! Icones de programas e de apps da Loja, sempre lidos deste PC, e as janelas de abrir e salvar arquivo.

use std::path::{Path, PathBuf};
use std::sync::Mutex;
use windows::core::{w, HSTRING, PWSTR};
use windows::Win32::Foundation::{ERROR_CANCELLED, HWND, SIZE};
use windows::Win32::Graphics::Gdi::*;
use windows::Win32::System::Com::*;
use windows::Win32::UI::Shell::Common::COMDLG_FILTERSPEC;
use windows::Win32::UI::Shell::*;
use windows::Win32::UI::WindowsAndMessaging::GetForegroundWindow;

/// Troca %NOME% pelo valor da variavel de ambiente.
pub fn expand(text: &str) -> String {
    let mut out = String::new();
    let mut rest = text;
    while let Some(a) = rest.find('%') {
        out.push_str(&rest[..a]);
        rest = &rest[a + 1..];
        let value = rest.find('%').and_then(|b| std::env::var(&rest[..b]).ok().map(|v| (v, b)));
        match value {
            Some((v, b)) => {
                out.push_str(&v);
                rest = &rest[b + 1..];
            }
            None => out.push('%'),
        }
    }
    out + rest
}

/// Separa o programa do resto da linha de comando. Sem aspas, o caminho pode ter espacos.
pub fn split_command(line: &str) -> Option<(PathBuf, String)> {
    let line = expand(line.trim());
    if let Some(r) = line.strip_prefix('"') {
        let (exe, args) = r.split_once('"')?;
        return Some((exe.into(), args.trim().into()));
    }
    let low = line.to_ascii_lowercase();
    let ends: Vec<usize> = low.match_indices(".exe").map(|(i, _)| i + 4).filter(|e| low[*e..].is_empty() || low[*e..].starts_with([' ', ','])).collect();
    let end = ends.iter().find(|e| Path::new(&line[..**e]).is_file()).or(ends.first()).copied();
    match end {
        Some(e) => Some((line[..e].into(), line[e..].trim().into())),
        None => {
            let (exe, args) = line.split_once(' ').unwrap_or((&line, ""));
            (!exe.is_empty()).then(|| (exe.into(), args.trim().into()))
        }
    }
}

/// Icone como 'largura (u16) + altura (u16) + pontos RGBA'. `what` e um arquivo ou "shell:AppsFolder\...".
pub fn read(what: &str) -> Option<Vec<u8>> {
    // uma leitura por vez: varios pedidos juntos podem falhar no Windows
    static ONE: Mutex<()> = Mutex::new(());
    let _one = ONE.lock().unwrap_or_else(|e| e.into_inner());
    unsafe {
        let _ = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
        let f: IShellItemImageFactory = SHCreateItemFromParsingName(&HSTRING::from(what), None).ok()?;
        let bmp = f.GetImage(SIZE { cx: 64, cy: 64 }, SIIGBF_ICONONLY).ok()?;
        let mut b = BITMAP::default();
        GetObjectW(bmp.into(), size_of::<BITMAP>() as i32, Some(&mut b as *mut _ as *mut _));
        let (w, h) = (b.bmWidth, b.bmHeight);
        if !(1..=256).contains(&w) || !(1..=256).contains(&h) {
            let _ = DeleteObject(bmp.into());
            return None;
        }
        let mut px = vec![0u8; (w * h * 4) as usize];
        // altura negativa = linhas de cima para baixo
        let head = BITMAPINFOHEADER { biSize: size_of::<BITMAPINFOHEADER>() as u32, biWidth: w, biHeight: -h, biPlanes: 1, biBitCount: 32, ..Default::default() };
        let mut info = BITMAPINFO { bmiHeader: head, ..Default::default() };
        let dc = GetDC(None);
        let lines = GetDIBits(dc, bmp, 0, h as u32, Some(px.as_mut_ptr() as *mut _), &mut info, DIB_RGB_COLORS);
        ReleaseDC(None, dc);
        let _ = DeleteObject(bmp.into());
        if lines != h {
            return None;
        }
        // o Windows entrega BGRA ja multiplicado pela transparencia
        for p in px.chunks_exact_mut(4) {
            let a = u32::from(p[3]);
            p.swap(0, 2);
            if a > 0 && a < 255 {
                p[..3].iter_mut().for_each(|c| *c = (u32::from(*c) * 255 / a).min(255) as u8);
            }
        }
        let mut out = (w as u16).to_le_bytes().to_vec();
        out.extend((h as u16).to_le_bytes());
        out.extend(px);
        Some(out)
    }
}

static FOUND: Mutex<Vec<(String, String)>> = Mutex::new(vec![]);

/// Guarda onde esta o icone de cada item da lista: a tela pede um a um logo depois.
pub fn keep(list: impl Iterator<Item = (String, String)>) {
    let new: Vec<_> = list.collect();
    let mut all = FOUND.lock().unwrap_or_else(|e| e.into_inner());
    all.retain(|a| !new.iter().any(|n| n.0 == a.0));
    all.extend(new);
}

pub fn by_id(id: &str) -> Option<Vec<u8>> {
    let from = FOUND.lock().unwrap_or_else(|e| e.into_inner()).iter().find(|i| i.0 == id).map(|i| i.1.clone())?;
    (from.starts_with("shell:") || Path::new(&from).is_file()).then(|| read(&from))?
}

pub struct StoreApp {
    pub family: String,
    pub name: String,
    pub icon: String,
}

/// Apps da Loja que aparecem no menu Iniciar, com o nome que a pessoa ve.
pub fn store_apps() -> Vec<StoreApp> {
    let read = || -> windows::core::Result<Vec<StoreApp>> {
        let mut out: Vec<StoreApp> = vec![];
        unsafe {
            let _ = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
            let folder: IShellItem = SHCreateItemFromParsingName(w!("shell:AppsFolder"), None)?;
            let list: IEnumShellItems = folder.BindToHandler(None, &BHID_EnumItems)?;
            loop {
                let mut item = [None];
                if list.Next(&mut item, None).is_err() {
                    break;
                }
                let [Some(i)] = item else { break };
                let text = |kind| -> Option<String> {
                    let p = i.GetDisplayName(kind).ok()?;
                    let s = p.to_string().ok();
                    CoTaskMemFree(Some(p.0 as *const _));
                    s
                };
                let (Some(id), Some(name)) = (text(SIGDN_PARENTRELATIVEPARSING), text(SIGDN_NORMALDISPLAY)) else { continue };
                if let Some((family, _)) = id.split_once('!') {
                    if !out.iter().any(|a| a.family.eq_ignore_ascii_case(family)) {
                        out.push(StoreApp { family: family.into(), name, icon: format!("shell:AppsFolder\\{id}") });
                    }
                }
            }
        }
        Ok(out)
    };
    read().unwrap_or_default()
}

// ------------------------------------------------------------ abrir e salvar

/// Janela do Windows para escolher onde salvar (save = true) ou qual arquivo abrir. None = a pessoa cancelou.
fn ask_file(save: bool) -> Result<Option<PathBuf>, String> {
    let owner = unsafe { GetForegroundWindow() }.0 as isize;
    let ask = move || -> windows::core::Result<Option<PathBuf>> {
        unsafe {
            CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok()?;
            let d: IFileDialog = if save { CoCreateInstance(&FileSaveDialog, None, CLSCTX_INPROC_SERVER)? } else { CoCreateInstance(&FileOpenDialog, None, CLSCTX_INPROC_SERVER)? };
            d.SetFileTypes(&[COMDLG_FILTERSPEC { pszName: w!("SXTh3us Tweaks (*.json)"), pszSpec: w!("*.json") }])?;
            d.SetDefaultExtension(w!("json"))?;
            if save {
                d.SetFileName(w!("SXTh3us-Tweaks-escolhas.json"))?;
            }
            if let Err(e) = d.Show(Some(HWND(owner as *mut _))) {
                return if e.code() == ERROR_CANCELLED.to_hresult() { Ok(None) } else { Err(e) };
            }
            let p: PWSTR = d.GetResult()?.GetDisplayName(SIGDN_FILESYSPATH)?;
            let text = p.to_string().unwrap_or_default();
            CoTaskMemFree(Some(p.0 as *const _));
            Ok(Some(text.into()))
        }
    };
    std::thread::spawn(ask).join().map_err(|_| "a janela não abriu".to_string())?.map_err(|e| e.message())
}

const MAX_CHOICES: u64 = 256 * 1024;

fn is_choices(text: &str) -> bool {
    serde_json::from_str::<serde_json::Value>(text).is_ok_and(|v| v["app"] == "SXTh3us Tweaks")
}

/// Salva as escolhas onde a pessoa quiser. false = cancelou.
pub fn save_choices(text: &str) -> Result<bool, String> {
    if text.len() as u64 > MAX_CHOICES || !is_choices(text) {
        return Err("escolhas inválidas".into());
    }
    match ask_file(true)? {
        Some(p) => std::fs::write(p, text).map(|_| true).map_err(|e| e.to_string()),
        None => Ok(false),
    }
}

/// Le um arquivo de escolhas. A tela confere cada item antes de usar.
pub fn open_choices() -> Result<Option<String>, String> {
    const BAD: &str = "esse arquivo não é de escolhas do SXTh3us Tweaks";
    let Some(p) = ask_file(false)? else { return Ok(None) };
    if std::fs::metadata(&p).map_or(true, |m| m.len() > MAX_CHOICES) {
        return Err(BAD.into());
    }
    let text = std::fs::read_to_string(p).map_err(|_| BAD)?;
    let text = text.trim_start_matches('\u{feff}').to_string();
    if is_choices(&text) { Ok(Some(text)) } else { Err(BAD.into()) }
}

/// Numero curto e sempre igual para um nome: a tela usa ele no lugar de caminhos.
pub fn short_id(prefix: char, text: &str) -> String {
    let hash = text.to_lowercase().bytes().fold(0xcbf2_9ce4_8422_2325u64, |h, b| (h ^ u64::from(b)).wrapping_mul(0x100_0000_01b3));
    format!("{prefix}{hash:016x}")
}

/// Um icone que sempre existe, para conferir a leitura.
#[cfg(test)]
fn sample() -> String {
    crate::system::system_dir().join("notepad.exe").to_string_lossy().into_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn splits_commands() {
        let s = |l: &str| split_command(l).map(|(a, b)| (a.to_string_lossy().into_owned(), b));
        assert_eq!(s(r#""C:\A b\x.exe" -silent /y"#), Some((r"C:\A b\x.exe".into(), "-silent /y".into())));
        assert_eq!(s(r"C:\A b\x.exe --tray"), Some((r"C:\A b\x.exe".into(), "--tray".into())));
        assert_eq!(s(r"MsiExec.exe /X{1}"), Some(("MsiExec.exe".into(), "/X{1}".into())));
        assert_eq!(s(r"C:\Pasta.exe.d\y.exe"), Some((r"C:\Pasta.exe.d\y.exe".into(), String::new())));
        assert_eq!(s(""), None);
        assert!(expand("%SystemRoot%\\x").to_lowercase().ends_with("windows\\x"));
        assert_eq!(expand("100% certo"), "100% certo");
    }

    #[test]
    fn reads_an_icon() {
        let i = read(&sample()).expect("icone");
        let (w, h) = (u16::from_le_bytes([i[0], i[1]]) as usize, u16::from_le_bytes([i[2], i[3]]) as usize);
        assert_eq!(i.len(), 4 + w * h * 4);
        assert!(i[4..].iter().any(|b| *b != 0));
    }

    #[test]
    fn ids_are_safe_and_stable() {
        let a = short_id('P', r"HKLM\Teste");
        assert_eq!(a, short_id('P', r"hklm\TESTE"));
        assert!(a.len() == 17 && a.bytes().all(|b| b.is_ascii_alphanumeric()));
        assert!(is_choices(r#"{"app":"SXTh3us Tweaks"}"#) && !is_choices("{}") && !is_choices("x"));
    }
}
