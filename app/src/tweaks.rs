//! O que cada ajuste muda. A tabela de registro, servicos e tarefas fica em tweaks.json;
//! aqui ficam o estado atual, os itens com logica propria e o desfazer.

use crate::journal::{Journal, Undo};
use crate::system as sys;
use crate::{hardware, reg};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::Path;
use windows::core::HSTRING;
use windows::Win32::Storage::FileSystem::GetDiskFreeSpaceExW;

const MEMORY: &str = r"HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management";
const DIRECTX: &str = r"HKCU\Software\Microsoft\DirectX\UserGpuPreferences";
const DESKTOP: &str = r"HKCU\Control Panel\Desktop";
const NIC_KEYS: [&str; 13] = [
    "*EEE", "EEE", "AdvancedEEE", "EnableGreenEthernet", "GreenEthernet", "PowerSavingMode", "GigaLite", "AutoDisableGigabit",
    "EEELinkAdvertisement", "ReduceSpeedOnPowerDown", "SipsEnabled", "ULPMode", "*SelectiveSuspend",
];

#[derive(Deserialize)]
#[serde(untagged)]
enum Val {
    Num(u32),
    Text(String),
}

#[derive(Deserialize, Default)]
#[serde(default)]
pub struct Def {
    reg: Vec<(String, String, Val)>,
    svc: Vec<String>,
    tasks: Vec<String>,
    need: Option<String>,
    pub explorer: bool,
    pub reboot: bool,
}

#[derive(Serialize, Clone, Copy, PartialEq, Debug)]
#[serde(rename_all = "lowercase")]
pub enum State {
    On,
    Off,
    Na,
    Unknown,
}

/// Pagina oficial de um ajuste, tirada do catalogo.
pub fn source(id: &str) -> Option<String> {
    let list: Vec<serde_json::Value> = serde_json::from_str(include_str!("../ui/catalog.json")).ok()?;
    list.iter().find(|c| c["id"] == id)?["src"].as_str().filter(|u| u.starts_with("https://")).map(String::from)
}

pub struct Engine {
    defs: HashMap<String, Def>,
    sid: String,
    tasks: Option<sys::Tasks>,
}

/// Resultado de um ajuste aplicado.
#[derive(Default)]
pub struct Done {
    pub reboot: bool,
    /// tarefas que o Windows protege e nao deixou desativar
    pub kept: u32,
}

impl Engine {
    pub fn new(sid: String) -> Self {
        let defs = serde_json::from_str(include_str!("tweaks.json")).expect("tweaks.json invalido");
        Self { defs, sid, tasks: sys::Tasks::open().ok() }
    }

    pub fn def(&self, id: &str) -> Option<&Def> {
        self.defs.get(id)
    }

    pub fn ids(&self) -> impl Iterator<Item = &String> {
        self.defs.keys()
    }

    fn path(&self, p: &str) -> String {
        reg::user_path(p, &self.sid)
    }

