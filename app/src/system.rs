//! Partes do Windows que nao sao so registro: servicos, tarefas, energia, dispositivos e efeitos visuais.

use crate::journal::{Journal, Undo};
use crate::reg;
use std::ffi::c_void;
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;
use windows::core::{w, Interface, BSTR, GUID, HSTRING, PCWSTR, PWSTR};
use windows::Win32::Devices::DeviceAndDriverInstallation::*;
use windows::Win32::Foundation::*;
use windows::Win32::Security::Authorization::ConvertSidToStringSidW;
use windows::Win32::Security::{GetTokenInformation, TokenUser, TOKEN_QUERY, TOKEN_USER};
use windows::Win32::Graphics::Gdi::*;
use windows::Win32::Storage::FileSystem::GetDiskFreeSpaceExW;
use windows::Win32::System::Com::*;
use windows::Win32::System::Diagnostics::ToolHelp::*;
use windows::Win32::System::Power::*;
use windows::Win32::System::Services::*;
use windows::Win32::System::SystemInformation::{GetSystemDirectoryW, GetTickCount64};
use windows::Win32::System::TaskScheduler::*;
use windows::Win32::System::Threading::{GetCurrentProcess, OpenProcessToken};
use windows::Win32::System::Variant::VARIANT;
use windows::Win32::UI::Shell::*;
use windows::Win32::UI::WindowsAndMessaging::*;

type Res<T = ()> = Result<T, String>;
fn err(e: windows::core::Error) -> String {
    e.message()
}

// ------------------------------------------------------------ geral

pub fn current_sid() -> Res<String> {
    unsafe {
        let mut token = HANDLE::default();
        OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token).map_err(err)?;
        let mut buf = [0u64; 32];
        let mut len = 0;
        let got = GetTokenInformation(token, TokenUser, Some(buf.as_mut_ptr() as *mut c_void), size_of_val(&buf) as u32, &mut len);
        let _ = CloseHandle(token);
        got.map_err(err)?;
        let mut out = PWSTR::null();
        ConvertSidToStringSidW((*(buf.as_ptr() as *const TOKEN_USER)).User.Sid, &mut out).map_err(err)?;
        let sid = out.to_string().map_err(|e| e.to_string());
        let _ = LocalFree(Some(HLOCAL(out.0 as *mut c_void)));
        sid
    }
}

/// Pasta que so administrador altera. Um programa comum nao consegue plantar um "desfazer" falso aqui.
pub fn data_dir() -> Res<PathBuf> {
    Ok(known_folder(&FOLDERID_ProgramFiles)?.join("SXTh3us"))
}

pub fn pictures_dir() -> Res<PathBuf> {
    known_folder(&FOLDERID_Pictures)
}

pub fn known_folder(id: &GUID) -> Res<PathBuf> {
    unsafe {
        let p = SHGetKnownFolderPath(id, KF_FLAG_DEFAULT, None).map_err(err)?;
        let dir = p.to_string().map_err(|e| e.to_string());
        CoTaskMemFree(Some(p.0 as *const c_void));
        Ok(PathBuf::from(dir?))
    }
}

pub fn system_dir() -> PathBuf {
    let mut buf = [0u16; 260];
    let n = unsafe { GetSystemDirectoryW(Some(&mut buf)) } as usize;
    PathBuf::from(String::from_utf16_lossy(&buf[..n.min(buf.len())]))
}

/// Executa um programa do System32, sem janela.
pub fn run(exe: &str, args: &[&str]) -> Res<String> {
    let out = Command::new(system_dir().join(exe))
        .args(args)
        .creation_flags(0x0800_0000)
        .output()
        .map_err(|e| format!("{exe}: {e}"))?;
    if out.status.success() {
        Ok(String::from_utf8_lossy(&out.stdout).into_owned())
    } else {
        Err(format!("{exe}: código {}", out.status.code().unwrap_or(-1)))
    }
}

