# Runs inside Windows, started over SSH by `windows-lab/lab test` (or `lab run`).
# Unpacks the project the host just sent, reinstalls dependencies when package-lock.json
# changed, then runs each command from the commands file and reports pass/fail and timing.
# Keep this file ASCII-only: Windows PowerShell 5.1 reads BOM-less files as ANSI.

param(
    [Parameter(Mandatory = $true)] [string] $Project,
    [string] $Archive = "$HOME\windows-lab-app.tgz",
    [string] $CommandsFile = "$HOME\windows-lab-commands.txt"
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# Node prints UTF-8: decode it as UTF-8 so accents survive. Can fail without a console.
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
$env:FORCE_COLOR = '1'
# Pick up PATH changes from installers (Node.js) even in a long-lived sshd.
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
            [Environment]::GetEnvironmentVariable('Path', 'User')

function Invoke-Checked([string] $label, [string] $command) {
    Write-Host ''
    Write-Host "==> $label" -ForegroundColor Cyan
    $watch = [Diagnostics.Stopwatch]::StartNew()
    # Out-Host: show the output live instead of returning it from this function.
    cmd /d /s /c $command | Out-Host
    $code = $LASTEXITCODE
    $watch.Stop()
    $seconds = [Math]::Round($watch.Elapsed.TotalSeconds, 1)
    $result = [pscustomobject]@{ Command = $label; Seconds = $seconds; Ok = ($code -eq 0) }
    if ($code -eq 0) { Write-Host "[PASS] $label ($seconds s)" -ForegroundColor Green }
    else { Write-Host "[FAIL] $label (exit code $code, $seconds s)" -ForegroundColor Red }
    return $result
}

$app = Join-Path 'C:\lab' $Project
New-Item -ItemType Directory -Force $app | Out-Null

# Replace the previous copy of the project, but keep node_modules as a cache.
Get-ChildItem -LiteralPath $app -Force | Where-Object { $_.Name -ne 'node_modules' } |
    Remove-Item -Recurse -Force
tar -xzf $Archive -C $app
if ($LASTEXITCODE -ne 0) { Write-Host 'Could not unpack the project archive.'; exit 2 }
Remove-Item $Archive -Force
Set-Location $app

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    Write-Host 'Node.js is not installed in Windows. Look at C:\OEM\setup.log, then run C:\OEM\install.bat as administrator.'
    exit 3
}
$os = Get-CimInstance Win32_OperatingSystem
Write-Host "Windows: $($os.Caption) $($os.Version) | culture $((Get-Culture).Name) | node $(node --version)"
Write-Host "Project: $app"

$results = @()
$lock = Join-Path $app 'package-lock.json'
if (Test-Path $lock) {
    $hash = (Get-FileHash $lock).Hash
    $stamp = Join-Path $app 'node_modules\.windows-lab-lock'
    if (-not (Test-Path $stamp) -or (Get-Content $stamp -Raw).Trim() -ne $hash) {
        $r = Invoke-Checked 'npm ci (dependencies changed)' 'npm ci --no-audit --no-fund'
        $results += $r
        if (-not $r.Ok) { exit 1 }
        New-Item -ItemType Directory -Force (Split-Path $stamp) | Out-Null
        Set-Content $stamp $hash
    }
}

$commands = @(Get-Content $CommandsFile | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') })
Remove-Item $CommandsFile -Force
foreach ($command in $commands) {
    $r = Invoke-Checked $command $command
    $results += $r
    if (-not $r.Ok) { break }
}

Write-Host ''
Write-Host '---------------- Windows results ----------------'
foreach ($r in $results) {
    $mark = if ($r.Ok) { 'PASS' } else { 'FAIL' }
    Write-Host ("{0}  {1,7} s  {2}" -f $mark, $r.Seconds, $r.Command)
}
$skipped = $commands.Count - ($results | Where-Object { $_.Command -notlike 'npm ci (*' }).Count
if ($skipped -gt 0) { Write-Host "SKIP  $skipped command(s) after the failure" }
if ($results | Where-Object { -not $_.Ok }) { exit 1 }
exit 0
