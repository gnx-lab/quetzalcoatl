#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Rootfs,
    [Parameter(Mandatory)] [string] $Payload,
    [Parameter(Mandatory)] [string] $Output
)
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath $Output) { throw 'Choose a new output directory.' }
$rootfsSource = (Resolve-Path -LiteralPath $Rootfs).Path
$payloadSource = (Resolve-Path -LiteralPath $Payload).Path
$layout = (New-Item -ItemType Directory -Path $Output).FullName
$rootfsDest = Join-Path $layout 'quetzalcoatl-trixie-amd64.tar.gz'
$payloadDest = Join-Path $layout 'quetzalcoatl-b3-amd64.tar.gz'
Copy-Item -LiteralPath $rootfsSource -Destination $rootfsDest
Copy-Item -LiteralPath $payloadSource -Destination $payloadDest
$env:COATL_SETUP_ROOTFS_SHA = (Get-FileHash -LiteralPath $rootfsDest -Algorithm SHA256).Hash.ToLowerInvariant()
$env:COATL_SETUP_B3_SHA = (Get-FileHash -LiteralPath $payloadDest -Algorithm SHA256).Hash.ToLowerInvariant()
$target = Join-Path $layout 'build'
try {
    cargo build --release --locked --manifest-path (Join-Path $PSScriptRoot 'Cargo.toml') --target-dir $target
    if ($LASTEXITCODE -ne 0) { throw 'Setup build failed.' }
    Copy-Item -LiteralPath (Join-Path $target 'release/QuetzalcoatlSetup.exe') -Destination $layout
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Install-B3.ps1') -Destination $layout
    Remove-Item -LiteralPath $target -Recurse -Force
} finally {
    Remove-Item Env:COATL_SETUP_ROOTFS_SHA, Env:COATL_SETUP_B3_SHA -ErrorAction SilentlyContinue
}
$layout