/// Poucos itens so existem como cmdlet. `arg` chega como $env:SX_ARG (nunca dentro do comando).
/// O exit 0 e preciso: sem ele, um erro ja tratado dentro do script ainda faz o PowerShell sair com 1.
pub fn powershell(script: &str, arg: &str) -> Res<String> {
    let full = format!("[Console]::OutputEncoding=[Text.Encoding]::UTF8; $ErrorActionPreference='Stop'; try {{ {script}; exit 0 }} catch {{ [Console]::Out.Write($_.Exception.Message); exit 1 }}");
    let out = Command::new(system_dir().join(r"WindowsPowerShell\v1.0\powershell.exe"))
        .args(["-NoProfile", "-NonInteractive", "-Command", &full])
        .env("SX_ARG", arg)
        .creation_flags(0x0800_0000)
        .output()
        .map_err(|e| e.to_string())?;
    let text = String::from_utf8_lossy(&out.stdout).trim().to_string();
    if out.status.success() { Ok(text) } else { Err(text) }
}

/// Enquanto existir, o PC nao dorme sozinho. A tela pode apagar normalmente.
pub struct Awake;
pub fn keep_awake() -> Awake {
    unsafe { SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED) };
    Awake
}
impl Drop for Awake {
    fn drop(&mut self) {
        unsafe { SetThreadExecutionState(ES_CONTINUOUS) };
    }
}

pub fn process_running(name: &str) -> bool {
    unsafe {
        let Ok(snap) = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0) else { return false };
        let mut e = PROCESSENTRY32W { dwSize: size_of::<PROCESSENTRY32W>() as u32, ..Default::default() };
        let mut found = false;
        let mut more = Process32FirstW(snap, &mut e).is_ok();
        while more && !found {
            let end = e.szExeFile.iter().position(|c| *c == 0).unwrap_or(e.szExeFile.len());
            found = String::from_utf16_lossy(&e.szExeFile[..end]).eq_ignore_ascii_case(name);
            more = Process32NextW(snap, &mut e).is_ok();
        }
        let _ = CloseHandle(snap);
        found
    }
}

// ------------------------------------------------------------ servicos

struct Service(SC_HANDLE, SC_HANDLE);
impl Drop for Service {
    fn drop(&mut self) {
        unsafe {
            let _ = CloseServiceHandle(self.1);
            let _ = CloseServiceHandle(self.0);
        }
    }
}

fn svc_key(name: &str) -> String {
    format!(r"HKLM\SYSTEM\CurrentControlSet\Services\{name}")
}

/// 2 automatico, 3 manual, 4 desativado. None = servico nao existe.
pub fn service_start(name: &str) -> Option<u32> {
    reg::read_u32(&svc_key(name), "Start")
}

fn open_service(name: &str, access: u32) -> Res<Service> {
    unsafe {
        let m = OpenSCManagerW(PCWSTR::null(), PCWSTR::null(), SC_MANAGER_CONNECT).map_err(err)?;
        match OpenServiceW(m, &HSTRING::from(name), access) {
            Ok(s) => Ok(Service(m, s)),
            Err(e) => {
                let _ = CloseServiceHandle(m);
                Err(format!("{name}: {}", e.message()))
            }
        }
    }
}

fn configure_service(name: &str, start: u32, delayed: bool) -> Res {
    let s = open_service(name, SERVICE_CHANGE_CONFIG)?;
    unsafe {
        ChangeServiceConfigW(
            s.1,
            ENUM_SERVICE_TYPE(SERVICE_NO_CHANGE),
            SERVICE_START_TYPE(start),
            SERVICE_ERROR(SERVICE_NO_CHANGE),
            None,
            None,
            None,
            None,
            None,
            None,
            None,
        )
        .map_err(|e| format!("{name}: {}", e.message()))?;
        if start == 2 {
            let info = SERVICE_DELAYED_AUTO_START_INFO { fDelayedAutostart: delayed.into() };
            let _ = ChangeServiceConfig2W(s.1, SERVICE_CONFIG_DELAYED_AUTO_START_INFO, Some(&info as *const _ as *const c_void));
        }
    }
    Ok(())
}

