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
$ports = 19459, 18447
foreach ($port in $ports) {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $port)
    $listener.ExclusiveAddressUse = $true
    try {
        $listener.Start()
    } catch [Net.Sockets.SocketException] {
        throw "El puerto Windows 127.0.0.1:$port no esta disponible. Libera el puerto antes de instalar."
    } finally {
        $listener.Stop()
    }
}
& $setup --verify-b3
if ($LASTEXITCODE -ne 0) { throw "Setup rechazo el layout ($LASTEXITCODE). No se creo la cuenta." }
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
    # WSL starts the Windows listener asynchronously. A Linux-side TCP probe
    # cannot tell which Windows account owns the relay on this shared port.
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    do {
        $missing = foreach ($port in $ports) {
            $relay = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $port -State Listen -ErrorAction SilentlyContinue
            if (-not $relay) { $port; continue }
            foreach ($pidOfRelay in $relay.OwningProcess) {
                $processOfRelay = Get-CimInstance Win32_Process -Filter "ProcessId = $pidOfRelay"
                if ($processOfRelay -and $processOfRelay.Name -eq 'wslrelay.exe') {
                    $owner = Invoke-CimMethod -InputObject $processOfRelay -MethodName GetOwnerSid
                    if ($owner.ReturnValue -eq 0 -and $owner.Sid -eq $account.SID.Value) { continue }
                }
                throw "El puerto Windows 127.0.0.1:$port no pertenece al relay WSL de $NodeUser."
            }
        }
        if (-not $missing) { break }
        if ($deadline.Elapsed.TotalSeconds -ge 15) {
            throw "No aparecio el relay WSL de $NodeUser en los puertos Windows: $($missing -join ', ')."
        }
        Start-Sleep -Milliseconds 250
    } while ($true)
    Get-Content -LiteralPath $stdout | Where-Object { $_ -match '^SETUP_B3_INSTALLED ' }
    "NODE_B3_OK $NodeUser $($account.SID.Value)"
} catch {
    throw "B3 no confirmado. Se conservan $NodeUser y su estado WSL. $($_.Exception.Message)"
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
