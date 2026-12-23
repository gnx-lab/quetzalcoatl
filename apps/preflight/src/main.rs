#[cfg(not(all(windows, target_arch = "x86_64")))]
compile_error!("QuetzalcoatlPreflight se distribuye para Windows x64.");

use std::ffi::OsString;
use std::io::{self, Read};
use std::os::windows::ffi::OsStringExt;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode, Stdio};
use std::thread;
use std::time::{Duration, Instant};

// Query local instrumentation without changing features, accounts or distro state.
const HOST_QUERY: &str = "
$ErrorActionPreference = 'Stop'
$os = Get-CimInstance Win32_OperatingSystem
$computer = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$vmp = Get-CimInstance Win32_OptionalFeature -Filter 'Name = ''VirtualMachinePlatform'''
$reboot = (Test-Path 'HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Component Based Servicing\\RebootPending') -or (Test-Path 'HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\WindowsUpdate\\Auto Update\\RebootRequired')
$vmpState = if ($null -eq $vmp) { 3 } else { [int]$vmp.InstallState }
[Console]::WriteLine(('{0}:{1}:{2}:{3}:{4}:{5}' -f $os.BuildNumber,$os.ProductType,$cpu.Architecture,$vmpState,[int][bool]$computer.HypervisorPresent,[int]$reboot))
";
const WSL_FLOOR: [u32; 4] = [2, 4, 4, 0];

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetSystemDirectoryW(buffer: *mut u16, size: u32) -> u32;
}

fn system_directory() -> io::Result<PathBuf> {
    let mut buf = [0u16; 260];
    // SAFETY: Win32 writes at most the supplied UTF-16 capacity and reports the length.
    let len = unsafe { GetSystemDirectoryW(buf.as_mut_ptr(), buf.len() as u32) } as usize;
    match len {
        0 => Err(io::Error::last_os_error()),
        n if n < buf.len() => Ok(OsString::from_wide(&buf[..n]).into()),
        _ => Err(io::Error::other("directorio de sistema fuera de rango")),
    }
}

struct Capture {
    success: bool,
    stdout: Vec<u8>,
}

fn query(exe: &Path, args: &[&str], timeout: Duration) -> io::Result<Capture> {
    let deadline = Instant::now() + timeout;
    let mut child = Command::new(exe)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let stdout = child.stdout.take().expect("stdout was piped");
    let reader = thread::spawn(move || {
        let mut bytes = Vec::new();
        stdout.take(16 * 1024 + 1).read_to_end(&mut bytes)?;
        if bytes.len() > 16 * 1024 {
            return Err(io::Error::other("respuesta demasiado grande"));
        }
        Ok(bytes)
    });
    let mut exit = None;
    loop {
        if exit.is_none() {
            exit = child.try_wait()?;
        }
        if let Some(status) = exit
            && reader.is_finished()
        {
            return Ok(Capture {
                success: status.success(),
                stdout: reader
                    .join()
                    .map_err(|_| io::Error::other("falló la lectura"))??,
            });
        }
        if Instant::now() >= deadline {
            if exit.is_none() {
                let _ = child.kill();
                let _ = child.wait();
            }
            return Err(io::Error::new(
                io::ErrorKind::TimedOut,
                "consulta sin respuesta",
            ));
        }
        thread::sleep(Duration::from_millis(25));
    }
}

#[derive(Debug, PartialEq, Eq)]
enum Gate {
    HostUnknown,
    UnsupportedWindows,
    RebootPending,
    VirtualMachinePlatform,
    HypervisorUnavailable,
    WslMissing,
    WslUnavailable,
    WslTooOld,
    Ready([u32; 4]),
}