    pub fn state(&self, id: &str) -> State {
        let Some(d) = self.defs.get(id) else { return State::Unknown };
        if d.need.as_deref().is_some_and(|n| !available(n)) {
            return State::Na;
        }
        let yes = |b: bool| if b { State::On } else { State::Off };
        match id {
            "PowerPlan" => return yes(power_plan_ok()),
            "WindowedGames" => return yes(reg::read_text(&self.path(DIRECTX), "DirectXUserGlobalSettings").is_some_and(|v| v.contains("SwapEffectUpgradeEnable=1"))),
            "Pagefile" => return yes(pagefile_ok()),
            "MemCompression" => return yes(!sys::process_running("Memory Compression")),
            "OptimizeDrive" => return State::Unknown,
            "NicPower" => {
                let list = nic_options();
                return if list.is_empty() { State::Na } else { yes(list.iter().all(|o| o.value == "0")) };
            }
            "WifiPower" => return match sys::active_scheme().ok().and_then(|g| sys::power_value(&g, &sys::WIFI_SAVING)) {
                Some(v) => yes(v == 0),
                None => State::Na,
            },
            "UsbHidPower" => {
                let keys = usb_keys();
                return if keys.is_empty() { State::Na } else { yes(keys.iter().all(|k| reg::read_u32(k, "EnhancedPowerManagementEnabled") == Some(0))) };
            }
            _ => {}
        }
        let mut checked = !d.reg.is_empty();
        for (p, n, v) in &d.reg {
            let ok = match v {
                Val::Num(x) => reg::read_u32(&self.path(p), n) == Some(*x),
                Val::Text(x) => reg::read_text(&self.path(p), n).as_ref() == Some(x),
            };
            if !ok {
                return State::Off;
            }
        }
        for start in d.svc.iter().filter_map(|s| sys::service_start(s)) {
            checked = true;
            if start != 4 {
                return State::Off;
            }
        }
        if let Some(t) = &self.tasks {
            for enabled in d.tasks.iter().flat_map(|s| t.states(s)) {
                checked = true;
                if enabled {
                    return State::Off;
                }
            }
        }
        if checked { State::On } else { State::Na }
    }

    pub fn apply(&self, id: &str, j: &mut Journal) -> Result<Done, String> {
        let d = self.defs.get(id).ok_or("ajuste desconhecido")?;
        let mut done = Done { reboot: d.reboot, kept: 0 };
        for (p, n, v) in &d.reg {
            let value = match v {
                Val::Num(x) => reg::dword(*x),
                Val::Text(x) => reg::text(x),
            };
            reg::set(j, &self.path(p), n, &value)?;
        }
        for s in &d.svc {
            done.reboot |= sys::disable_service(j, s)?;
        }
        if !d.tasks.is_empty() {
            let t = self.tasks.as_ref().ok_or("o Agendador de Tarefas não respondeu")?;
            for s in &d.tasks {
                done.kept += t.disable(j, s)?;
            }
        }
        match id {
            "PowerPlan" => power_plan(j)?,
            "WindowedGames" => {
                let p = self.path(DIRECTX);
                let cur = reg::read_text(&p, "DirectXUserGlobalSettings").unwrap_or_default();
                reg::set(j, &p, "DirectXUserGlobalSettings", &reg::text(&with_flip_model(&cur)))?;
            }
            "Pagefile" => pagefile(j)?,
            "MemCompression" => {
                j.add(Undo::MemCompression)?;
                mem_compression(false)?;
            }
            "OptimizeDrive" => {
                sys::run("defrag.exe", &[&system_drive(), "/O"])?;
            }
            "NicPower" => {
                for o in nic_options() {
                    if o.value != "0" {
                        reg::set(j, &o.key, o.name, &reg::text("0"))?;
                    }
                }
            }
            "WifiPower" => {
                let g = sys::active_scheme()?;
                sys::set_power(j, &g, &sys::WIFI_SAVING, 0)?;
                sys::set_scheme(&g)?;
            }
            "UsbHidPower" => usb_power(j)?,
            "MouseAccel" => sys::mouse_params(0, 0, 0),
            "WindowsUx" => {
                sys::drag_full_windows();
                sys::menu_no_delay();
            }
            "VisualFx" => {
                let mask = [0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00];
                reg::set(j, &self.path(DESKTOP), "UserPreferencesMask", &reg::binary(&mask))?;
                sys::animations(false);
                sys::broadcast("ImmersiveColorSet");
            }
            "DevTelemetry" => sys::broadcast("Environment"),
            _ => {}
        }
        Ok(done)
    }

