//! Leitura do hardware (so leitura, sem precisar de administrador) e perfil recomendado.

use serde::Serialize;
use std::ffi::c_void;
use windows::core::HSTRING;
use windows::Win32::Foundation::CloseHandle;
use windows::Win32::Graphics::Dxgi::{CreateDXGIFactory1, IDXGIFactory1, DXGI_ADAPTER_FLAG_SOFTWARE};
use windows::Win32::Storage::FileSystem::{
    BusTypeNvme, CreateFileW, FILE_FLAGS_AND_ATTRIBUTES, FILE_SHARE_READ, FILE_SHARE_WRITE, OPEN_EXISTING,
};
use windows::Win32::System::Ioctl::{
    PropertyStandardQuery, StorageDeviceProperty, StorageDeviceSeekPenaltyProperty, DEVICE_SEEK_PENALTY_DESCRIPTOR,
    IOCTL_STORAGE_QUERY_PROPERTY, STORAGE_DEVICE_DESCRIPTOR, STORAGE_PROPERTY_ID, STORAGE_PROPERTY_QUERY,
};
use windows::Win32::System::Power::{GetSystemPowerStatus, SYSTEM_POWER_STATUS};
use windows::Win32::System::SystemInformation::GetPhysicallyInstalledSystemMemory;
use windows::Win32::System::IO::DeviceIoControl;

#[derive(Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Disk {
    Nvme,
    Ssd,
    Hdd,
    Unknown,
}

#[derive(Serialize, Debug, PartialEq, Clone, Copy)]
#[serde(rename_all = "lowercase")]
pub enum Profile {
    Light,
    Balanced,
    Power,
}

#[derive(Serialize)]
pub struct Hardware {
    cpu: String,
    threads: usize,
    gpu: String,
    vram_gb: u32,
    ram_gb: u32,
    disk: Disk,
    laptop: bool,
    recommended: Profile,
}

pub fn read() -> Hardware {
    let threads = std::thread::available_parallelism().map_or(0, |n| n.get());
    let (gpu, vram_gb) = gpu();
    let ram_gb = ram_gb();
    Hardware {
        cpu: cpu(),
        threads,
        gpu,
        vram_gb,
        ram_gb,
        disk: disk(),
        laptop: has_battery(),
        recommended: recommend(ram_gb, vram_gb, threads),
    }
}

/// Valor 0 = nao deu para ler; nesse caso o item nao puxa a recomendacao para baixo.
fn recommend(ram_gb: u32, vram_gb: u32, threads: usize) -> Profile {
    let weak = (1..=8).contains(&ram_gb) || (1..=2).contains(&vram_gb) || (1..=4).contains(&threads);
    if weak {
        Profile::Light
    } else if ram_gb >= 32 && vram_gb >= 8 && threads >= 12 {
        Profile::Power
    } else {
        Profile::Balanced
    }
}

pub fn cpu() -> String {
    let raw: String = winreg::RegKey::predef(winreg::enums::HKEY_LOCAL_MACHINE)
        .open_subkey(r"HARDWARE\DESCRIPTION\System\CentralProcessor\0")
        .and_then(|k| k.get_value("ProcessorNameString"))
        .unwrap_or_default();
    clean_cpu(&raw)
}

fn clean_cpu(raw: &str) -> String {
    let name = raw.replace("(R)", "").replace("(TM)", "").replace("(tm)", "");
    let name = name.split(" @").next().unwrap_or_default();
    name.split_whitespace()
        .filter(|w| !matches!(*w, "CPU" | "Processor" | "AMD") && !w.ends_with("-Core"))
        .collect::<Vec<_>>()
        .join(" ")
}

fn gib(bytes: u64) -> u32 {
    (bytes as f64 / 1_073_741_824.0).round() as u32
}

pub fn ram_gb() -> u32 {
    let mut kb = 0u64;
    match unsafe { GetPhysicallyInstalledSystemMemory(&mut kb) } {
        Ok(()) => gib(kb * 1024),
        Err(_) => 0,
    }
}

pub fn has_nvidia() -> bool {
    adapters().iter().any(|a| a.0.contains("NVIDIA"))
}

