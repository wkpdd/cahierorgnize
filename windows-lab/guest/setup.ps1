# One-time setup of the Windows test machine (runs from C:\OEM\install.bat).
# Installs Node.js and the OpenSSH server, and authorises the lab's SSH key so the
# Linux host can run commands here. Everything is logged to C:\OEM\setup.log.
# Keep this file ASCII-only: Windows PowerShell 5.1 reads BOM-less files as ANSI.

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Start-Transcript -Path 'C:\OEM\setup.log' -Append | Out-Null

$oem = 'C:\OEM'
$nodeMajor = '22'
if (Test-Path "$oem\node-major.txt") { $nodeMajor = (Get-Content "$oem\node-major.txt" -Raw).Trim() }

function Step([string] $name, [scriptblock] $action) {
    Write-Host "==> $name"
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try { & $action; Write-Host "    ok"; return }
        catch {
            Write-Host "    attempt $attempt failed: $($_.Exception.Message)"
            Start-Sleep -Seconds (10 * $attempt)
        }
    }
    Write-Host "    GAVE UP on: $name"
    $script:failed += $name
}
$script:failed = @()

Step "Install Node.js $nodeMajor" {
    if (Get-Command node -ErrorAction SilentlyContinue) { Write-Host "    already installed"; return }
    $release = Invoke-RestMethod 'https://nodejs.org/dist/index.json' |
        Where-Object { $_.version -like "v$nodeMajor.*" } | Select-Object -First 1
    if (-not $release) { throw "no Node.js release found for major version $nodeMajor" }
    $msi = Join-Path $env:TEMP "node-$($release.version)-x64.msi"
    Invoke-WebRequest "https://nodejs.org/dist/$($release.version)/node-$($release.version)-x64.msi" -OutFile $msi
    $p = Start-Process msiexec.exe -ArgumentList '/i', "`"$msi`"", '/qn', '/norestart' -Wait -PassThru
    if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 3010) { throw "msiexec exit code $($p.ExitCode)" }
}

Step 'Install OpenSSH server' {
    if (Get-Service sshd -ErrorAction SilentlyContinue) { Write-Host "    already installed"; return }
    try {
        $cap = Get-WindowsCapability -Online -Name 'OpenSSH.Server*' | Select-Object -First 1
        Add-WindowsCapability -Online -Name $cap.Name | Out-Null
    } catch {
        Write-Host "    Windows feature install failed ($($_.Exception.Message)), using the official MSI"
    }
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
        $rel = Invoke-RestMethod 'https://api.github.com/repos/PowerShell/Win32-OpenSSH/releases/latest' -Headers @{ 'User-Agent' = 'windows-lab' }
        $asset = $rel.assets | Where-Object { $_.name -like 'OpenSSH-Win64-*.msi' } | Select-Object -First 1
        $msi = Join-Path $env:TEMP $asset.name
        Invoke-WebRequest $asset.browser_download_url -OutFile $msi
        $p = Start-Process msiexec.exe -ArgumentList '/i', "`"$msi`"", '/qn', '/norestart' -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "msiexec exit code $($p.ExitCode)" }
    }
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { throw 'sshd service still missing' }
}

Step 'Configure OpenSSH' {
    Set-Service sshd -StartupType Automatic
    Start-Service sshd   # the first start creates C:\ProgramData\ssh and the host keys
    New-Item 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
    New-ItemProperty 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -PropertyType String -Force `
        -Value "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" | Out-Null

    # The lab user is an administrator, so OpenSSH reads this file, not ~\.ssh\authorized_keys.
    $keys = 'C:\ProgramData\ssh\administrators_authorized_keys'
    Copy-Item "$oem\lab_key.pub" $keys -Force
    # SIDs, not names: group names are translated on non-English Windows.
    icacls $keys /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null

    if (-not (Get-NetFirewallRule -Name 'windows-lab-sshd' -ErrorAction SilentlyContinue)) {
        New-NetFirewallRule -Name 'windows-lab-sshd' -DisplayName 'OpenSSH (windows-lab)' -Direction Inbound `
            -Protocol TCP -LocalPort 22 -Action Allow -Profile Any | Out-Null
    }
    Restart-Service sshd
}

Step 'Keep the machine awake and prepare C:\lab' {
    powercfg /change standby-timeout-ac 0
    powercfg /change monitor-timeout-ac 0
    New-Item -ItemType Directory -Force 'C:\lab' | Out-Null
}

if ($script:failed.Count) {
    Write-Host "SETUP INCOMPLETE. Failed steps: $($script:failed -join ', ')"
    Set-Content "$oem\setup.failed" ($script:failed -join "`r`n")
} else {
    Write-Host 'Windows lab setup complete.'
    Set-Content "$oem\setup.done" (Get-Date -Format o)
    Remove-Item "$oem\setup.failed" -ErrorAction SilentlyContinue
}
Stop-Transcript | Out-Null
