#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding(DefaultParameterSetName = 'Install')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Install')] [string] $ComputeEnv,
    [Parameter(ParameterSetName = 'Install')] [Security.SecureString] $Password,
    [Parameter(Mandatory, ParameterSetName = 'Control')] [ValidateSet('Start', 'Stop')] [string] $Action,
    [ValidatePattern('^QuetzalcoatlNode(-[A-Za-z0-9]{1,3})?$')] [string] $NodeUser = 'QuetzalcoatlNode'
)
$ErrorActionPreference = 'Stop'
$ports = 19459, 18447
$qualifiedUser = "$env:COMPUTERNAME\$NodeUser"
$account = Get-LocalUser | Where-Object Name -EQ $NodeUser
function Grant-B3BatchLogon([Security.Principal.SecurityIdentifier] $Sid) {
    # Password-based tasks require this right. Add it only to the new SID;
    # importing a security template would replace the host's existing assignments.
    if (-not ('Quetzalcoatl.BatchLogon' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace Quetzalcoatl {
    public static class BatchLogon {
        [StructLayout(LayoutKind.Sequential)]
        struct Attributes {
            public uint Length;
            public IntPtr RootDirectory, ObjectName;
            public uint Flags;
            public IntPtr SecurityDescriptor, SecurityQualityOfService;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct UnicodeString {
            public ushort Length, MaximumLength;
            public IntPtr Buffer;
        }

        [DllImport("advapi32.dll")]
        static extern uint LsaOpenPolicy(IntPtr system, ref Attributes attributes, uint access, out IntPtr policy);
        [DllImport("advapi32.dll")]
        static extern uint LsaAddAccountRights(IntPtr policy, byte[] accountSid, ref UnicodeString right, uint count);
        [DllImport("advapi32.dll")]
        static extern uint LsaNtStatusToWinError(uint status);
        [DllImport("advapi32.dll")]
        static extern uint LsaClose(IntPtr policy);

        static void Check(uint status) {
            if (status != 0) throw new Win32Exception((int)LsaNtStatusToWinError(status));
        }

        public static void Grant(byte[] sid) {
            const string name = "SeBatchLogonRight";
            var attributes = new Attributes { Length = (uint)Marshal.SizeOf(typeof(Attributes)) };
            IntPtr policy;
            Check(LsaOpenPolicy(IntPtr.Zero, ref attributes, 0x0810, out policy)); // LOOKUP_NAMES | CREATE_ACCOUNT
            try {
                var right = new UnicodeString {
                    Length = (ushort)(name.Length * 2),
                    MaximumLength = (ushort)((name.Length + 1) * 2),
                    Buffer = Marshal.StringToHGlobalUni(name)
                };
                try { Check(LsaAddAccountRights(policy, sid, ref right, 1)); }
                finally { Marshal.FreeHGlobal(right.Buffer); }
            } finally { LsaClose(policy); }
        }
    }
}
'@
    }
    $bytes = [byte[]]::new($Sid.BinaryLength)
    $Sid.GetBinaryForm($bytes, 0)
    [Quetzalcoatl.BatchLogon]::Grant($bytes)
}
function Get-B3RelayPorts([string] $Sid, [switch] $IgnoreForeign) {
    foreach ($port in $ports) {
        $listeners = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $port -State Listen -ErrorAction SilentlyContinue
        foreach ($listener in $listeners) {
            $process = Get-CimInstance Win32_Process -Filter "ProcessId = $($listener.OwningProcess)"
            if (-not $process) { continue }
            if ($process.Name -eq 'wslrelay.exe') {
                $owner = Invoke-CimMethod -InputObject $process -MethodName GetOwnerSid
                if ($owner.ReturnValue -eq 0 -and $owner.Sid -eq $Sid) { $port; continue }
            }
            if (-not $IgnoreForeign) {
                throw "El puerto Windows 127.0.0.1:$port no pertenece al relay WSL de $NodeUser."
            }
        }
    }
}
function Get-B3Task([string] $Kind) {
    $task = Get-ScheduledTask -TaskPath '\' -TaskName "Quetzalcoatl.B3.$($account.SID.Value).$Kind"
    $principal = [Security.Principal.NTAccount]::new($task.Principal.UserId)
    if ($task.Principal.UserId -ne $account.SID.Value -and
        $principal.Translate([Security.Principal.SecurityIdentifier]).Value -ne $account.SID.Value) {
        throw "La tarea $Kind no pertenece a $NodeUser."
    }
    $task
}
function Start-B3 {
    $run = Get-B3Task 'Run'
    $null = Get-B3RelayPorts $account.SID.Value
    if ($run.State -eq 'Disabled') { $run | Enable-ScheduledTask | Out-Null }
    $previous = ($run | Get-ScheduledTaskInfo).LastRunTime
    $run | Start-ScheduledTask
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    do {
        $state = (Get-B3Task 'Run').State
        if ($state -eq 'Running' -and
            @(Get-B3RelayPorts $account.SID.Value | Select-Object -Unique).Count -eq $ports.Count) { return }
        $info = $run | Get-ScheduledTaskInfo
        if ($state -eq 'Ready' -and $info.LastRunTime -gt $previous) {
            throw "La tarea WSL de $NodeUser termino con codigo $($info.LastTaskResult)."
        }
        Start-Sleep -Milliseconds 500
    } while ($deadline.Elapsed.TotalSeconds -lt 180)
    throw "El perfil B3 de $NodeUser no abrio sus dos puertos."
}
function Stop-B3 {
    $run = Get-B3Task 'Run'
    $stop = Get-B3Task 'Stop'
    $run | Disable-ScheduledTask | Out-Null
    $previous = ($stop | Get-ScheduledTaskInfo).LastRunTime
    $stop | Start-ScheduledTask
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    do {
        $state = (Get-B3Task 'Stop').State
        $info = $stop | Get-ScheduledTaskInfo
        if ($state -eq 'Ready' -and $info.LastRunTime -gt $previous) {
            if ($info.LastTaskResult -ne 0) { throw "La parada de B3 termino con codigo $($info.LastTaskResult)." }
            $run | Stop-ScheduledTask
            while ($deadline.Elapsed.TotalSeconds -lt 180) {
                if (-not (Get-B3RelayPorts $account.SID.Value -IgnoreForeign)) { return }
                Start-Sleep -Milliseconds 250
            }
            throw "El relay Windows de $NodeUser conserva puertos abiertos tras detener B3."
        }
        Start-Sleep -Milliseconds 500
    } while ($deadline.Elapsed.TotalSeconds -lt 180)
    throw "No se confirmo la parada de B3 para $NodeUser."
}
if ($PSCmdlet.ParameterSetName -eq 'Control') {
    if (-not $account) { throw "No existe la cuenta del nodo $NodeUser." }
    if ($Action -eq 'Start') { Start-B3; "NODE_B3_RUNNING $NodeUser" }
    else { Stop-B3; "NODE_B3_STOPPED $NodeUser" }
    return
}
if ($account) {
    throw "La cuenta $NodeUser ya existe. No se modificara ni se adoptara su WSL."
}
$setup = Join-Path $PSScriptRoot 'QuetzalcoatlSetup.exe'
$config = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $ComputeEnv).Path).TrimEnd("`r", "`n")
if ($config -cnotmatch '^PASSWORD_HASH=\$6\$[./a-zA-Z0-9]{1,16}\$[./a-zA-Z0-9]{86}$') { throw 'COMPUTE_ENV invalido.' }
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
$credential = [pscredential]::new($qualifiedUser, $Password)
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
    Grant-B3BatchLogon $account.SID
    $wsl = Join-Path $env:WINDIR 'System32\wsl.exe'
    $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) `
        -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
    foreach ($kind in 'Stop', 'Run') {
        $argument = "-d Quetzalcoatl -u root --cd / --exec /usr/libexec/quetzalcoatl/b3/profile.sh $($kind.ToLowerInvariant())"
        $definition = @{ Action = New-ScheduledTaskAction -Execute $wsl -Argument $argument; Settings = $settings }
        if ($kind -eq 'Run') { $definition.Trigger = New-ScheduledTaskTrigger -AtStartup }
        Register-ScheduledTask @definition -TaskPath '\' -TaskName "Quetzalcoatl.B3.$($account.SID.Value).$kind" `
            -RunLevel Limited -User $qualifiedUser -Password ($credential.GetNetworkCredential().Password) | Out-Null
    }
    Start-B3
    Get-Content -LiteralPath $stdout | Where-Object { $_ -match '^SETUP_B3_INSTALLED ' }
    "NODE_B3_OK $NodeUser $($account.SID.Value)"
} catch {
    throw "B3 no confirmado. Se conservan $NodeUser y su estado WSL. $($_.Exception.Message)"
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