/// Desativa e para. Devolve true se so vale depois de reiniciar.
pub fn disable_service(j: &mut Journal, name: &str) -> Res<bool> {
    let Some(start) = service_start(name) else { return Ok(false) };
    if start != 4 {
        let delayed = reg::read_u32(&svc_key(name), "DelayedAutostart") == Some(1);
        j.add(Undo::Svc { name: name.into(), start, delayed })?;
        if configure_service(name, 4, false).is_err() {
            // alguns servicos so aceitam a mudanca pelo registro
            reg::set_plain(&svc_key(name), "Start", &reg::dword(4))?;
        }
    }
    let Ok(s) = open_service(name, SERVICE_STOP | SERVICE_QUERY_STATUS) else { return Ok(true) };
    let mut st = SERVICE_STATUS::default();
    unsafe {
        let _ = ControlService(s.1, SERVICE_CONTROL_STOP, &mut st);
        for _ in 0..40 {
            if QueryServiceStatus(s.1, &mut st).is_err() {
                return Ok(true);
            }
            if st.dwCurrentState == SERVICE_STOPPED {
                return Ok(false);
            }
            std::thread::sleep(Duration::from_millis(250));
        }
    }
    Ok(true)
}

pub fn restore_service(name: &str, start: u32, delayed: bool) -> Res {
    if service_start(name).is_none() {
        return Ok(()); // o programa dono do servico foi removido
    }
    configure_service(name, start, delayed).or_else(|_| reg::set_plain(&svc_key(name), "Start", &reg::dword(start)))?;
    if start == 4 {
        let _ = stop_service(name);
    }
    Ok(())
}

/// Volta um servico desativado ao padrao do Windows e liga, se ele for automatico.
pub fn enable_service(j: &mut Journal, name: &str, start: u32, delayed: bool) -> Res {
    let Some(old) = service_start(name) else { return Ok(()) };
    if old != 4 {
        return Ok(());
    }
    j.add(Undo::Svc { name: name.into(), start: old, delayed: false })?;
    restore_service(name, start, delayed)?;
    if start == 2 {
        let _ = start_service(name);
    }
    Ok(())
}

// ------------------------------------------------------------ tarefas agendadas

pub struct Tasks(ITaskService);

impl Tasks {
    pub fn open() -> Res<Self> {
        unsafe {
            let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
            let s: ITaskService = CoCreateInstance(&TaskScheduler, None, CLSCTX_INPROC_SERVER).map_err(err)?;
            let none = VARIANT::default();
            s.Connect(&none, &none, &none, &none).map_err(err)?;
            Ok(Self(s))
        }
    }

    /// `\Pasta\Nome` ou `*texto*` (procura na pasta raiz, onde a NVIDIA cria as dela).
    fn find(&self, spec: &str) -> Vec<IRegisteredTask> {
        unsafe {
            if let Some(part) = spec.strip_prefix('*') {
                let part = part.trim_end_matches('*');
                let Ok(list) = self.0.GetFolder(&BSTR::from("\\")).and_then(|f| f.GetTasks(1)) else { return vec![] };
                let n = list.Count().unwrap_or(0);
                return (1..=n)
                    .filter_map(|i| list.get_Item(&VARIANT::from(i)).ok())
                    .filter(|t| t.Name().is_ok_and(|x| x.to_string().starts_with(part)))
                    .collect();
            }
            let Some((folder, name)) = spec.rsplit_once('\\') else { return vec![] };
            self.0.GetFolder(&BSTR::from(folder)).and_then(|f| f.GetTask(&BSTR::from(name))).into_iter().collect()
        }
    }

    pub fn states(&self, spec: &str) -> Vec<bool> {
        self.find(spec).iter().map(|t| unsafe { t.Enabled() }.is_ok_and(|b| b.as_bool())).collect()
    }