    /// Ajustes que sabemos devolver ao padrao do Windows mesmo quando nao foi este app que ligou.
    /// Ficam de fora os que dependem do aparelho (HAGS, USB, Wi-Fi) e os de limpeza e aparencia.
    pub fn can_reset(&self, id: &str) -> bool {
        match id {
            "MouseAccel" | "NotificationsOff" | "SysMain" | "MemCompression" | "PowerThrottling" | "SearchIndexOff" | "BackgroundApps" | "VisualFx" | "Pagefile" => true,
            "AppsAi" | "OfficeAi" | "EdgeAi" | "ChromeAi" | "UsePrinter" | "UseShare" => true,
            "NicPower" => nic_options().iter().any(|o| !o.default.is_empty() && o.default != "0"),
            // com outro plano ativo, foi a pessoa que mudou as opcoes dele: nao da para saber como eram
            "PowerPlan" => sys::active_scheme().is_ok_and(|g| g == sys::HIGH_PERFORMANCE),
            _ => false,
        }
    }

    /// Devolve o ajuste ao padrao do Windows, guardando no diario como estava.
    pub fn reset(&self, id: &str, j: &mut Journal) -> Result<(), String> {
        const PREFETCH: &str = r"HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters";
        if !self.can_reset(id) {
            return Err("este ajuste não tem um padrão único para voltar".into());
        }
        match id {
            "PowerPlan" => {
                j.add(Undo::Scheme { guid: sys::guid_text(&sys::HIGH_PERFORMANCE) })?;
                sys::set_scheme(&sys::BALANCED)?;
            }
            "MouseAccel" => {
                let p = self.path(r"HKCU\Control Panel\Mouse");
                for (n, v) in [("MouseSpeed", "1"), ("MouseThreshold1", "6"), ("MouseThreshold2", "10")] {
                    reg::set(j, &p, n, &reg::text(v))?;
                }
                sys::mouse_params(6, 10, 1);
            }
            "SysMain" => {
                for n in ["EnablePrefetcher", "EnableSuperfetch"] {
                    reg::set(j, PREFETCH, n, &reg::dword(3))?;
                }
                sys::enable_service(j, "SysMain", 2, false)?;
            }
            "MemCompression" => {
                j.add(Undo::MemCompressionOff)?;
                mem_compression(true)?;
            }
            "UsePrinter" | "UseShare" => {
                for s in &self.defs[id].svc {
                    let auto = ["Spooler", "LanmanServer"].contains(&s.as_str());
                    sys::enable_service(j, s, if auto { 2 } else { 3 }, false)?;
                }
            }
            "SearchIndexOff" => sys::enable_service(j, "WSearch", 2, true)?,
            "Pagefile" => {
                let cur = reg::read_multi(MEMORY, "PagingFiles").unwrap_or_default();
                reg::set(j, MEMORY, "PagingFiles", &reg::multi(&pagefile_auto(&cur, &system_drive())))?;
            }
            "NicPower" => {
                for o in nic_options().iter().filter(|o| !o.default.is_empty()) {
                    reg::set(j, &o.key, o.name, &reg::text(&o.default))?;
                }
            }
            "VisualFx" => {
                for (p, n, v) in &self.defs[id].reg {
                    let value = match (n.as_str(), v) {
                        ("VisualFXSetting" | "IconsOnly", _) => reg::dword(0),
                        (_, Val::Text(_)) => reg::text("1"),
                        _ => reg::dword(1),
                    };
                    reg::set(j, &self.path(p), n, &value)?;
                }
                let mask = [0x9E, 0x1E, 0x07, 0x80, 0x12, 0x00, 0x00, 0x00];
                reg::set(j, &self.path(DESKTOP), "UserPreferencesMask", &reg::binary(&mask))?;
                sys::animations(true);
                sys::broadcast("ImmersiveColorSet");
            }
            // nos demais o padrao e a politica nao existir
            _ => {
                for (p, n, _) in &self.defs[id].reg {
                    reg::unset(j, &self.path(p), n)?;
                }
            }
        }
        Ok(())
    }