impl Gate {
    fn report(self) -> ExitCode {
        let (code, message) = match self {
            Self::HostUnknown => (
                10,
                "No se pudo observar la configuración Windows. Revisa WMI y vuelve a ejecutar.",
            ),
            Self::UnsupportedWindows => {
                (11, "Se requiere Windows 11 x64 (build 22000 o posterior).")
            }
            Self::RebootPending => (
                12,
                "Windows informa un reinicio pendiente. Complétalo antes de instalar.",
            ),
            Self::VirtualMachinePlatform => (
                13,
                "VirtualMachinePlatform no está habilitada. Prepara la característica y WSL2 con los instaladores oficiales.",
            ),
            Self::HypervisorUnavailable => (
                14,
                "Windows no informa un hipervisor iniciado. Revisa la virtualización y la configuración de arranque.",
            ),
            Self::WslMissing => (
                15,
                "No se encontró wsl.exe en Windows. Prepara WSL2 con el paquete oficial de Microsoft.",
            ),
            Self::WslUnavailable => (
                16,
                "No se pudo comprobar la versión de WSL. Instala o revisa el paquete oficial de WSL2.",
            ),
            Self::WslTooOld => (17, "El preflight requiere WSL 2.4.4 o posterior."),
            Self::Ready([a, b, c, d]) => {
                println!(
                    "PREFLIGHT_OK Windows y WSL {a}.{b}.{c}.{d}: prerrequisitos del host observados."
                );
                println!(
                    "Importación Trixie, cuenta dedicada, KVM e integridad del instalable se verifican por separado."
                );
                return ExitCode::SUCCESS;
            }
        };
        eprintln!("PREFLIGHT_{code} {message}");
        ExitCode::from(code)
    }
}

fn host_gate(output: &[u8]) -> Result<(), Gate> {
    let text = std::str::from_utf8(output).map_err(|_| Gate::HostUnknown)?;
    let fields: Vec<_> = text.trim().split(':').collect();
    let [build, product, cpu, platform, hypervisor, reboot] = fields.as_slice() else {
        return Err(Gate::HostUnknown);
    };
    let build = build.parse::<u32>().map_err(|_| Gate::HostUnknown)?;
    if build < 22000 || *product != "1" || *cpu != "9" {
        return Err(Gate::UnsupportedWindows);
    }
    match (*reboot, *platform, *hypervisor) {
        ("1", _, _) => Err(Gate::RebootPending),
        ("0", "2" | "3", _) => Err(Gate::VirtualMachinePlatform),
        ("0", "1", "0") => Err(Gate::HypervisorUnavailable),
        ("0", "1", "1") => Ok(()),
        _ => Err(Gate::HostUnknown),
    }
}

fn wsl_gate(success: bool, bytes: &[u8]) -> Gate {
    if !success {
        return Gate::WslUnavailable;
    }
    // wsl.exe redirected output is commonly UTF-16LE, often without a BOM.
    let decoded = if bytes.starts_with(&[0xff, 0xfe]) || bytes.get(1) == Some(&0) {
        let bytes = bytes.strip_prefix(&[0xff, 0xfe]).unwrap_or(bytes);
        let (pairs, remainder) = bytes.as_chunks::<2>();
        if !remainder.is_empty() {
            return Gate::WslUnavailable;
        }
        let utf16: Vec<_> = pairs.iter().copied().map(u16::from_le_bytes).collect();
        match String::from_utf16(&utf16) {
            Ok(text) => text,
            Err(_) => return Gate::WslUnavailable,
        }
    } else {
        String::from_utf8_lossy(bytes).into_owned()
    };
    // The label is localized; the first nonempty line reports the package version.
    let version = decoded
        .lines()
        .find(|line| !line.trim().is_empty())
        .and_then(|line| line.rsplit_once(':'))
        .and_then(|(_, version)| {
            let parts = version.trim().split('.').map(str::parse::<u32>);
            let numbers = parts.collect::<Result<Vec<_>, _>>().ok()?;
            <[u32; 4]>::try_from(numbers).ok()
        });
    match version {
        Some(version) if version >= WSL_FLOOR => Gate::Ready(version),
        Some(_) => Gate::WslTooOld,
        None => Gate::WslUnavailable,
    }
}

