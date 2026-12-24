//! Saude do PC: so leitura, sem administrador. Os textos ficam na interface; aqui sai o que foi visto.
//! As correcoes rodam no worker e passam pelo diario do desfazer.

use crate::journal::Journal;
use crate::{hardware, reg, system as sys};
use serde::Serialize;
use serde_json::Value;

const POLICIES: &str = r"HKLM\SOFTWARE\Policies\Microsoft\Windows Defender";
const UAC: &str = r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System";
const WU: &str = r"HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate";
const STORE: &str = r"HKLM\SOFTWARE\Policies\Microsoft\WindowsStore";
const GPU: &str = r"HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers";
const MEMORY: &str = r"HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management";
const FILES: &str = r"HKLM\SYSTEM\CurrentControlSet\Control\FileSystem";
const MOUSE: &str = r"HKLM\SYSTEM\CurrentControlSet\Services\mouclass\Parameters";
const KEYBOARD: &str = r"HKLM\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters";

/// Servicos que nao deveriam estar desativados, e o inicio padrao do Windows.
const SERVICES: [(&str, u32); 34] = [
    ("CryptSvc", 2), ("Dnscache", 2), ("Winmgmt", 2), ("EventLog", 2), ("mpssvc", 2), ("BFE", 2), ("Audiosrv", 2), ("AudioEndpointBuilder", 2),
    ("Dhcp", 2), ("nsi", 2), ("Schedule", 2), ("Themes", 2), ("FontCache", 2), ("ShellHWDetection", 2), ("WlanSvc", 2), ("wuauserv", 3), ("BITS", 3),
    ("UsoSvc", 3), ("DoSvc", 3), ("InstallService", 3), ("AppXSvc", 3), ("ClipSVC", 3), ("StorSvc", 3), ("TokenBroker", 3), ("wlidsvc", 3),
    ("LicenseManager", 3), ("XblAuthManager", 3), ("XboxGipSvc", 3), ("XboxNetApiSvc", 3), ("W32Time", 3), ("netprofm", 3), ("NlaSvc", 3),
    ("TrustedInstaller", 3), ("msiserver", 3),
];

#[derive(Serialize)]
pub struct Check {
    id: &'static str,
    /// bad, warn, info ou ok
    sev: &'static str,
    args: Vec<String>,
}

#[derive(Default)]
struct List(Vec<Check>);
impl List {
    fn add(&mut self, sev: &'static str, id: &'static str, args: Vec<String>) {
        self.0.push(Check { id, sev, args });
    }
}

fn is(path: &str, name: &str, v: u32) -> bool {
    reg::read_u32(path, name) == Some(v)
}

fn disabled_services() -> Vec<(&'static str, u32)> {
    SERVICES.into_iter().filter(|s| sys::service_start(s.0) == Some(4)).collect()
}

pub fn scan() -> Vec<Check> {
    let mut l = List::default();
    security(&mut l);
    windows(&mut l);
    performance(&mut l);
    drives_and_hardware(&mut l);
    let order = |s: &str| ["bad", "warn", "info", "ok"].iter().position(|x| *x == s);
    l.0.sort_by_key(|c| order(c.sev));
    l.0
}

fn security(l: &mut List) {
    const FW: &str = r"HKLM\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy";
    let off = ["StandardProfile", "PublicProfile"].iter().any(|p| is(&format!("{FW}\\{p}"), "EnableFirewall", 0));
    l.add(if off { "bad" } else { "ok" }, if off { "FirewallOff" } else { "FirewallOn" }, vec![]);
    if is(POLICIES, "DisableAntiSpyware", 1) || is(&format!("{POLICIES}\\Real-Time Protection"), "DisableRealtimeMonitoring", 1) {
        l.add("bad", "DefenderPolicy", vec![]);
    }
    if is(UAC, "EnableLUA", 0) {
        l.add("bad", "UacOff", vec![]);
    } else if is(UAC, "ConsentPromptBehaviorAdmin", 0) {
        l.add("warn", "UacSilent", vec![]);
    } else {
        l.add("ok", "UacOn", vec![]);
    }
    if is(r"HKLM\SYSTEM\CurrentControlSet\Control\SecureBoot\State", "UEFISecureBootEnabled", 0) {
        l.add("info", "SecureBoot", vec![]);
    }
    if is(MEMORY, "FeatureSettingsOverride", 3) {
        l.add("warn", "Spectre", vec![]);
    }
}