    pub fn undo(&self, u: &Undo) -> Result<(), String> {
        match u {
            Undo::Reg { path, name, old } => reg::restore(path, name, old),
            Undo::Key { path } => reg::remove_if_empty(path),
            Undo::Svc { name, start, delayed } => sys::restore_service(name, *start, *delayed),
            Undo::Task { path } => self.tasks.as_ref().ok_or("o Agendador de Tarefas não respondeu")?.enable(path),
            Undo::Power { scheme, sub, setting, value } => sys::restore_power(scheme, sub, setting, *value),
            Undo::Scheme { guid } => sys::restore_scheme(guid),
            Undo::Hibernate => sys::run("powercfg.exe", &["/hibernate", "on"]).map(drop),
            Undo::MemCompression => mem_compression(true),
            Undo::MemCompressionOff => mem_compression(false),
            Undo::Dns { guid, servers } => crate::dns::restore(guid, servers),
            Undo::Wallpaper { path } => sys::set_wallpaper(path),
            Undo::UsbPower { instance } => sys::powershell(
                "Get-CimInstance -Namespace root\\wmi -ClassName MSPower_DeviceEnable | Where-Object { $_.InstanceName -eq $env:SX_ARG } | ForEach-Object { Set-CimInstance -InputObject $_ -Property @{ Enable = $true } }",
                instance,
            )
            .map(drop),
        }
    }

    /// Depois de desfazer, faz o Windows reler o que so le ao entrar.
    pub fn refresh_after_undo(&self) {
        let p = self.path(r"HKCU\Control Panel\Mouse");
        let n = |name| reg::read_text(&p, name).and_then(|v| v.parse().ok());
        if let (Some(a), Some(b), Some(c)) = (n("MouseThreshold1"), n("MouseThreshold2"), n("MouseSpeed")) {
            sys::mouse_params(a, b, c);
        }
        sys::broadcast("ImmersiveColorSet");
        sys::broadcast("Environment");
    }
}

// ------------------------------------------------------------ o que existe neste PC

fn available(need: &str) -> bool {
    let env = |n: &str| std::env::var(n).unwrap_or_default();
    let roots = [env("ProgramFiles"), env("ProgramFiles(x86)"), env("LOCALAPPDATA")];
    let file = |rel: &str| roots.iter().any(|r| !r.is_empty() && Path::new(r).join(rel).exists());
    match need {
        "chrome" => file(r"Google\Chrome\Application\chrome.exe"),
        "brave" => file(r"BraveSoftware\Brave-Browser\Application\brave.exe"),
        "firefox" => file(r"Mozilla Firefox\firefox.exe"),
        "office" => {
            reg::exists(r"HKLM\SOFTWARE\Microsoft\Office\ClickToRun\Configuration")
                || reg::exists(r"HKLM\SOFTWARE\Microsoft\Office\16.0\Common\InstallRoot")
                || file(r"Microsoft Office\root\Office16")
        }
        "nvidia" => hardware::has_nvidia(),
        "ethernet" => !sys::net_adapters(14).is_empty(),
        "wifi" => !sys::net_adapters(9).is_empty(),
        _ => true,
    }
}

// ------------------------------------------------------------ energia

/// Ryzen X3D com 2 CCDs: o driver da AMD precisa do plano Equilibrado e do estacionamento de nucleos.
fn dual_ccd_x3d(cpu: &str) -> bool {
    ["7900X3D", "7950X3D", "9900X3D", "9950X3D"].iter().any(|m| cpu.contains(m))
}

fn hibernate_on() -> bool {
    reg::read_u32(r"HKLM\SYSTEM\CurrentControlSet\Control\Power", "HibernateEnabled") == Some(1)
}

fn power_plan_ok() -> bool {
    let Ok(g) = sys::active_scheme() else { return false };
    let laptop = hardware::has_battery();
    let zero = |s| sys::power_value(&g, s).is_none_or(|v| v == 0);
    let full = || sys::CPU_FULL.iter().all(|(s, want)| sys::power_value(&g, s).is_none_or(|v| v == *want));
    zero(&sys::SCREEN_OFF)
        && zero(&sys::SLEEP)
        && (laptop || (!hibernate_on() && ((g == sys::HIGH_PERFORMANCE && full()) || dual_ccd_x3d(&hardware::cpu()))))
}

