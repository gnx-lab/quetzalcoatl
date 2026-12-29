use sha2::{Digest, Sha256};
use std::ffi::{OsStr, OsString, c_void};
use std::fs::{self, File, OpenOptions};
use std::io::{self, Read};
use std::os::windows::ffi::{OsStrExt, OsStringExt};
use std::os::windows::fs::OpenOptionsExt;
use std::path::{Path, PathBuf, Prefix};
use std::process::{Command, ExitCode};

mod b3;

const DISTRO: &str = "Quetzalcoatl";
const ROOTFS: &str = "quetzalcoatl-trixie-amd64.tar.gz";
const CHECKSUM: &str = include_str!("../../images/wsl/rootfs.sha256");
const MIN_FREE_BYTES: u64 = 2 * 1024 * 1024 * 1024;

#[repr(C)]
struct Guid(u32, u16, u16, [u8; 8]);
const LOCAL_APP_DATA: Guid = Guid(
    0xf1b32785,
    0x6fba,
    0x4fcf,
    [0x9d, 0x55, 0x7b, 0x8e, 0x7f, 0x15, 0x70, 0x91],
);

#[link(name = "shell32")]
unsafe extern "system" {
    fn SHGetKnownFolderPath(
        id: *const Guid,
        flags: u32,
        token: *mut c_void,
        out: *mut *mut u16,
    ) -> i32;
}
#[link(name = "ole32")]
unsafe extern "system" {
    fn CoTaskMemFree(ptr: *mut c_void);
}
#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetDriveTypeW(root: *const u16) -> u32;
    fn GetDiskFreeSpaceExW(
        path: *const u16,
        available: *mut u64,
        total: *mut u64,
        free: *mut u64,
    ) -> i32;
}
#[link(name = "wslapi", kind = "raw-dylib")]
unsafe extern "system" {
    fn WslIsDistributionRegistered(name: *const u16) -> i32;
}

fn wide(value: &OsStr) -> Vec<u16> {
    value.encode_wide().chain(std::iter::once(0)).collect()
}

fn local_app_data() -> io::Result<PathBuf> {
    let mut path = std::ptr::null_mut();
    // SAFETY: this requests the current user's folder without creating it. Windows owns
    // the NUL-terminated result until it is released with CoTaskMemFree below.
    unsafe {
        let result = SHGetKnownFolderPath(&LOCAL_APP_DATA, 0, std::ptr::null_mut(), &mut path);
        let location = if result >= 0 && !path.is_null() {
            let len = (0..).find(|&i| *path.add(i) == 0).unwrap();
            Ok(OsString::from_wide(std::slice::from_raw_parts(path, len)).into())
        } else {
            Err(io::Error::other(format!(
                "LocalAppData no disponible (0x{result:08X})"
            )))
        };
        CoTaskMemFree(path.cast());
        location
    }
}

fn local_fixed_path(path: &Path) -> io::Result<PathBuf> {
    let path = path.canonicalize()?;
    let drive = match path.components().next() {
        Some(std::path::Component::Prefix(prefix)) => match prefix.kind() {
            Prefix::Disk(drive) | Prefix::VerbatimDisk(drive) => drive,
            _ => return Err(io::Error::other("se requiere una ruta en una unidad local")),
        },
        _ => return Err(io::Error::other("se requiere una ruta absoluta")),
    };
    let root = [u16::from(drive), b':' as u16, b'\\' as u16, 0];
    // SAFETY: root is a terminated drive-letter path.
    if unsafe { GetDriveTypeW(root.as_ptr()) } != 3 {
        return Err(io::Error::other("se requiere una unidad fija local"));
    }
    Ok(path)
}

fn require_space(path: &Path, minimum: u64) -> io::Result<()> {
    let path = wide(path.as_os_str());
    let mut available = 0;
    // SAFETY: path is NUL-terminated and the only requested output points to a u64.
    if unsafe {
        GetDiskFreeSpaceExW(
            path.as_ptr(),
            &mut available,
            std::ptr::null_mut(),
            std::ptr::null_mut(),
        )
    } == 0
    {
        return Err(io::Error::last_os_error());
    }
    if available < minimum {
        return Err(io::Error::other(format!(
            "espacio insuficiente: se requieren {} GiB libres",
            minimum / (1024 * 1024 * 1024)
        )));
    }
    Ok(())
}

fn registered() -> bool {
    let name = wide(OsStr::new(DISTRO));
    // SAFETY: name is NUL-terminated. This queries WSL for the current Windows account.
    unsafe { WslIsDistributionRegistered(name.as_ptr()) != 0 }
}