    /// Tarefas que rodam quando alguem entra no Windows, menos as do proprio Windows.
    pub fn at_logon(&self) -> Vec<LogonTask> {
        let mut out = vec![];
        if let Ok(root) = unsafe { self.0.GetFolder(&BSTR::from("\\")) } {
            logon_tasks(&root, 0, &mut out);
        }
        out
    }

    pub fn switch(&self, path: &str, on: bool) -> Res {
        let t = self.find(path).into_iter().next().ok_or("tarefa não encontrada")?;
        unsafe { t.SetEnabled(if on { VARIANT_TRUE } else { VARIANT_FALSE }) }.map_err(err)
    }

    /// Algumas tarefas sao protegidas pelo Windows: conta quantas nao deixaram.
    pub fn disable(&self, j: &mut Journal, spec: &str) -> Res<u32> {
        let mut kept = 0;
        for t in self.find(spec) {
            unsafe {
                if !t.Enabled().map_err(err)?.as_bool() {
                    continue;
                }
                let path = t.Path().map_err(err)?.to_string();
                j.add(Undo::Task { path })?;
                if t.SetEnabled(VARIANT_FALSE).is_err() {
                    kept += 1;
                }
            }
        }
        Ok(kept)
    }

    pub fn enable(&self, path: &str) -> Res {
        // tarefa protegida nunca chegou a ser desativada: nao ha o que desfazer
        self.find(path)
            .iter()
            .filter(|t| !unsafe { t.Enabled() }.is_ok_and(|b| b.as_bool()))
            .try_for_each(|t| unsafe { t.SetEnabled(VARIANT_TRUE) }.map_err(err))
    }
}

pub struct LogonTask {
    pub path: String,
    pub exe: String,
    pub on: bool,
}

fn logon_tasks(folder: &ITaskFolder, depth: u32, out: &mut Vec<LogonTask>) {
    unsafe {
        if let Ok(list) = folder.GetTasks(1) {
            for t in (1..=list.Count().unwrap_or(0)).filter_map(|i| list.get_Item(&VARIANT::from(i)).ok()) {
                let read = || -> windows::core::Result<Option<LogonTask>> {
                    let def = t.Definition()?;
                    let (tr, mut n) = (def.Triggers()?, 0);
                    tr.Count(&mut n)?;
                    let logon = (1..=n).filter_map(|i| tr.get_Item(i).ok()).any(|x| {
                        let mut kind = TASK_TRIGGER_TYPE2::default();
                        x.Type(&mut kind).is_ok() && kind == TASK_TRIGGER_LOGON
                    });
                    if !logon {
                        return Ok(None);
                    }
                    let mut exe = BSTR::new();
                    if let Ok(a) = def.Actions()?.get_Item(1).and_then(|a| a.cast::<IExecAction>()) {
                        a.Path(&mut exe)?;
                    }
                    Ok(Some(LogonTask { path: t.Path()?.to_string(), exe: exe.to_string(), on: t.Enabled()?.as_bool() }))
                };
                out.extend(read().ok().flatten());
            }
        }
        let Ok(subs) = folder.GetFolders(0) else { return };
        for f in (1..=subs.Count().unwrap_or(0)).filter_map(|i| subs.get_Item(&VARIANT::from(i)).ok()) {
            if depth < 3 && !(depth == 0 && f.Name().is_ok_and(|n| n.to_string() == "Microsoft")) {
                logon_tasks(&f, depth + 1, out);
            }
        }
    }
}

// ------------------------------------------------------------ energia