/// (nome, memoria dedicada em bytes) de cada placa de video.
fn adapters() -> Vec<(String, u64)> {
    let mut all = vec![];
    unsafe {
        let Ok(factory) = CreateDXGIFactory1::<IDXGIFactory1>() else { return all };
        let mut i = 0;
        while let Ok(adapter) = factory.EnumAdapters1(i) {
            i += 1;
            let Ok(d) = adapter.GetDesc1() else { continue };
            if d.Flags & DXGI_ADAPTER_FLAG_SOFTWARE.0 as u32 != 0 {
                continue;
            }
            let end = d.Description.iter().position(|c| *c == 0).unwrap_or(d.Description.len());
            all.push((String::from_utf16_lossy(&d.Description[..end]), d.DedicatedVideoMemory as u64));
        }
    }
    all
}

/// Placa com mais memoria dedicada (ignora o video integrado quando ha placa dedicada).
fn gpu() -> (String, u32) {
    let best = adapters().into_iter().max_by_key(|a| a.1).unwrap_or_default();
    let name = best.0.replace("NVIDIA ", "").replace("(R)", "").replace("(TM)", "");
    // video integrado reserva poucos MB: conta como 1 GB para nao virar "nao lido"
    let vram = if name.is_empty() { 0 } else { gib(best.1).max(1) };
    (name.trim().to_string(), vram)
}

fn disk() -> Disk {
    let drive = std::env::var("SystemDrive").unwrap_or_else(|_| "C:".into());
    let path = HSTRING::from(format!(r"\\.\{drive}"));
    unsafe {
        let Ok(h) = CreateFileW(
            &path,
            0,
            FILE_SHARE_READ | FILE_SHARE_WRITE,
            None,
            OPEN_EXISTING,
            FILE_FLAGS_AND_ATTRIBUTES(0),
            None,
        ) else {
            return Disk::Unknown;
        };
        let query = |id: STORAGE_PROPERTY_ID, out: *mut c_void, size: usize| {
            let q = STORAGE_PROPERTY_QUERY { PropertyId: id, QueryType: PropertyStandardQuery, ..Default::default() };
            let mut read = 0u32;
            DeviceIoControl(
                h,
                IOCTL_STORAGE_QUERY_PROPERTY,
                Some(&q as *const _ as *const c_void),
                size_of::<STORAGE_PROPERTY_QUERY>() as u32,
                Some(out),
                size as u32,
                Some(&mut read),
                None,
            )
            .is_ok()
        };
        let mut dev = STORAGE_DEVICE_DESCRIPTOR::default();
        let mut seek = DEVICE_SEEK_PENALTY_DESCRIPTOR::default();
        let dev_ok = query(StorageDeviceProperty, &mut dev as *mut _ as *mut c_void, size_of_val(&dev));
        let seek_ok = query(StorageDeviceSeekPenaltyProperty, &mut seek as *mut _ as *mut c_void, size_of_val(&seek));
        let _ = CloseHandle(h);
        if dev_ok && dev.BusType == BusTypeNvme {
            Disk::Nvme
        } else if !seek_ok {
            Disk::Unknown
        } else if seek.IncursSeekPenalty {
            Disk::Hdd
        } else {
            Disk::Ssd
        }
    }
}

pub fn has_battery() -> bool {
    let mut s = SYSTEM_POWER_STATUS::default();
    // 128 = sem bateria, 255 = desconhecido
    unsafe { GetSystemPowerStatus(&mut s) }.is_ok() && s.BatteryFlag != 255 && s.BatteryFlag & 128 == 0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn recommends_by_tier() {
        assert_eq!(recommend(8, 8, 12), Profile::Light);
        assert_eq!(recommend(16, 1, 12), Profile::Light);
        assert_eq!(recommend(16, 8, 16), Profile::Balanced);
        assert_eq!(recommend(32, 6, 16), Profile::Balanced);
        assert_eq!(recommend(32, 12, 16), Profile::Power);
        assert_eq!(recommend(0, 0, 0), Profile::Balanced);
    }

    #[test]
    fn cleans_cpu_names() {
        assert_eq!(clean_cpu("AMD Ryzen 5 5600 6-Core Processor            "), "Ryzen 5 5600");
        assert_eq!(clean_cpu("Intel(R) Core(TM) i5-9400F CPU @ 2.90GHz"), "Intel Core i5-9400F");
    }
}