fn windows(l: &mut List) {
    let bad = disabled_services();
    if bad.is_empty() {
        l.add("ok", "ServicesOk", vec![]);
    } else {
        l.add("bad", "Services", vec![bad.iter().map(|s| s.0).collect::<Vec<_>>().join(", ")]);
    }
    let au = format!("{WU}\\AU");
    if is(WU, "DisableWindowsUpdateAccess", 1) || is(WU, "DoNotConnectToWindowsUpdateInternetLocations", 1) || is(&au, "UseWUServer", 1) {
        l.add("bad", "WuPolicy", vec![]);
    } else if is(&au, "NoAutoUpdate", 1) {
        l.add("warn", "WuOff", vec![]);
    }
    if is(STORE, "RemoveWindowsStore", 1) || is(STORE, "DisableStoreApps", 1) {
        l.add("warn", "StorePolicy", vec![]);
    }
    let hosts = std::fs::read_to_string(sys::system_dir().join(r"drivers\etc\hosts")).unwrap_or_default();
    let blocked = hosts
        .lines()
        .map(|x| x.trim().to_lowercase())
        .filter(|x| !x.is_empty() && !x.starts_with('#'))
        .filter(|x| ["microsoft", "windowsupdate", "msftncsi", "xbox", "live.com", "office"].iter().any(|w| x.contains(w)))
        .count();
    if blocked > 0 {
        l.add("warn", "Hosts", vec![blocked.to_string()]);
    }
    if reg::exists(r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending")
        || reg::exists(r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired")
    {
        l.add("info", "RebootPending", vec![]);
    }
    let days = sys::uptime_ms() / 86_400_000;
    if days > 7 {
        l.add("info", "Uptime", vec![days.to_string()]);
    }
    let run: usize = [
        r"HKCU\Software\Microsoft\Windows\CurrentVersion\Run",
        r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run",
        r"HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run",
    ]
    .iter()
    .map(|k| reg::value_names(k).iter().filter(|n| !n.is_empty()).count())
    .sum();
    if run > 8 {
        l.add("info", "Startup", vec![run.to_string()]);
    }
}

fn performance(l: &mut List) {
    let lines: Vec<String> = reg::read_multi(MEMORY, "PagingFiles").unwrap_or_default().into_iter().filter(|x| !x.trim().is_empty()).collect();
    let size: u32 = lines.iter().filter_map(|x| x.split_whitespace().nth(1)?.parse::<u32>().ok()).sum();
    if lines.is_empty() {
        l.add("bad", "PagefileOff", vec![]);
    } else if size > 0 && size < 4096 {
        l.add("warn", "PagefileSmall", vec![]);
    } else {
        l.add("ok", "PagefileOk", vec![]);
    }
    if is(MEMORY, "LargeSystemCache", 1) {
        l.add("warn", "ServerCache", vec![]);
    }
    if is(MEMORY, "ClearPageFileAtShutdown", 1) {
        l.add("info", "SlowShutdown", vec![]);
    }
    let short = |k, n| reg::read_u32(k, n).is_some_and(|v| v < 20);
    if short(MOUSE, "MouseDataQueueSize") || short(KEYBOARD, "KeyboardDataQueueSize") {
        l.add("warn", "InputQueue", vec![]);
    }
    if is(GPU, "TdrLevel", 0) || reg::read_u32(GPU, "TdrDelay").is_some_and(|v| v > 60) {
        l.add("warn", "GpuRecovery", vec![]);
    }
    if is(r"HKCU\Software\Microsoft\GameBar", "AutoGameModeEnabled", 0) {
        l.add("warn", "GameModeOff", vec![]);
    }
    if let Ok(g) = sys::active_scheme() {
        if g == sys::POWER_SAVER {
            l.add("warn", "PowerSaver", vec![]);
        }
        if let Some(v) = sys::power_value(&g, &sys::CPU_MAX).filter(|v| *v < 100) {
            l.add("warn", "CpuCapped", vec![v.to_string()]);
        }
    }
}

fn drives_and_hardware(l: &mut List) {
    if let Ok((free, total)) = sys::disk_space() {
        let gb = (free >> 30).to_string();
        let low = free < 20 << 30 || free < total / 10;
        l.add(if low { "warn" } else { "ok" }, if low { "SpaceLow" } else { "SpaceOk" }, vec![gb, (total >> 30).to_string()]);
    }
    if is(FILES, "DisableDeleteNotification", 1) {
        l.add("warn", "TrimOff", vec![]);
    }
    for (now, max) in sys::displays() {
        if max > now + 1 {
            l.add("warn", "Monitor", vec![now.to_string(), max.to_string()]);
        }
    }
    // o que so existe em WMI, numa chamada so
    let script = "$av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue | Where-Object { (([int]$_.productState -shr 8) -band 0xFF) -in 0x10, 0x11 } | ForEach-Object { [string]$_.displayName }); \
        $disk = @(Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { [string]$_.HealthStatus -ne 'Healthy' } | ForEach-Object { [string]$_.FriendlyName }); \
        $ram = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue); \
        $gpu = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object { @{ name = [string]$_.Name; days = $(if ($_.DriverDate) { [int]((Get-Date) - $_.DriverDate).TotalDays } else { 0 }) } }); \
        ConvertTo-Json -Compress -Depth 4 @{ av = $av; disk = $disk; sticks = $ram.Count; speed = [int]($ram | Measure-Object ConfiguredClockSpeed -Maximum).Maximum; type = [int]($ram | Select-Object -First 1).SMBIOSMemoryType; gpu = $gpu }";
    let Some(v) = sys::powershell(script, "").ok().and_then(|t| serde_json::from_str::<Value>(&t).ok()) else { return };
    let texts = |k: &str| v[k].as_array().map(|a| a.iter().filter_map(|x| x.as_str().map(String::from)).collect::<Vec<_>>()).unwrap_or_default();
    let av = texts("av");
    if av.is_empty() {
        l.add("bad", "NoAntivirus", vec![]);
    } else {
        l.add("ok", "Antivirus", vec![av.join(", ")]);
    }
    for d in texts("disk") {
        l.add("bad", "DiskBad", vec![d]);
    }
    if !hardware::has_battery() {
        if v["sticks"] == 1 {
            l.add("warn", "OneStick", vec![]);
        }
        let speed = v["speed"].as_u64().unwrap_or(0);
        let base = match v["type"].as_u64() {
            Some(26) => 2400, // DDR4
            Some(34) => 4800, // DDR5
            _ => 0,
        };
        if speed > 0 && speed <= base {
            l.add("warn", "RamSlow", vec![speed.to_string()]);
        }
    }
    for g in v["gpu"].as_array().into_iter().flatten() {
        let name = g["name"].as_str().unwrap_or_default();
        if name.contains("Basic") || name.contains("Básic") {
            l.add("bad", "NoGpuDriver", vec![]);
        } else if g["days"].as_u64().unwrap_or(0) > 180 && ["NVIDIA", "AMD", "Radeon", "Arc"].iter().any(|n| name.contains(n)) {
            l.add("info", "OldGpuDriver", vec![name.into()]);
        }
    }
}

/// Corrige um item. Devolve se precisa reiniciar.
pub fn fix(id: &str, j: &mut Journal) -> Result<bool, String> {
    let au = format!("{WU}\\AU");
    let rt = format!("{POLICIES}\\Real-Time Protection");
    match id {
        "FirewallOff" => {
            sys::run("netsh.exe", &["advfirewall", "set", "allprofiles", "state", "on"])?;
            return Ok(false);
        }
        "DefenderPolicy" => {
            for n in ["DisableAntiSpyware", "DisableAntiVirus"] {
                reg::unset(j, POLICIES, n)?;
            }
            for n in ["DisableRealtimeMonitoring", "DisableBehaviorMonitoring", "DisableOnAccessProtection", "DisableScanOnRealtimeEnable", "DisableIOAVProtection"] {
                reg::unset(j, &rt, n)?;
            }
        }
        "UacOff" | "UacSilent" => {
            for (n, v) in [("EnableLUA", 1), ("ConsentPromptBehaviorAdmin", 5), ("PromptOnSecureDesktop", 1)] {
                reg::set(j, UAC, n, &reg::dword(v))?;
            }
            return Ok(id == "UacOff");
        }
        "Services" => {
            for (name, start) in disabled_services() {
                reg::set(j, &format!(r"HKLM\SYSTEM\CurrentControlSet\Services\{name}"), "Start", &reg::dword(start))?;
            }
        }
        "WuPolicy" | "WuOff" => {
            for n in ["DisableWindowsUpdateAccess", "DoNotConnectToWindowsUpdateInternetLocations", "SetDisableUXWUAccess", "WUServer", "WUStatusServer"] {
                reg::unset(j, WU, n)?;
            }
            for n in ["UseWUServer", "NoAutoUpdate"] {
                reg::unset(j, &au, n)?;
            }
            return Ok(false);
        }
        "StorePolicy" => {
            for n in ["RemoveWindowsStore", "DisableStoreApps"] {
                reg::unset(j, STORE, n)?;
            }
            return Ok(false);
        }
        "ServerCache" => reg::set(j, MEMORY, "LargeSystemCache", &reg::dword(0))?,
        "SlowShutdown" => {
            reg::set(j, MEMORY, "ClearPageFileAtShutdown", &reg::dword(0))?;
            return Ok(false);
        }
        "InputQueue" => {
            reg::unset(j, MOUSE, "MouseDataQueueSize")?;
            reg::unset(j, KEYBOARD, "KeyboardDataQueueSize")?;
        }
        "GpuRecovery" => {
            for n in ["TdrLevel", "TdrDelay"] {
                reg::unset(j, GPU, n)?;
            }
        }
        "Spectre" => {
            for n in ["FeatureSettingsOverride", "FeatureSettingsOverrideMask"] {
                reg::unset(j, MEMORY, n)?;
            }
        }
        "CpuCapped" => {
            let g = sys::active_scheme()?;
            sys::set_power(j, &g, &sys::CPU_MAX, 100)?;
            sys::set_scheme(&g)?;
            return Ok(false);
        }
        "TrimOff" => {
            reg::set(j, FILES, "DisableDeleteNotification", &reg::dword(0))?;
            return Ok(false);
        }
        _ => return Err("correcao desconhecida".into()),
    }
    Ok(true)
}

#[cfg(test)]
mod tests {
    /// So leitura: cargo test saude -- --ignored --nocapture
    #[test]
    #[ignore]
    fn saude() {
        println!("SAUDE {}", serde_json::to_string(&super::scan()).unwrap());
    }
}
