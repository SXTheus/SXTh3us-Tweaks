//! Instalar programas (winget) e remover apps de fabrica.

use crate::journal::Journal;
use crate::{reg, system as sys, update};
use regex_lite::Regex;
use serde::Deserialize;
use std::collections::HashMap;
use std::path::Path;

#[derive(Deserialize)]
struct App {
    id: String,
    #[serde(rename = "match")]
    names: Vec<String>,
    url: Option<String>,
    /// peca do Windows, que nao aparece na lista de programas
    check: Option<String>,
    pkgs: Vec<Pkg>,
}

#[derive(Deserialize)]
struct Pkg {
    id: String,
    source: String,
    name: String,
    portable: Option<String>,
    folder: Option<String>,
}

#[derive(Deserialize)]
struct Removable {
    id: String,
    pkg: String,
}

fn catalog() -> Vec<App> {
    serde_json::from_str(include_str!("../ui/apps.json")).expect("apps.json invalido")
}

fn removables() -> Vec<Removable> {
    serde_json::from_str(include_str!("../ui/remove.json")).expect("remove.json invalido")
}

fn drive() -> String {
    sys::system_dir().to_string_lossy().chars().take(2).collect()
}

/// Pagina oficial de um programa que nao esta no winget.
pub fn page(id: &str) -> Option<String> {
    catalog().into_iter().find(|a| a.id == id)?.url
}

/// "yes" instalado, "part" parte dos pacotes, "no" nao instalado.
pub fn installed() -> HashMap<String, &'static str> {
    let mut names: Vec<String> = vec![];
    for root in [
        r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        r"HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall",
        r"HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall",
    ] {
        names.extend(reg::subkeys(root).iter().filter_map(|k| reg::read_text(&format!("{root}\\{k}"), "DisplayName")));
    }
    catalog()
        .into_iter()
        .map(|a| {
            if let Some(c) = &a.check {
                return (a.id, if part_here(c) { "yes" } else { "no" });
            }
            let hits = a.names.iter().filter(|m| Regex::new(&format!("(?i){m}")).is_ok_and(|r| names.iter().any(|n| r.is_match(n)))).count();
            let folder = a.pkgs.iter().filter_map(|p| p.folder.as_ref()).any(|f| Path::new(&format!("{}\\{f}", drive())).is_dir());
            let st = if folder || (hits > 0 && hits == a.names.len()) {
                "yes"
            } else if hits > 0 {
                "part"
            } else {
                "no"
            };
            (a.id, st)
        })
        .collect()
}

/// Pecas antigas que alguns jogos pedem.
fn part_here(check: &str) -> bool {
    let wow = sys::system_dir().parent().map(|w| w.join("SysWOW64")).unwrap_or_default();
    match check {
        "netfx35" => reg::read_u32(r"HKLM\SOFTWARE\Microsoft\NET Framework Setup\NDP\v3.5", "Install") == Some(1),
        // desligado, o Windows deixa no lugar um arquivo de 10 KB que nao faz nada
        "directplay" => std::fs::metadata(wow.join("dplayx.dll")).is_ok_and(|m| m.len() > 40_000),
        "directx" => ["d3dx9_43.dll", "d3dx10_43.dll", "d3dx11_43.dll", "XAudio2_7.dll", "xinput1_3.dll"].iter().all(|f| wow.join(f).exists()),
        _ => false,
    }
}

/// Recurso do proprio Windows. Devolve se precisa reiniciar.
fn enable_feature(name: &str) -> Result<bool, String> {
    let out = sys::powershell(
        "$ProgressPreference = 'SilentlyContinue'; $n = $env:SX_ARG; if (-not (Get-WindowsOptionalFeature -Online -FeatureName $n)) { throw 'Este Windows não oferece mais esse recurso.' }; \
         $r = Enable-WindowsOptionalFeature -Online -FeatureName $n -All -NoRestart -WarningAction SilentlyContinue; if ($r.RestartNeeded) { 'SX_REBOOT' }",
        name,
    )?;
    Ok(out.contains("SX_REBOOT"))
}