pub const HIGH_PERFORMANCE: GUID = GUID::from_u128(0x8c5e7fda_e8bf_4a96_9a85_a6e23a8c635c);
pub const BALANCED: GUID = GUID::from_u128(0x381b4222_f694_41f0_9685_ff5bb260df2e);
pub type Setting = (GUID, GUID);
const fn s(sub: u128, set: u128) -> Setting {
    (GUID::from_u128(sub), GUID::from_u128(set))
}
pub const SCREEN_OFF: Setting = s(0x7516b95f_f776_4464_8c53_06167f40cc99, 0x3c0bc021_c8a8_4e07_a973_6b14cbcb2b7e);
pub const SLEEP: Setting = s(0x238c9fa8_0aad_41ed_83f4_97be242c8f20, 0x29f6c1db_86da_48c5_9fdb_f2b67b1f44da);
pub const HIBERNATE_AFTER: Setting = s(0x238c9fa8_0aad_41ed_83f4_97be242c8f20, 0x9d7815a6_7ee4_497e_8888_515a05f02364);
pub const DISK_OFF: Setting = s(0x0012ee47_9041_4b5d_9b77_535fba8b1442, 0x6738e2c4_e8a5_4a42_b16a_e040e769756e);
pub const POWER_SAVER: GUID = GUID::from_u128(0xa1841308_3541_4fab_bc81_f71556f20b4a);
pub const CPU_MAX: Setting = s(0x54533251_82be_4824_96c1_47b60b740d00, 0xbc5038f7_23e0_4960_96da_33abaf5935ec);
/// CPU sempre pronta: frequencia e turbo no maximo, nenhum nucleo estacionado.
/// GUIDs seguidos sao a mesma opcao para as outras classes de nucleo dos processadores hibridos.
pub const CPU_FULL: [(Setting, u32); 20] = [
    (CPU_MAX, 100),
    (s(CPU, 0xbc5038f7_23e0_4960_96da_33abaf5935ed), 100),
    (s(CPU, 0xbc5038f7_23e0_4960_96da_33abaf5935ee), 100),
    // frequencia minima
    (s(CPU, 0x893dee8e_2bef_41e0_89c6_b55d0929964c), 100),
    (s(CPU, 0x893dee8e_2bef_41e0_89c6_b55d0929964d), 100),
    (s(CPU, 0x893dee8e_2bef_41e0_89c6_b55d0929964e), 100),
    // limite de frequencia em MHz: 0 = sem limite
    (s(CPU, 0x75b0ae3f_bce0_45a7_8c89_c9611c25e100), 0),
    (s(CPU, 0x75b0ae3f_bce0_45a7_8c89_c9611c25e101), 0),
    (s(CPU, 0x75b0ae3f_bce0_45a7_8c89_c9611c25e102), 0),
    // preferencia entre desempenho (0) e economia (100)
    (s(CPU, 0x36687f9e_e3a5_4dbf_b1dc_15eb381c6863), 0),
    (s(CPU, 0x36687f9e_e3a5_4dbf_b1dc_15eb381c6864), 0),
    (s(CPU, 0x36687f9e_e3a5_4dbf_b1dc_15eb381c6865), 0),
    // nucleos acordados: minimo da segunda classe e maximo das duas
    (s(CPU, 0x0cc5b647_c1df_4637_891a_dec35c318584), 100),
    (s(CPU, 0xea062031_0e34_4ff1_9b6d_eb1059334028), 100),
    (s(CPU, 0xea062031_0e34_4ff1_9b6d_eb1059334029), 100),
    // turbo: modo agressivo e politica
    (s(CPU, 0xbe337238_0d82_4146_a960_4f3749d470c7), 2),
    (s(CPU, 0x45bcc044_d885_43e2_8605_ee0ec6e96b59), 100),
    // o processador escolhe a propria frequencia, mais rapido que o Windows
    (s(CPU, 0x8baa4a8a_14c6_4451_8e8b_14bdbd197537), 1),
    // ventoinha antes de baixar a frequencia
    (s(CPU, 0x94d3a615_a899_4ac5_ae2b_e4d8f634367f), 1),
    // descanso continua ligado: sem ele a CPU esquenta e perde turbo
    (s(CPU, 0x5d76a2ca_e8c0_402f_a133_2158492d58ad), 0),
];
const CPU: u128 = 0x54533251_82be_4824_96c1_47b60b740d00;
pub const CORE_PARKING_MIN: Setting = s(0x54533251_82be_4824_96c1_47b60b740d00, 0x0cc5b647_c1df_4637_891a_dec35c318583);
pub const USB_SUSPEND: Setting = s(0x2a737441_1930_4402_8d77_b2bebba308a3, 0x48e6b7a6_50f5_4782_a5d4_53bb8f07e226);
pub const PCIE_ASPM: Setting = s(0x501a4d13_42af_4429_9fd1_a8218c268e20, 0xee12f906_d277_404b_b6da_e5fa1a576df5);
pub const WIFI_SAVING: Setting = s(0x19cbb8fa_5279_450e_9fac_8a3d5fedd0c1, 0x12bbebe6_58d6_4636_95bb_3217ef867c1a);