fn preflight() -> Gate {
    let Ok(system) = system_directory() else {
        return Gate::HostUnknown;
    };
    let powershell = system.join(r"WindowsPowerShell\v1.0\powershell.exe");
    let Ok(host) = query(
        &powershell,
        &[
            "-NoLogo",
            "-NoProfile",
            "-NonInteractive",
            "-Command",
            HOST_QUERY,
        ],
        Duration::from_secs(20),
    ) else {
        return Gate::HostUnknown;
    };
    if !host.success {
        return Gate::HostUnknown;
    }
    if let Err(gate) = host_gate(&host.stdout) {
        return gate;
    }
    match query(
        &system.join("wsl.exe"),
        &["--version"],
        Duration::from_secs(10),
    ) {
        Ok(out) => wsl_gate(out.success, &out.stdout),
        Err(err) if err.kind() == io::ErrorKind::NotFound => Gate::WslMissing,
        Err(_) => Gate::WslUnavailable,
    }
}

fn main() -> ExitCode {
    match std::env::args_os().nth(1).as_deref() {
        None => preflight().report(),
        Some(arg) if arg == "--help" => {
            println!(
                "QuetzalcoatlPreflight.exe: diagnóstico de Windows 11 x64 y WSL2 sin instalar ni iniciar una distro."
            );
            ExitCode::SUCCESS
        }
        Some(arg) if arg == "--version" => {
            println!("QuetzalcoatlPreflight {}", env!("CARGO_PKG_VERSION"));
            ExitCode::SUCCESS
        }
        Some(_) => {
            eprintln!("Uso: QuetzalcoatlPreflight.exe [--help | --version]");
            ExitCode::from(2)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn windows_gate_fails_closed() {
        for (input, expected) in [
            (&b"19045:1:9:1:1:0"[..], Gate::UnsupportedWindows),
            (&b"26300:3:9:1:1:0"[..], Gate::UnsupportedWindows),
            (&b"26300:1:12:1:1:0"[..], Gate::UnsupportedWindows),
            (&b"26300:1:9:1:1:1"[..], Gate::RebootPending),
            (&b"26300:1:9:2:1:0"[..], Gate::VirtualMachinePlatform),
            (&b"26300:1:9:3:1:0"[..], Gate::VirtualMachinePlatform),
            (&b"26300:1:9:1:0:0"[..], Gate::HypervisorUnavailable),
            (&b"26300:1:9:4:1:0"[..], Gate::HostUnknown),
            (&b"WMI unavailable"[..], Gate::HostUnknown),
        ] {
            assert_eq!(host_gate(input), Err(expected));
        }
        assert_eq!(host_gate(b"26300:1:9:1:1:0\r\n"), Ok(()));
    }

    #[test]
    fn wsl_version_is_localized_and_bounded_by_a_real_success() {
        let sample = "Versión de WSL: 2.7.14.0\r\nVersión de kernel: 6.18.33.2-2\r\n";
        let utf16: Vec<_> = sample.encode_utf16().flat_map(u16::to_le_bytes).collect();
        assert_eq!(wsl_gate(true, &utf16), Gate::Ready([2, 7, 14, 0]));
        assert_eq!(
            wsl_gate(true, b"WSL version: 2.4.4.0\n"),
            Gate::Ready([2, 4, 4, 0])
        );
        assert_eq!(wsl_gate(true, b"WSL version: 2.4.3.0\n"), Gate::WslTooOld);
        assert_eq!(wsl_gate(false, &utf16), Gate::WslUnavailable);
        assert_eq!(wsl_gate(true, b"Usage: wsl.exe\n"), Gate::WslUnavailable);
        assert_eq!(wsl_gate(true, &[0xff, 0xfe, 0]), Gate::WslUnavailable);
    }
}