/// Bibliotecas antigas do DirectX, pelo instalador da Microsoft. So roda se a assinatura dela conferir.
fn install_directx() -> Result<(), String> {
    const URL: &str = "https://download.microsoft.com/download/1/7/1/1718ccc4-6315-4d8e-9543-8e28a4e18c4c/dxwebsetup.exe";
    let file = sys::data_dir()?.join("dxwebsetup.exe");
    let _ = std::fs::remove_file(&file);
    let path = file.to_string_lossy().into_owned();
    let got = update::curl().args(["-f", "--max-time", "120", "--max-filesize", "5000000", "-o", &path, URL]).status().map_err(|e| e.to_string())?;
    if !got.success() {
        return Err("não deu para baixar do site da Microsoft".into());
    }
    let signed = "$s = Get-AuthenticodeSignature -LiteralPath $env:SX_ARG; if ($s.Status -ne 'Valid' -or $s.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation(,|$)') { throw 'A assinatura da Microsoft não conferiu, então o arquivo foi descartado.' }";
    let done = sys::powershell(signed, &path).and_then(|_| sys::exit_code(&path, &["/Q".into()]));
    let _ = std::fs::remove_file(&file);
    match done? {
        _ if part_here("directx") => Ok(()),
        code => Err(format!("o instalador do DirectX parou com o código {code}")),
    }
}

/// So pede o winget se algum programa da lista vier dele.
pub fn needs_winget(ids: &[&str]) -> bool {
    catalog().iter().any(|a| ids.contains(&a.id.as_str()) && a.pkgs.iter().any(|p| !["feature", "directx"].contains(&p.source.as_str())))
}

pub fn in_factory_list(name: &str) -> bool {
    removables().iter().any(|r| like(&r.pkg, name))
}

/// Caminho do winget dentro da pasta protegida do Windows, nao o atalho da conta do usuario.
pub fn winget() -> Result<String, String> {
    let find = "$p = Get-AppxPackage Microsoft.DesktopAppInstaller | Sort-Object { [version]$_.Version } -Descending | Select-Object -First 1; \
                if (-not $p) { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe; Start-Sleep 2; $p = Get-AppxPackage Microsoft.DesktopAppInstaller | Select-Object -First 1 }; \
                $f = Join-Path $p.InstallLocation 'winget.exe'; if (Test-Path -LiteralPath $f) { [Console]::Out.Write($f) }";
    sys::powershell(find, "").ok().filter(|p| p.to_lowercase().contains("\\windowsapps\\")).ok_or_else(|| "winget".to_string())
}

#[derive(PartialEq, Debug)]
enum Winget {
    Ok,
    Already,
    Reboot,
    Fail,
}

fn read_code(code: i32) -> Winget {
    match code as u32 {
        0 => Winget::Ok,
        0x8A15_0061 | 0x8A15_002B | 0x8A15_010D => Winget::Already,
        0x8A15_0109 | 0x8A15_010A => Winget::Reboot,
        _ => Winget::Fail,
    }
}

/// Instala um programa. Devolve (ja estava instalado, precisa reiniciar).
pub fn install(id: &str, winget: &str, pt: bool) -> Result<(bool, bool), String> {
    let app = catalog().into_iter().find(|a| a.id == id && !a.pkgs.is_empty()).ok_or("programa desconhecido")?;
    let (mut already, mut reboot, mut errors) = (true, false, vec![]);
    for p in &app.pkgs {
        let special = match p.source.as_str() {
            "feature" => Some(enable_feature(&p.id)),
            "directx" => Some(install_directx().map(|_| false)),
            _ => None,
        };
        if let Some(r) = special {
            match r {
                Ok(restart) => (already, reboot) = (false, reboot || restart),
                Err(m) => errors.push(format!("{}: {m}", p.name)),
            }
            continue;
        }
        let pid = if !pt && p.id == "Mozilla.Firefox.pt-BR" { "Mozilla.Firefox" } else { &p.id };
        let mut args: Vec<String> = ["install", "--id", pid, "--exact", "--source", &p.source, "--silent", "--accept-package-agreements", "--accept-source-agreements", "--disable-interactivity"]
            .map(String::from)
            .to_vec();
        if let Some(f) = &p.folder {
            args.extend(["--location".into(), format!("{}\\{f}", drive())]);
        }
        if p.portable.is_some() {
            // pacote portatil: como administrador, o winget recusa o escopo do usuario
            args.extend(["--scope".into(), "machine".into()]);
        }
        let code = sys::exit_code(winget, &args)?;
        match read_code(code) {
            Winget::Ok => already = false,
            Winget::Already => {}
            Winget::Reboot => {
                already = false;
                reboot = true;
            }
            Winget::Fail => errors.push(format!("{}: winget 0x{:08X}", p.name, code as u32)),
        }
        if let Some(exe) = &p.portable {
            let _ = shortcut(&p.id, exe, &p.name);
        }
    }
    if errors.is_empty() { Ok((already, reboot)) } else { Err(errors.join("; ")) }
}