fn power_plan(j: &mut Journal) -> Result<(), String> {
    let laptop = hardware::has_battery();
    let mut g = sys::active_scheme()?;
    if !laptop && !dual_ccd_x3d(&hardware::cpu()) {
        if g != sys::HIGH_PERFORMANCE {
            j.add(Undo::Scheme { guid: sys::guid_text(&g) })?;
            if sys::set_scheme(&sys::HIGH_PERFORMANCE).is_err() {
                // algumas instalacoes nao trazem o plano: recria a partir do modelo do Windows
                let hp = sys::guid_text(&sys::HIGH_PERFORMANCE);
                let _ = sys::run("powercfg.exe", &["-duplicatescheme", &hp, &hp]);
                let _ = sys::set_scheme(&sys::HIGH_PERFORMANCE);
            }
            g = sys::active_scheme()?;
        }
        sys::set_power(j, &g, &sys::CORE_PARKING_MIN, 100)?;
        for (s, v) in &sys::CPU_FULL {
            sys::set_power(j, &g, s, *v)?;
        }
    }
    for s in [sys::SCREEN_OFF, sys::SLEEP, sys::HIBERNATE_AFTER, sys::DISK_OFF, sys::USB_SUSPEND, sys::PCIE_ASPM] {
        sys::set_power(j, &g, &s, 0)?;
    }
    sys::set_scheme(&g)?;
    // no notebook a hibernacao fica: ela salva o trabalho quando a bateria acaba
    if !laptop && hibernate_on() {
        j.add(Undo::Hibernate)?;
        sys::run("powercfg.exe", &["/hibernate", "off"])?;
    }
    Ok(())
}

// ------------------------------------------------------------ memoria virtual

fn system_drive() -> String {
    sys::system_dir().to_string_lossy().chars().take(2).collect()
}

fn pagefile_target_gb(ram_gb: u32) -> u32 {
    match ram_gb {
        0..=16 => 32,
        17..=32 => 24,
        _ => 16,
    }
}

/// Tamanho que cabe deixando 15 GB livres; None = nao mexer.
fn pagefile_fit(want: u32, free_gb: u64) -> Option<u32> {
    let mut size = want;
    while size > 8 && free_gb < u64::from(size) + 15 {
        size -= 8;
    }
    (free_gb >= u64::from(size) + 15).then_some(size)
}

/// Troca so a linha do disco do sistema; `?:` e o modo automatico do Windows.
fn pagefile_lines(cur: &[String], drive: &str, gb: u32) -> Vec<String> {
    let mut out: Vec<String> = cur
        .iter()
        .filter(|l| !l.trim().is_empty() && !l.starts_with("?:") && !l.to_lowercase().starts_with(&drive.to_lowercase()))
        .cloned()
        .collect();
    out.insert(0, format!("{drive}\\pagefile.sys {} {}", gb * 1024, gb * 1536));
    out
}

/// Tamanho automatico no disco do sistema, sem mexer nos outros discos.
fn pagefile_auto(cur: &[String], drive: &str) -> Vec<String> {
    let mut out = pagefile_lines(cur, drive, 0);
    out[0] = if out.len() == 1 { "?:\\pagefile.sys".into() } else { format!("{drive}\\pagefile.sys 0 0") };
    out
}

fn pagefile_ok() -> bool {
    let drive = system_drive().to_lowercase();
    let want = pagefile_target_gb(hardware::ram_gb()) * 1024;
    let lines = reg::read_multi(MEMORY, "PagingFiles").unwrap_or_default();
    lines.iter().filter(|l| l.to_lowercase().starts_with(&drive)).any(|l| {
        let init: u32 = l.split_whitespace().nth(1).and_then(|n| n.parse().ok()).unwrap_or(0);
        init + 8 * 1024 >= want && init <= want
    })
}

