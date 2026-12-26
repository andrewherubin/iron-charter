# Iron Charter - Windows update script
# Pulls latest changes safely, refreshes Python dev dependencies, and verifies.

[CmdletBinding()]
param(
    [switch]$Force,
    [switch]$SkipVerify
)

$ErrorActionPreference = "Stop"

function Write-Step([string]$Message) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Fail([string]$Message) {
    Write-Host "[error] $Message" -ForegroundColor Red
    exit 1
}

$repoRoot = $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    $repoRoot = (Get-Location).Path
}
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    Fail "Could not locate the Iron Charter repo root. Run this script from the repository."
}
Set-Location $repoRoot

Write-Step "Updating Iron Charter"
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) {
    Fail "git was not found on PATH. Install Git for Windows or reinstall with the setup exe."
}
$dirty = & git status --porcelain 2>$null
if ($LASTEXITCODE -ne 0) { Fail "git status failed." }
if ($dirty -and -not $Force) {
    Write-Host "[error] Working tree has local changes. Commit/stash them first, or use -Force." -ForegroundColor Red
    $dirty | ForEach-Object { Write-Host "  $_" }
    exit 1
}
$before = (& git rev-parse --short HEAD).Trim()
& git fetch --prune origin
if ($LASTEXITCODE -ne 0) { Fail "git fetch failed." }
$branch = (& git rev-parse --abbrev-ref HEAD).Trim()
$upstream = "origin/$branch"
& git rev-parse --verify $upstream *> $null
if ($LASTEXITCODE -eq 0) {
    & git pull --ff-only origin $branch
} else {
    & git pull --ff-only
}
if ($LASTEXITCODE -ne 0) { Fail "git pull failed. Resolve local changes and try again." }
$after = (& git rev-parse --short HEAD).Trim()
if ($before -eq $after) {
    Write-Host "Already up to date ($after)."
} else {
    Write-Host "Updated: $before -> $after"
    & git --no-pager log --oneline "$before..$after"
}

$venvPython = Join-Path $repoRoot ".venv\Scripts\python.exe"
$pythonExe = $null
if (Test-Path $venvPython) {
    $pythonExe = $venvPython
} else {
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) { $pythonExe = "py" } else {
        $cmd = Get-Command python -ErrorAction SilentlyContinue
        if ($cmd) { $pythonExe = "python" }
    }
}
if (-not $pythonExe) {
    Write-Host "[warn] Python not found; skipping dev dependency refresh and verification." -ForegroundColor Yellow
    Write-Host "Updated game files are ready; launch with .\launch.cmd."
    exit 0
}

Write-Step "Refreshing Python dev dependencies"
$requirements = Join-Path $repoRoot "tools\requirements-dev.txt"
if ($pythonExe -eq "py" -and -not (Test-Path $venvPython)) {
    & py -3 -m pip install -r $requirements
} else {
    & $pythonExe -m pip install -r $requirements
}
if ($LASTEXITCODE -ne 0) { Fail "Failed to install Python dependencies." }

if ($SkipVerify) {
    Write-Host "[warn] Skipped verification (-SkipVerify)." -ForegroundColor Yellow
    exit 0
}

Write-Step "Verifying installation"
if ($pythonExe -eq "py" -and -not (Test-Path $venvPython)) {
    & py -3 (Join-Path $repoRoot "tools\ci.py")
} else {
    & $pythonExe (Join-Path $repoRoot "tools\ci.py")
}
if ($LASTEXITCODE -ne 0) { Fail "Verification failed. See output above." }
Write-Host "[ok] Update complete" -ForegroundColor Green
exit 0