/// Programa portatil nao cria atalho sozinho: poe um no menu Iniciar.
fn shortcut(id: &str, exe: &str, name: &str) -> Result<String, String> {
    sys::powershell(
        "$a = $env:SX_ARG -split '\\|'; $e = Get-ChildItem -Path (Join-Path $env:ProgramFiles \"WinGet\\Packages\\$($a[0])_*\") -Recurse -Filter $a[1] -File | Select-Object -First 1; \
         if ($e) { $s = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('CommonPrograms')) \"$($a[2]).lnk\")); $s.TargetPath = $e.FullName; $s.WorkingDirectory = $e.DirectoryName; $s.Save() }",
        &format!("{id}|{exe}|{name}"),
    )
}

// ------------------------------------------------------------ apps de fabrica

/// ids dos apps de fabrica que estao neste PC.
pub fn removable_here() -> Result<Vec<String>, String> {
    let out = sys::powershell("Get-AppxPackage | Where-Object { -not $_.NonRemovable -and -not $_.IsFramework } | ForEach-Object { $_.Name }", "")?;
    let names: Vec<&str> = out.lines().map(str::trim).collect();
    let mut found: Vec<String> = removables().into_iter().filter(|r| names.iter().any(|n| like(&r.pkg, n))).map(|r| r.id).collect();
    if one_drive_here() {
        found.push("OneDrive".into());
    }
    Ok(found)
}

fn one_drive_here() -> bool {
    std::env::var("LOCALAPPDATA").is_ok_and(|l| Path::new(&l).join(r"Microsoft\OneDrive\OneDrive.exe").exists())
        || std::env::var("ProgramFiles").is_ok_and(|l| Path::new(&l).join(r"Microsoft OneDrive\OneDrive.exe").exists())
}

/// Compara como o -like do PowerShell (so com *), sem diferenciar maiusculas.
fn like(pattern: &str, name: &str) -> bool {
    let rx: Vec<String> = pattern.split('*').map(regex_lite::escape).collect();
    Regex::new(&format!("(?i)^{}$", rx.join(".*"))).is_ok_and(|r| r.is_match(name))
}

/// So conta como erro se o app nao saiu. A lista de apps que voltam em contas novas e um extra: ha Windows que
/// nega essa leitura, e o -AllUsers ja cuida dela.
const REMOVE_APPX: &str = "$n = $env:SX_ARG; $err = $null; \
     foreach ($p in @(Get-AppxPackage -AllUsers -Name $n | Where-Object { -not $_.NonRemovable })) { try { Remove-AppxPackage -Package $p.PackageFullName -AllUsers } catch { try { Remove-AppxPackage -Package $p.PackageFullName } catch { $err = $_ } } }; \
     try { foreach ($p in @(Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -like $n })) { Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName | Out-Null } } catch { }; \
     if ($err) { throw $err }";

pub fn remove(id: &str, sid: &str, j: &mut Journal) -> Result<(), String> {
    if id == "OneDrive" {
        return remove_one_drive(sid, j);
    }
    let r = removables().into_iter().find(|r| r.id == id).ok_or("app desconhecido")?;
    sys::powershell(REMOVE_APPX, &r.pkg)?;
    if id == "MicrosoftXboxGamingOverlay" {
        // sem a Game Bar, jogos abrem um aviso "precisa de um app": aponta os links para um programa inofensivo
        for p in ["ms-gamingoverlay", "ms-gamebar", "ms-gamebarservices"] {
            let k = reg::user_path(&format!("HKCU\\Software\\Classes\\{p}"), sid);
            reg::set(j, &k, "", &reg::text(&format!("URL:{p}")))?;
            reg::set(j, &k, "URL Protocol", &reg::text(""))?;
            reg::set(j, &k, "NoOpenWith", &reg::text(""))?;
            let cmd = format!("\"{}\"", sys::system_dir().join("systray.exe").display());
            reg::set(j, &format!("{k}\\shell\\open\\command"), "", &reg::text(&cmd))?;
        }
    }
    Ok(())
}