fn verify(mut data: impl Read, checksum: &str) -> io::Result<()> {
    let mut sha = Sha256::new();
    io::copy(&mut data, &mut sha)?;
    if format!("{:x}", sha.finalize()) != checksum {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "el SHA-256 del archivo no coincide con el fijado en Setup",
        ));
    }
    Ok(())
}

fn open_payload() -> io::Result<(PathBuf, File)> {
    let exe = std::env::current_exe()?;
    let dir = exe
        .parent()
        .ok_or_else(|| io::Error::other("no se localizó el directorio de Setup"))?;
    let name = dir.join(ROOTFS);
    let path =
        local_fixed_path(&name).map_err(|error| io::Error::other(format!("{ROOTFS}: {error}")))?;
    // Only readers may open the payload until wsl.exe returns. In particular, the
    // validated file cannot be opened for writing or deleted between hash and import.
    let mut file = OpenOptions::new().read(true).share_mode(1).open(&path)?;
    let (digest, pinned_name) = CHECKSUM
        .trim_end()
        .split_once("  ")
        .expect("rootfs.sha256 format");
    assert_eq!(pinned_name, ROOTFS, "rootfs.sha256 filename");
    verify(&mut file, digest)?;
    Ok((path, file))
}

fn ensure_available(path: &Path) -> io::Result<()> {
    if registered() {
        return Err(io::Error::new(
            io::ErrorKind::AlreadyExists,
            format!("{DISTRO} ya está registrada; no se reemplazó"),
        ));
    }
    match path.symlink_metadata() {
        Ok(_) => Err(io::Error::new(
            io::ErrorKind::AlreadyExists,
            format!("ya existe el destino {}; no se adoptó", path.display()),
        )),
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
        Err(error) => Err(error),
    }
}

fn run(install: bool) -> io::Result<()> {
    let (payload, _read_guard) = open_payload()?;
    let parent = local_fixed_path(&local_app_data()?)?;
    let destination = parent.join(DISTRO);
    require_space(&parent, MIN_FREE_BYTES)?;
    ensure_available(&destination)?;
    if !install {
        println!("SETUP_CHECK_OK SHA-256 y destino local comprobados. No se importó la distro.");
        return Ok(());
    }
    let wsl = quetzalcoatl_preflight::system_directory()?.join("wsl.exe");
    import_rootfs(&wsl, &payload, &destination)?;
    println!(
        "SETUP_IMPORT_OK {DISTRO}: VHD local creado; arranque y servicios requieren verificación separada."
    );
    Ok(())
}

fn import_rootfs(wsl: &Path, payload: &Path, destination: &Path) -> io::Result<()> {
    fs::create_dir(destination)?;
    println!("Importando {DISTRO} desde el tarball local; no se inicia la distro.");
    let status = Command::new(wsl)
        .args(["--import", DISTRO])
        .arg(destination)
        .arg(payload)
        .args(["--version", "2"])
        .status()?;
    if !status.success() || !registered() || !destination.join("ext4.vhdx").is_file() {
        return Err(io::Error::other(format!(
            "WSL no confirmó la importación ({status}). Se conserva el estado de {} para revisión.",
            destination.display()
        )));
    }
    Ok(())
}

fn main() -> ExitCode {
    if let Some(status) = b3::dispatch() {
        return status;
    }
    let mut args = std::env::args_os().skip(1);
    let install = match (args.next().as_deref(), args.next()) {
        (Some(arg), None) if arg == "--install" => true,
        (Some(arg), None) if arg == "--check" => false,
        (Some(arg), None) if arg == "--version" => {
            println!("QuetzalcoatlSetup {}", env!("CARGO_PKG_VERSION"));
            return ExitCode::SUCCESS;
        }
        (arg, rest) => {
            println!(
                "Uso: QuetzalcoatlSetup.exe --check | --install | --version\nImportación WSL2 desde {ROOTFS} junto al EXE para el usuario Windows actual."
            );
            return if rest.is_none() && arg.is_none_or(|arg| arg == "--help") {
                ExitCode::SUCCESS
            } else {
                ExitCode::from(2)
            };
        }
    };
    let host = quetzalcoatl_preflight::check_host();
    if host != ExitCode::SUCCESS {
        return host;
    }
    if let Err(error) = run(install) {
        eprintln!("SETUP_ERROR {error}");
        return ExitCode::from(20);
    }
    ExitCode::SUCCESS
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn verified_payload_rejects_changed_bytes() {
        let digest = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
        verify(&b"abc"[..], digest).unwrap();
        assert_eq!(
            verify(&b"abC"[..], digest).unwrap_err().kind(),
            io::ErrorKind::InvalidData
        );
    }
}