fn pagefile(j: &mut Journal) -> Result<(), String> {
    let drive = system_drive();
    let mut free = 0u64;
    unsafe { GetDiskFreeSpaceExW(&HSTRING::from(format!("{drive}\\")), None, None, Some(&mut free)) }.map_err(|e| e.message())?;
    free += std::fs::metadata(format!("{drive}\\pagefile.sys")).map_or(0, |m| m.len());
    let size = pagefile_fit(pagefile_target_gb(hardware::ram_gb()), free >> 30).ok_or("pouco espaço livre no disco do Windows")?;
    let cur = reg::read_multi(MEMORY, "PagingFiles").unwrap_or_default();
    reg::set(j, MEMORY, "PagingFiles", &reg::multi(&pagefile_lines(&cur, &drive, size)))
}

/// Os comandos do Windows para isso exigem o servico SysMain ligado.
fn mem_compression(on: bool) -> Result<(), String> {
    let verb = if on { "Enable-MMAgent" } else { "Disable-MMAgent" };
    sys::powershell(
        &format!(
            "$s = Get-Service SysMain; $old = $null; if ($s.Status -ne 'Running') {{ $old = [string]$s.StartType; Set-Service SysMain -StartupType Manual; Start-Service SysMain }}; \
             try {{ {verb} -MemoryCompression | Out-Null }} finally {{ if ($old) {{ Stop-Service SysMain -Force -ErrorAction SilentlyContinue; Set-Service SysMain -StartupType $old }} }}"
        ),
        "",
    )
    .map(drop)
}

// ------------------------------------------------------------ rede, USB e jogos

struct NicOption {
    key: String,
    name: &'static str,
    value: String,
    default: String,
}

/// As economias de energia que a placa de cabo realmente oferece.
fn nic_options() -> Vec<NicOption> {
    let mut out = vec![];
    for key in sys::net_adapters(14) {
        for name in NIC_KEYS {
            let param = format!("{key}\\Ndi\\Params\\{name}");
            let valid = reg::value_names(&format!("{param}\\enum"));
            if reg::read_text(&param, "ParamDesc").is_none() || !(valid.is_empty() || valid.iter().any(|v| v == "0")) {
                continue;
            }
            let default = reg::read_text(&param, "default").unwrap_or_default();
            let value = reg::read_text(&key, name).unwrap_or_else(|| default.clone());
            out.push(NicOption { key: key.clone(), name, value, default });
        }
    }
    out
}

fn usb_keys() -> Vec<String> {
    sys::usb_hid_devices()
        .into_iter()
        .map(|d| format!(r"HKLM\SYSTEM\CurrentControlSet\Enum\{d}\Device Parameters"))
        .filter(|k| reg::exists(k))
        .collect()
}

fn usb_power(j: &mut Journal) -> Result<(), String> {
    for k in usb_keys() {
        for n in ["EnhancedPowerManagementEnabled", "AllowIdleIrpInD3"] {
            // um dispositivo que nao deixa nao impede os outros
            let _ = reg::set(j, &k, n, &reg::dword(0));
        }
    }
    let class = "Get-CimInstance -Namespace root\\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue | Where-Object { $_.InstanceName -match '^(USB|HID)\\\\' -and $_.Enable }";
    for instance in sys::powershell(&format!("{class} | ForEach-Object {{ $_.InstanceName }}"), "")?.lines().filter(|l| !l.is_empty()) {
        j.add(Undo::UsbPower { instance: instance.into() })?;
    }
    sys::powershell(&format!("foreach ($d in @({class})) {{ try {{ Set-CimInstance -InputObject $d -Property @{{ Enable = $false }} }} catch {{ }} }}"), "").map(drop)
}

