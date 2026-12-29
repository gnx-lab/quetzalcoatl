#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $ComputeEnv,
    [Security.SecureString] $Password,
    [ValidatePattern('^QuetzalcoatlNode(-[A-Za-z0-9]{1,3})?$')] [string] $NodeUser = 'QuetzalcoatlNode'
)
$ErrorActionPreference = 'Stop'
if (Get-LocalUser | Where-Object Name -EQ $NodeUser) {
    throw "La cuenta $NodeUser ya existe. No se modificara ni se adoptara su WSL."
}
$setup = Join-Path $PSScriptRoot 'QuetzalcoatlSetup.exe'
$config = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $ComputeEnv).Path).TrimEnd("`r", "`n")
if ($config -cnotmatch '^PASSWORD_HASH=\$6\$[./a-zA-Z0-9]{1,16}\$[./a-zA-Z0-9]{86}$') { throw 'COMPUTE_ENV invalido.' }
$required = 'QuetzalcoatlSetup.exe', 'quetzalcoatl-trixie-amd64.tar.gz', 'quetzalcoatl-b3-amd64.tar.gz'
foreach ($name in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot $name) -PathType Leaf)) { throw "Falta $name." }
}
if (-not $Password) { $Password = Read-Host "Contrasena Windows para $NodeUser" -AsSecureString }
$account = New-LocalUser -Name $NodeUser -Password $Password -Description 'Quetzalcoatl WSL2 node owner'
$credential = [pscredential]::new("$env:COMPUTERNAME\$NodeUser", $Password)
$stage = Join-Path $env:ProgramData ('Quetzalcoatl-' + [guid]::NewGuid().ToString('N'))
try {
    $users = 'S-1-5-32-545'
    if (-not (Get-LocalGroupMember -SID $users | Where-Object SID -EQ $account.SID)) {
        Add-LocalGroupMember -SID $users -Member $account
    }
    $registry = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
    try {
        $picker = $registry.CreateSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon\SpecialAccounts\UserList')
        try { $picker.SetValue($NodeUser, 0, 'DWord') } finally { $picker.Dispose() }
    } finally { $registry.Dispose() }
    New-Item -ItemType Directory -Path $stage | Out-Null
    $acl = Get-Acl -LiteralPath $stage
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in @('S-1-5-18', 'S-1-5-32-544', $account.SID.Value)) {
        $rights = if ($sid -eq $account.SID.Value) { 'ReadAndExecute' } else { 'FullControl' }
        $rule = [Security.AccessControl.FileSystemAccessRule]::new(
            [Security.Principal.SecurityIdentifier]::new($sid), $rights, 'ContainerInherit,ObjectInherit', 'None', 'Allow')
        $acl.AddAccessRule($rule)
    }
    Set-Acl -LiteralPath $stage -AclObject $acl
    $envPath = Join-Path $stage 'compute.env'
    [IO.File]::WriteAllText($envPath, $config + "`n", [Text.Encoding]::ASCII)
    $stdout = Join-Path $stage 'setup.out'
    $stderr = Join-Path $stage 'setup.err'
    $process = Start-Process -FilePath $setup -ArgumentList @('--install-b3', ('"' + $envPath + '"')) `
        -Credential $credential -LoadUserProfile -WorkingDirectory $PSScriptRoot -Wait -PassThru `
        -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    if ($process.ExitCode -ne 0) {
        Get-Content -LiteralPath $stdout, $stderr | Select-Object -Last 20 | Write-Host
        throw "Setup termino con codigo $($process.ExitCode)."
    }
    Get-Content -LiteralPath $stdout | Where-Object { $_ -match '^SETUP_B3_INSTALLED ' }
    "NODE_B3_OK $NodeUser $($account.SID.Value)"
} catch {
    throw "B3 no confirmado. Se conservan $NodeUser y su estado WSL. $($_.Exception.Message)"
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