pub fn guid_text(g: &GUID) -> String {
    format!("{g:?}")
}

fn parse_guid(t: &str) -> Res<GUID> {
    let ok = t.len() == 36 && t.bytes().enumerate().all(|(i, b)| if [8, 13, 18, 23].contains(&i) { b == b'-' } else { b.is_ascii_hexdigit() });
    let n = u128::from_str_radix(&t.replace('-', ""), 16);
    match (ok, n) {
        (true, Ok(v)) => Ok(GUID::from_u128(v)),
        _ => Err("diario danificado".into()),
    }
}

pub fn active_scheme() -> Res<GUID> {
    unsafe {
        let mut p: *mut GUID = std::ptr::null_mut();
        let rc = PowerGetActiveScheme(None, &mut p);
        if rc != ERROR_SUCCESS || p.is_null() {
            return Err("plano de energia não encontrado".into());
        }
        let g = *p;
        let _ = LocalFree(Some(HLOCAL(p as *mut c_void)));
        Ok(g)
    }
}

pub fn set_scheme(g: &GUID) -> Res {
    let rc = unsafe { PowerSetActiveScheme(None, Some(g)) };
    if rc == ERROR_SUCCESS { Ok(()) } else { Err(rc.to_hresult().message()) }
}

/// Valor na tomada.
pub fn power_value(scheme: &GUID, set: &Setting) -> Option<u32> {
    let mut v = 0;
    let rc = unsafe { PowerReadACValueIndex(None, Some(scheme), Some(&set.0), Some(&set.1), &mut v) };
    (rc == ERROR_SUCCESS).then_some(v)
}

fn write_power(scheme: &GUID, set: &Setting, v: u32) -> Res {
    let rc = unsafe { PowerWriteACValueIndex(None, scheme, Some(&set.0), Some(&set.1), v) };
    if rc == ERROR_SUCCESS { Ok(()) } else { Err(rc.to_hresult().message()) }
}

/// Opcoes que este PC nao tem sao ignoradas.
pub fn set_power(j: &mut Journal, scheme: &GUID, set: &Setting, v: u32) -> Res {
    let Some(value) = power_value(scheme, set) else { return Ok(()) };
    if value == v {
        return Ok(());
    }
    j.add(Undo::Power { scheme: guid_text(scheme), sub: guid_text(&set.0), setting: guid_text(&set.1), value })?;
    write_power(scheme, set, v)
}

pub fn restore_power(scheme: &str, sub: &str, setting: &str, value: u32) -> Res {
    let g = parse_guid(scheme)?;
    write_power(&g, &(parse_guid(sub)?, parse_guid(setting)?), value)?;
    if active_scheme()? == g { set_scheme(&g) } else { Ok(()) }
}

pub fn restore_scheme(guid: &str) -> Res {
    set_scheme(&parse_guid(guid)?)
}

// ------------------------------------------------------------ dispositivos

