//! Aparencia do Windows: so mexe na conta do usuario, sem administrador.
//! Tem um diario proprio em %LOCALAPPDATA%\SXTh3us, que so sabe voltar chaves de aparencia.

use crate::journal::{Journal, Line, Undo};
use crate::{reg, system as sys};
use serde::Serialize;
use std::fs;
use std::path::PathBuf;

const PERSONALIZE: &str = r"HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
const ACCENT: &str = r"HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent";
const DWM: &str = r"HKCU\Software\Microsoft\Windows\DWM";
const DESKTOP: &str = r"HKCU\Control Panel\Desktop";

#[derive(Serialize)]
pub struct Look {
    dark: bool,
    transparency: bool,
    accent: Option<String>,
    /// cor na barra de tarefas e no Iniciar / nas bordas das janelas
    bar: bool,
    title: bool,
    can_undo: bool,
}

fn journal_file() -> Result<PathBuf, String> {
    let dir = PathBuf::from(std::env::var_os("LOCALAPPDATA").ok_or("LOCALAPPDATA")?).join("SXTh3us");
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    Ok(dir.join("aparencia.jsonl"))
}

fn on(path: &str, name: &str, default: bool) -> bool {
    reg::read_u32(path, name).map_or(default, |v| v != 0)
}

pub fn read() -> Look {
    Look {
        dark: !on(PERSONALIZE, "AppsUseLightTheme", true),
        transparency: on(PERSONALIZE, "EnableTransparency", true),
        accent: reg::read_u32(DWM, "AccentColor").map(|c| format!("#{:02x}{:02x}{:02x}", c & 255, c >> 8 & 255, c >> 16 & 255)),
        bar: on(PERSONALIZE, "ColorPrevalence", false),
        title: on(DWM, "ColorPrevalence", false),
        can_undo: journal_file().is_ok_and(|f| f.exists()),
    }
}

fn change(f: impl FnOnce(&mut Journal) -> Result<(), String>) -> Result<(), String> {
    let mut j = Journal::resume(&journal_file()?).map_err(|e| e.to_string())?;
    let r = f(&mut j);
    sys::broadcast("ImmersiveColorSet");
    r
}

pub fn set_dark(dark: bool) -> Result<(), String> {
    change(|j| {
        for n in ["AppsUseLightTheme", "SystemUsesLightTheme"] {
            reg::set(j, PERSONALIZE, n, &reg::dword(u32::from(!dark)))?;
        }
        Ok(())
    })
}

pub fn set_transparency(v: bool) -> Result<(), String> {
    change(|j| reg::set(j, PERSONALIZE, "EnableTransparency", &reg::dword(v.into())))
}

fn mix(c: [u8; 3], with: u8, part: f32) -> [u8; 3] {
    c.map(|v| (f32::from(v) + (f32::from(with) - f32::from(v)) * part).round() as u8)
}

fn parse_hex(hex: &str) -> Option<[u8; 3]> {
    let h = hex.strip_prefix('#').filter(|h| h.len() == 6 && h.is_ascii())?;
    let n = u32::from_str_radix(h, 16).ok()?;
    Some([(n >> 16) as u8, (n >> 8) as u8, n as u8])
}

/// O Windows guarda 7 tons (do claro ao escuro) e um oitavo fixo.
fn palette(c: [u8; 3]) -> Vec<u8> {
    [mix(c, 255, 0.66), mix(c, 255, 0.44), mix(c, 255, 0.22), c, mix(c, 0, 0.2), mix(c, 0, 0.42), mix(c, 0, 0.62), [0xF7, 0x63, 0x0C]]
        .iter()
        .flat_map(|t| [t[0], t[1], t[2], 0])
        .collect()
}

pub fn set_accent(hex: &str, bar: bool, title: bool) -> Result<(), String> {
    let c = parse_hex(hex).ok_or("cor inválida")?;
    let abgr = |c: [u8; 3]| u32::from_le_bytes([c[0], c[1], c[2], 0xFF]);
    let argb = u32::from_le_bytes([c[2], c[1], c[0], 0xC4]);
    change(|j| {
        reg::set(j, ACCENT, "AccentPalette", &reg::binary(&palette(c)))?;
        reg::set(j, ACCENT, "AccentColorMenu", &reg::dword(abgr(c)))?;
        reg::set(j, ACCENT, "StartColorMenu", &reg::dword(abgr(mix(c, 0, 0.2))))?;
        reg::set(j, DWM, "AccentColor", &reg::dword(abgr(c)))?;
        reg::set(j, DWM, "ColorizationColor", &reg::dword(argb))?;
        reg::set(j, DWM, "ColorizationAfterglow", &reg::dword(argb))?;
        reg::set(j, DWM, "ColorPrevalence", &reg::dword(title.into()))?;
        reg::set(j, PERSONALIZE, "ColorPrevalence", &reg::dword(bar.into()))?;
        reg::set(j, DESKTOP, "AutoColorization", &reg::dword(0))
    })
}

pub fn set_wallpaper(png: &[u8]) -> Result<(), String> {
    if !png.starts_with(b"\x89PNG\r\n\x1a\n") || png.len() > 80 << 20 {
        return Err("imagem inválida".into());
    }
    let dir = sys::pictures_dir()?.join("SXTh3us");
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    // nome novo a cada vez: o Windows ignora a troca quando o caminho e o mesmo
    let stamp = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
    let file = dir.join(format!("papel-de-parede-{stamp}.png"));
    fs::write(&file, png).map_err(|e| e.to_string())?;
    change(|j| {
        let old = reg::read_text(DESKTOP, "WallPaper").unwrap_or_default();
        j.add(Undo::Wallpaper { path: old })?;
        reg::set(j, DESKTOP, "WallpaperStyle", &reg::text("10"))?;
        reg::set(j, DESKTOP, "TileWallpaper", &reg::text("0"))?;
        sys::set_wallpaper(&file.to_string_lossy())
    })
}

/// Volta tudo desta tela ao que era antes da primeira mudanca.
pub fn undo() -> Result<(), String> {
    let file = journal_file()?;
    let text = fs::read_to_string(&file).unwrap_or_default();
    let mine = |p: &str| [PERSONALIZE, ACCENT, DWM, DESKTOP].contains(&p);
    let lines: Vec<Line> = text.lines().filter_map(|l| serde_json::from_str(l).ok()).collect();
    let mut errors = vec![];
    for l in lines.iter().rev() {
        let r = match &l.undo {
            Undo::Reg { path, name, old } if mine(path) => reg::restore(path, name, old),
            Undo::Wallpaper { .. } => Ok(()), // por ultimo, depois do estilo
            _ => Ok(()),
        };
        errors.extend(r.err());
    }
    for l in &lines {
        if let Undo::Wallpaper { path } = &l.undo {
            errors.extend(sys::set_wallpaper(path).err());
        }
    }
    sys::broadcast("ImmersiveColorSet");
    if errors.is_empty() { fs::remove_file(&file).map_err(|e| e.to_string()) } else { Err(errors.join("; ")) }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn colors() {
        assert_eq!(parse_hex("#0078d4"), Some([0, 0x78, 0xd4]));
        assert_eq!(parse_hex("#xyz"), None);
        assert_eq!(parse_hex("#ação"), None);
        let p = palette([0, 0x78, 0xd4]);
        assert_eq!(p.len(), 32);
        assert_eq!(p[12..15], [0, 0x78, 0xd4]);
    }
}