/// "A=1;B=2;" -> mantem o resto e liga o SwapEffectUpgradeEnable.
fn with_flip_model(cur: &str) -> String {
    let mut parts: Vec<String> = cur
        .split(';')
        .map(str::trim)
        .filter(|p| p.contains('=') && !p.starts_with("SwapEffectUpgradeEnable"))
        .map(String::from)
        .collect();
    parts.push("SwapEffectUpgradeEnable=1".into());
    parts.join(";") + ";"
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn flip_model_keeps_other_options() {
        assert_eq!(with_flip_model(""), "SwapEffectUpgradeEnable=1;");
        assert_eq!(with_flip_model("VRROptimizeEnable=0;SwapEffectUpgradeEnable=0;"), "VRROptimizeEnable=0;SwapEffectUpgradeEnable=1;");
    }

    #[test]
    fn pagefile_rules() {
        assert_eq!(pagefile_fit(32, 100), Some(32));
        assert_eq!(pagefile_fit(32, 40), Some(24));
        assert_eq!(pagefile_fit(32, 20), None);
        let cur = vec!["c:\\pagefile.sys 1 2".to_string(), "D:\\pagefile.sys 0 0".into()];
        assert_eq!(pagefile_lines(&cur, "C:", 16), ["C:\\pagefile.sys 16384 24576", "D:\\pagefile.sys 0 0"]);
        assert_eq!(pagefile_lines(&["?:\\pagefile.sys".into()], "C:", 32), ["C:\\pagefile.sys 32768 49152"]);
        assert_eq!(pagefile_auto(&cur, "C:"), ["C:\\pagefile.sys 0 0", "D:\\pagefile.sys 0 0"]);
        assert_eq!(pagefile_auto(&cur[..1], "C:"), ["?:\\pagefile.sys"]);
    }

    #[test]
    fn every_ui_item_exists() {
        let e = Engine::new(sys::current_sid().unwrap());
        let js = include_str!("../ui/data.js");
        let lists = js.lines().filter_map(|l| l.split_once("items: [")).map(|x| x.1.split(']').next().unwrap());
        let ids: Vec<&str> = lists.flat_map(|l| l.split('\'').skip(1).step_by(2)).collect();
        assert!(ids.len() > 40);
        for id in ids {
            assert!(e.def(id).is_some(), "sem definicao: {id}");
        }
    }

    /// Descer de nivel desliga os ajustes de desempenho dos niveis acima, mesmo os que nao fomos nos que ligamos.
    #[test]
    fn profile_items_can_be_turned_off() {
        let e = Engine::new(sys::current_sid().unwrap());
        let js = include_str!("../ui/data.js");
        let part = js.split("const PROFILES = {").nth(1).unwrap().split("const CATEGORIES").next().unwrap();
        let lists: Vec<Vec<&str>> = part.lines().filter_map(|l| l.split_once("items: [")).map(|x| x.1.split('\'').skip(1).step_by(2).collect()).collect();
        assert_eq!(lists.len(), 3);
        let mut seen = std::collections::HashSet::new();
        assert!(lists.iter().flatten().all(|i| seen.insert(*i)), "ajuste em dois niveis");
        // dependem do aparelho, ou sao limpeza e aparencia: so desligam se foi este app que ligou
        let kept = [
            "Hags", "UsbHidPower", "WifiPower", "NicPower", "PowerPlan", "GameBarOff", "StickyKeys", "WindowsUx", "EndTask", "AiOff", "Widgets",
            "WebSearchOff", "EdgeLite", "BraveLite", "Privacy", "StartClean", "StartNoRecommended", "TaskbarClean", "QuickAccessClean",
        ];
        for id in lists[1..].iter().flatten() {
            assert!(e.can_reset(id) || kept.contains(id), "sem volta: {id}");
        }
    }

    /// Mostra o estado lido neste PC (so leitura): cargo test estado -- --ignored --nocapture
    #[test]
    #[ignore]
    fn estado() {
        let e = Engine::new(sys::current_sid().unwrap());
        let map: std::collections::BTreeMap<_, _> = e.ids().map(|i| (i.clone(), e.state(i))).collect();
        println!("ESTADO {}", serde_json::to_string(&map).unwrap());
    }
}