/// IDs dos dispositivos USB e HID conectados agora.
pub fn usb_hid_devices() -> Vec<String> {
    let mut all = vec![];
    for filter in [w!("USB"), w!("HID")] {
        unsafe {
            let flags = CM_GETIDLIST_FILTER_ENUMERATOR | CM_GETIDLIST_FILTER_PRESENT;
            let mut len = 0;
            if CM_Get_Device_ID_List_SizeW(&mut len, filter, flags) != CR_SUCCESS || len == 0 {
                continue;
            }
            let mut buf = vec![0u16; len as usize];
            if CM_Get_Device_ID_ListW(filter, &mut buf, flags) != CR_SUCCESS {
                continue;
            }
            all.extend(buf.split(|c| *c == 0).filter(|s| !s.is_empty()).map(String::from_utf16_lossy));
        }
    }
    all
}

const NET_CLASS: &str = r"HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}";

/// Chaves das placas de rede fisicas. `media`: 14 = cabo, 9 = Wi-Fi.
pub fn net_adapters(media: u32) -> Vec<String> {
    reg::subkeys(NET_CLASS)
        .into_iter()
        .filter(|k| k.len() == 4 && k.bytes().all(|b| b.is_ascii_digit()))
        .map(|k| format!("{NET_CLASS}\\{k}"))
        .filter(|k| {
            // 0x4 = placa fisica
            reg::read_u32(k, "Characteristics").is_some_and(|c| c & 4 != 0)
                && (reg::read_u32(k, "*PhysicalMediaType") == Some(media) || (media == 9 && reg::read_u32(k, "*IfType") == Some(71)))
        })
        .collect()
}

// ------------------------------------------------------------ interface do Windows

fn spi(action: u32, ui: u32, pv: Option<*mut c_void>) {
    let flags = SPIF_UPDATEINIFILE | SPIF_SENDCHANGE;
    let _ = unsafe { SystemParametersInfoW(SYSTEM_PARAMETERS_INFO_ACTION(action), ui, pv, flags) };
}

pub fn mouse_params(t1: i32, t2: i32, accel: i32) {
    let mut v = [t1, t2, accel];
    spi(SPI_SETMOUSE.0, 0, Some(v.as_mut_ptr() as *mut c_void));
}

pub fn menu_no_delay() {
    spi(SPI_SETMENUSHOWDELAY.0, 0, None);
}

pub fn drag_full_windows() {
    spi(SPI_SETDRAGFULLWINDOWS.0, 1, None);
}

pub fn animations(on: bool) {
    let mut a = ANIMATIONINFO { cbSize: size_of::<ANIMATIONINFO>() as u32, iMinAnimate: on.into() };
    spi(SPI_SETANIMATION.0, a.cbSize, Some(&mut a as *mut _ as *mut c_void));
    // menus, caixas de combinacao, listas, selecao, dicas, sombras e controles
    for action in [0x1003, 0x1005, 0x1007, 0x1015, 0x1017, 0x101B, 0x1025, 0x1043] {
        spi(action, 0, Some(std::ptr::without_provenance_mut(on.into())));
    }
}

pub fn broadcast(area: &str) {
    let text = HSTRING::from(area);
    unsafe {
        SendMessageTimeoutW(HWND_BROADCAST, WM_SETTINGCHANGE, WPARAM(0), LPARAM(text.as_ptr() as isize), SMTO_ABORTIFHUNG, 2000, None);
    }
}

// ------------------------------------------------------------ limpeza e programas

/// Como `run`, aceitando outros codigos de saida como sucesso.
pub fn run_any(exe: &str, args: &[&str], ok: &[i32]) -> Res<i32> {
    let args: Vec<String> = args.iter().map(|a| a.to_string()).collect();
    let code = exit_code(&system_dir().join(exe).to_string_lossy(), &args)?;
    if ok.contains(&code) { Ok(code) } else { Err(format!("{exe}: código {code}")) }
}

pub fn exit_code(path: &str, args: &[String]) -> Res<i32> {
    let out = Command::new(path).args(args).creation_flags(0x0800_0000).output().map_err(|e| e.to_string())?;
    Ok(out.status.code().unwrap_or(-1))
}