/// Os arquivos do usuario ficam na pasta; so o programa sai.
fn remove_one_drive(sid: &str, j: &mut Journal) -> Result<(), String> {
    let _ = sys::run("taskkill.exe", &["/f", "/im", "OneDrive.exe"]);
    let w = winget()?;
    let args = ["uninstall", "--id", "Microsoft.OneDrive", "--exact", "--silent", "--accept-source-agreements", "--disable-interactivity"].map(String::from);
    let code = sys::exit_code(&w, &args)?;
    // 0x8A150014 = nao estava instalado
    if !matches!(code as u32, 0 | 0x8A15_0014) {
        return Err(format!("OneDrive: winget 0x{:08X}", code as u32));
    }
    reg::set(j, r"HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive", "DisableFileSyncNGSC", &reg::dword(1))?;
    let pin = reg::user_path(r"HKCU\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}", sid);
    reg::set(j, &pin, "System.IsPinnedToNameSpaceTree", &reg::dword(0))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Os comandos do Windows sao trocados por funcoes de mentira: nada e removido.
    #[test]
    fn removal_only_fails_when_the_app_stays() {
        let fake = |remove: &str, list: &str| {
            let script = format!(
                "function Get-AppxPackage {{ [pscustomobject]@{{ NonRemovable = $false; PackageFullName = 'teste' }} }}; \
                 function Remove-AppxPackage {{ {remove} }}; function Get-AppxProvisionedPackage {{ {list} }}; function Remove-AppxProvisionedPackage {{ }}; {REMOVE_APPX}"
            );
            sys::powershell(&script, "teste")
        };
        assert!(fake("", "").is_ok());
        assert!(fake("", "throw 'Acesso negado.'").is_ok());
        assert_eq!(fake("throw 'em uso'", "").unwrap_err(), "em uso");
        assert_eq!(fake("throw 'em uso'", "throw 'Acesso negado.'").unwrap_err(), "em uso");
    }

    #[test]
    fn catalogs_are_valid() {
        for a in catalog() {
            assert!(a.id.bytes().all(|b| b.is_ascii_alphanumeric()));
            for p in &a.pkgs {
                assert!(["winget", "msstore", "feature", "directx"].contains(&p.source.as_str()), "{}", p.source);
            }
            assert!(!a.pkgs.is_empty() || a.url.as_deref().is_some_and(|u| u.starts_with("https://")), "{}", a.id);
            for m in &a.names {
                assert!(Regex::new(&format!("(?i){m}")).is_ok(), "{m}");
            }
        }
        let ids: std::collections::HashSet<_> = removables().into_iter().map(|r| r.id).collect();
        assert_eq!(ids.len(), removables().len());
    }

    #[test]
    fn game_parts_do_not_need_winget() {
        assert!(!needs_winget(&["DirectPlay", "NetFx35", "DirectX"]) && needs_winget(&["DirectPlay", "VcRedist"]));
        assert!(in_factory_list("Microsoft.Todos") && !in_factory_list("Empresa.App"));
    }

    #[test]
    fn wildcards() {
        assert!(like("king.com.*", "king.com.CandyCrushSaga"));
        assert!(like("*Spotify*", "SpotifyAB.SpotifyMusic"));
        assert!(!like("Microsoft.Todos", "Microsoft.TodosX"));
        assert!(!like("king.com.*", "kingXcom.a"));
    }

    #[test]
    fn winget_codes() {
        assert_eq!(read_code(0), Winget::Ok);
        assert_eq!(read_code(0x8A15002Bu32 as i32), Winget::Already);
        assert_eq!(read_code(1), Winget::Fail);
    }

    /// So leitura: cargo test inventario -- --ignored --nocapture
    #[test]
    #[ignore]
    fn inventario() {
        println!("WINGET {:?}", winget().map(|p| p.len() > 10));
        let mut i: Vec<_> = installed().into_iter().filter(|x| x.1 != "no").collect();
        i.sort();
        println!("INSTALADOS {i:?}");
        println!("REMOVIVEIS {:?}", removable_here());
        println!("LIMPEZA {:?}", crate::clean::measure());
    }
}
