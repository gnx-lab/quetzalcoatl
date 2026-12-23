use std::process::ExitCode;

fn main() -> ExitCode {
    let mut args = std::env::args_os().skip(1);
    match (args.next().as_deref(), args.next()) {
        (None, _) => quetzalcoatl_preflight::check_host(),
        (Some(arg), None) if arg == "--help" => {
            println!(
                "QuetzalcoatlPreflight.exe: diagnóstico de Windows 11 x64 y WSL2 sin instalar ni iniciar una distro."
            );
            ExitCode::SUCCESS
        }
        (Some(arg), None) if arg == "--version" => {
            println!("QuetzalcoatlPreflight {}", env!("CARGO_PKG_VERSION"));
            ExitCode::SUCCESS
        }
        _ => {
            eprintln!("Uso: QuetzalcoatlPreflight.exe [--help | --version]");
            ExitCode::from(2)
        }
    }
}