/// Para o servico e diz se ele estava rodando.
pub fn stop_service(name: &str) -> Res<bool> {
    let s = open_service(name, SERVICE_STOP | SERVICE_QUERY_STATUS)?;
    let mut st = SERVICE_STATUS::default();
    unsafe {
        QueryServiceStatus(s.1, &mut st).map_err(err)?;
        if st.dwCurrentState == SERVICE_STOPPED {
            return Ok(false);
        }
        let _ = ControlService(s.1, SERVICE_CONTROL_STOP, &mut st);
        for _ in 0..60 {
            QueryServiceStatus(s.1, &mut st).map_err(err)?;
            if st.dwCurrentState == SERVICE_STOPPED {
                return Ok(true);
            }
            std::thread::sleep(Duration::from_millis(250));
        }
    }
    Err(format!("{name}: o serviço não parou"))
}

pub fn start_service(name: &str) -> Res {
    let s = open_service(name, SERVICE_START)?;
    unsafe { StartServiceW(s.1, None) }.map_err(err)
}

pub fn free_bytes() -> Res<u64> {
    Ok(disk_space()?.0)
}

/// (livre, total) do disco do Windows.
pub fn disk_space() -> Res<(u64, u64)> {
    let root: String = system_dir().to_string_lossy().chars().take(3).collect();
    let (mut free, mut total) = (0u64, 0u64);
    unsafe { GetDiskFreeSpaceExW(&HSTRING::from(root), None, Some(&mut total), Some(&mut free)) }.map_err(err)?;
    Ok((free, total))
}

pub fn recycle_bin_size() -> u64 {
    let mut i = SHQUERYRBINFO { cbSize: size_of::<SHQUERYRBINFO>() as u32, ..Default::default() };
    let r = unsafe { SHQueryRecycleBinW(PCWSTR::null(), &mut i) };
    let size = i.i64Size;
    if r.is_ok() { size.max(0) as u64 } else { 0 }
}

pub fn empty_recycle_bin() {
    let _ = unsafe { SHEmptyRecycleBinW(None, PCWSTR::null(), SHERB_NOCONFIRMATION | SHERB_NOPROGRESSUI | SHERB_NOSOUND) };
}

pub fn uptime_ms() -> u64 {
    unsafe { GetTickCount64() }
}

/// (Hz atual, Hz maximo na mesma resolucao) de cada monitor ligado.
pub fn displays() -> Vec<(u32, u32)> {
    let mut out = vec![];
    let new_mode = || DEVMODEW { dmSize: size_of::<DEVMODEW>() as u16, ..Default::default() };
    for i in 0.. {
        let mut d = DISPLAY_DEVICEW { cb: size_of::<DISPLAY_DEVICEW>() as u32, ..Default::default() };
        if !unsafe { EnumDisplayDevicesW(PCWSTR::null(), i, &mut d, 0) }.as_bool() {
            break;
        }
        if !d.StateFlags.contains(DISPLAY_DEVICE_ATTACHED_TO_DESKTOP) {
            continue;
        }
        let name = PCWSTR(d.DeviceName.as_ptr());
        let mut cur = new_mode();
        if !unsafe { EnumDisplaySettingsW(name, ENUM_CURRENT_SETTINGS, &mut cur) }.as_bool() {
            continue;
        }
        let (mut max, mut m) = (cur.dmDisplayFrequency, new_mode());
        for k in 0.. {
            if !unsafe { EnumDisplaySettingsW(name, ENUM_DISPLAY_SETTINGS_MODE(k), &mut m) }.as_bool() {
                break;
            }
            if m.dmPelsWidth == cur.dmPelsWidth && m.dmPelsHeight == cur.dmPelsHeight {
                max = max.max(m.dmDisplayFrequency);
            }
        }
        out.push((cur.dmDisplayFrequency, max));
    }
    out
}

pub fn set_wallpaper(path: &str) -> Res {
    let p = HSTRING::from(path);
    unsafe { SystemParametersInfoW(SPI_SETDESKWALLPAPER, 0, Some(p.as_ptr() as *mut c_void), SPIF_UPDATEINIFILE | SPIF_SENDCHANGE) }.map_err(err)
}
