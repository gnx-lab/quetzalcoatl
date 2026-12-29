use crate::{
    DISTRO, ROOTFS, ensure_available, import_rootfs, local_app_data, local_fixed_path,
    require_space, verify,
};
use std::fs::{File, OpenOptions};
use std::io::{self, Read, Seek, Write};
use std::os::windows::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode, Stdio};

const ARCHIVE: &str = "quetzalcoatl-b3-amd64.tar.gz";
const INSTALLER: &str = "/usr/local/libexec/quetzalcoatl/install-b3.sh";
const MIN_FREE: u64 = 24 * 1024 * 1024 * 1024;

pub(crate) fn dispatch() -> Option<ExitCode> {
    let mut args = std::env::args_os().skip(1);
    let command = args.next()?;
    let config = match command.to_str()? {
        "--verify-b3" if args.next().is_none() => None,
        "--install-b3" => match (args.next(), args.next()) {
            (Some(config), None) => Some(PathBuf::from(config)),
            _ => return Some(usage()),
        },
        "--verify-b3" => return Some(usage()),
        _ => return None,
    };
    let host = quetzalcoatl_preflight::check_host();
    if host != ExitCode::SUCCESS {
        return Some(host);
    }
    Some(match run(config.as_deref()) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("SETUP_B3_ERROR {error}");
            ExitCode::from(20)
        }
    })
}

fn usage() -> ExitCode {
    eprintln!("Uso: QuetzalcoatlSetup.exe --verify-b3 | --install-b3 COMPUTE_ENV");
    ExitCode::from(2)
}

fn checked(dir: &Path, name: &str, pin: &str) -> io::Result<(PathBuf, File)> {
    let path = local_fixed_path(&dir.join(name))?;
    let mut file = OpenOptions::new().read(true).share_mode(1).open(&path)?;
    verify(&mut file, pin).map_err(|err| io::Error::new(err.kind(), format!("{name}: {err}")))?;
    file.rewind()?;
    Ok((path, file))
}

fn run(config: Option<&Path>) -> io::Result<()> {
    let (Some(rootfs_pin), Some(b3_pin)) = (
        option_env!("COATL_SETUP_ROOTFS_SHA"),
        option_env!("COATL_SETUP_B3_SHA"),
    ) else {
        return Err(io::Error::other("este Setup no fue empaquetado para B3"));
    };
    let exe = std::env::current_exe()?;
    let dir = exe
        .parent()
        .ok_or_else(|| io::Error::other("no se localizó el directorio de Setup"))?;
    let Some(config) = config else {
        checked(dir, ROOTFS, rootfs_pin)?;
        checked(dir, ARCHIVE, b3_pin)?;
        println!("SETUP_B3_PAYLOAD_OK");
        return Ok(());
    };
    let parent = local_fixed_path(&local_app_data()?)?;
    let destination = parent.join(DISTRO);
    ensure_available(&destination)?;
    require_space(&parent, MIN_FREE)?;
    let mut password = String::new();
    File::open(local_fixed_path(config)?)?
        .take(512)
        .read_to_string(&mut password)?;
    let password = password.trim_end_matches(['\n', '\r']);
    if !valid_password_hash(password) {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "COMPUTE_ENV inválido",
        ));
    }
    let (rootfs, _guard) = checked(dir, ROOTFS, rootfs_pin)?;
    let (_, archive) = checked(dir, ARCHIVE, b3_pin)?;
    let wsl = quetzalcoatl_preflight::system_directory()?.join("wsl.exe");
    import_rootfs(&wsl, &rootfs, &destination)?;
    let status = wsl_phase(&wsl, "extract")
        .stdin(Stdio::from(archive))
        .status()?;
    if !status.success() {
        return Err(io::Error::other(format!(
            "extracción B3 fallida ({status}); se conserva la distro"
        )));
    }
    let mut child = wsl_phase(&wsl, "install").stdin(Stdio::piped()).spawn()?;
    let input = writeln!(child.stdin.take().expect("piped stdin"), "{password}");
    let status = child.wait()?;
    input?;
    if !status.success() {
        return Err(io::Error::other(format!(
            "perfil B3 fallido ({status}); se conserva la distro"
        )));
    }
    println!("SETUP_B3_INSTALLED {DISTRO}");
    Ok(())
}

fn wsl_phase(wsl: &Path, phase: &str) -> Command {
    let mut command = Command::new(wsl);
    command.args([
        "--distribution",
        DISTRO,
        "--user",
        "root",
        "--cd",
        "/",
        "--exec",
        INSTALLER,
        phase,
    ]);
    command
}

fn valid_password_hash(input: &str) -> bool {
    input
        .strip_prefix("PASSWORD_HASH=$6$")
        .and_then(|hash| hash.split_once('$'))
        .is_some_and(|(salt, sum)| {
            !salt.is_empty()
                && salt.len() <= 16
                && sum.len() == 86
                && salt
                    .bytes()
                    .chain(sum.bytes())
                    .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'/'))
        })
}
