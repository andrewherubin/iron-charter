# Iron Charter - Windows install script
# Ensures Godot 4.8 is available (downloads stable if missing), prepares the
# optional Python dev environment, verifies when possible, and creates a shortcut.

[CmdletBinding()]
param(
    [switch]$SkipVerify,
    [switch]$SkipShortcut
)

$ErrorActionPreference = "Stop"

function Write-Step([string]$Message) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Ok([string]$Message) {
    Write-Host "[ok] $Message" -ForegroundColor Green
}

function Write-Warn([string]$Message) {
    Write-Host "[warn] $Message" -ForegroundColor Yellow
}

function Fail([string]$Message) {
    Write-Host "[error] $Message" -ForegroundColor Red
    exit 1
}

function Resolve-Python {
    $candidates = @(
        @{ Cmd = "py"; Args = @("-3.13") },
        @{ Cmd = "py"; Args = @("-3") },
        @{ Cmd = "python"; Args = @() },
        @{ Cmd = "python3"; Args = @() }
    )
    foreach ($candidate in $candidates) {
        $cmd = Get-Command $candidate.Cmd -ErrorAction SilentlyContinue
        if (-not $cmd) { continue }
        try {
            $versionArgs = @($candidate.Args) + @("-c", "import sys; print(f'{sys.version_info[0]}.{sys.version_info[1]}')")
            $version = & $candidate.Cmd @versionArgs 2>$null
            if ($LASTEXITCODE -ne 0 -or -not $version) { continue }
            $version = $version.Trim()
            $parts = $version.Split(".")
            $major = [int]$parts[0]
            $minor = [int]$parts[1]
            if ($major -eq 3 -and $minor -ge 13) {
                return @{ Cmd = $candidate.Cmd; Args = @($candidate.Args); Version = $version }
            }
        } catch {
            continue
        }
    }
    return $null
}

function Resolve-Godot {
    $configured = $env:GODOT_BIN
    if ($configured) {
        if (Test-Path $configured) { return $configured }
        $found = Get-Command $configured -ErrorAction SilentlyContinue
        if ($found) { return $found.Source }
    }
    $localCandidates = @(
        (Join-Path $repoRoot ".tools\godot\Godot_v4.8-stable_win64_console.exe"),
        (Join-Path $repoRoot ".tools\godot\Godot_v4.8-stable_win64.exe")
    )
    foreach ($candidate in $localCandidates) {
        if (Test-Path $candidate) { return $candidate }
    }
    foreach ($name in @("godot", "godot4")) {
        $found = Get-Command $name -ErrorAction SilentlyContinue
        if ($found) { return $found.Source }
    }
    return $null
}

function Install-Godot {
    $destination = Join-Path $repoRoot ".tools\godot"
    $archiveUrl = "https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_win64.exe.zip"
    $archive = Join-Path $env:TEMP "Godot_v4.8-stable_win64.exe.zip"
    $staging = Join-Path $env:TEMP ("godot-extract-" + [Guid]::NewGuid().ToString("N"))
    if (Test-Path $staging) { Remove-Item -Recurse -Force $staging }
    New-Item -ItemType Directory -Force -Path $staging | Out-Null
    Write-Host "Downloading Godot 4.8 stable from the official Godot release..."
    $previousProgress = $ProgressPreference
    $ProgressPreference = "SilentlyContinue"
    try {
        Invoke-WebRequest -Uri $archiveUrl -OutFile $archive -UseBasicParsing
    } finally {
        $ProgressPreference = $previousProgress
    }
    try {
        Expand-Archive -Path $archive -DestinationPath $staging
        if (Test-Path $destination) { Remove-Item -Recurse -Force $destination }
        New-Item -ItemType Directory -Force -Path $destination | Out-Null
        Get-ChildItem -Path $staging | Copy-Item -Destination $destination -Recurse -Force
    } finally {
        Remove-Item -Recurse -Force $staging -ErrorAction SilentlyContinue
        Remove-Item $archive -Force -ErrorAction SilentlyContinue
    }
    $console = Join-Path $destination "Godot_v4.8-stable_win64_console.exe"
    if (Test-Path $console) { return $console }
    $gui = Join-Path $destination "Godot_v4.8-stable_win64.exe"
    if (Test-Path $gui) { return $gui }
    return $null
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
Write-Host "Iron Charter installer" -ForegroundColor White
Write-Host "Repo: $repoRoot"

Write-Step "Checking prerequisites"
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) {
    Write-Warn "git was not found on PATH. Install Git for Windows to use update.cmd later."
} else {
    Write-Ok "git found: $($git.Source)"
}

$godot = Resolve-Godot
if (-not $godot) {
    try {
        $godot = Install-Godot
    } catch {
        Write-Warn "Could not download Godot 4.8 automatically: $($_.Exception.Message)"
    }
}
if ($godot) {
    $env:GODOT_BIN = $godot
    Write-Ok "Godot found: $godot"
} else {
    Write-Warn "Godot 4.8 was not found and could not be downloaded automatically."
    Write-Warn "Install Godot 4.8 stable and set GODOT_BIN, or add it to PATH."
}

$python = Resolve-Python
$venvDir = Join-Path $repoRoot ".venv"
$venvPython = Join-Path $venvDir "Scripts\python.exe"
$pythonReady = $false

if (-not $python) {
    Write-Warn "Python 3.13+ was not found. The game can still run with Godot;"
    Write-Warn "install Python 3.13 from https://www.python.org/downloads/ for dev tools/verification."
} else {
    $pyDisplay = if ($python.Args.Count -gt 0) { "$($python.Cmd) $($python.Args -join ' ')" } else { $python.Cmd }
    Write-Ok "Python found: $pyDisplay (version $($python.Version))"
    Write-Step "Setting up virtual environment"
    if (-not (Test-Path $venvPython)) {
        Write-Host "Creating .venv ..."
        & $python.Cmd @($python.Args) -m venv $venvDir
        if ($LASTEXITCODE -ne 0) { Fail "Failed to create virtual environment." }
        Write-Ok "Created .venv"
    } else {
        Write-Ok "Existing .venv found"
    }

    Write-Step "Installing Python dev dependencies"
    & $venvPython -m pip install --upgrade pip --disable-pip-version-check
    if ($LASTEXITCODE -ne 0) { Write-Warn "Failed to upgrade pip; continuing with existing pip." }
    & $venvPython -m pip install -r (Join-Path $repoRoot "tools\requirements-dev.txt")
    if ($LASTEXITCODE -ne 0) { Fail "Failed to install Python dependencies." }
    Write-Ok "Dependencies installed"
    $pythonReady = $true
}

if (-not $SkipVerify) {
    if ($pythonReady -and $godot) {
        Write-Step "Verifying installation"
        & $venvPython (Join-Path $repoRoot "tools\ci.py")
        if ($LASTEXITCODE -ne 0) { Fail "Verification failed. See output above." }
        Write-Ok "Verification passed"
    } else {
        Write-Warn "Skipping full verification (requires Godot 4.8 and Python 3.13+)."
        if ($pythonReady) { Write-Warn "After installing Godot, run: python tools\ci.py" }
    }
} else {
    Write-Warn "Skipped verification (-SkipVerify)"
}

Write-Step "Creating desktop shortcut"
$desktop = [Environment]::GetFolderPath("Desktop")
if ($SkipShortcut) {
    Write-Warn "Skipped desktop shortcut (-SkipShortcut)"
} elseif ($desktop -and (Test-Path $desktop)) {
    $shortcutPath = Join-Path $desktop "Iron Charter.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = Join-Path $repoRoot "launch.cmd"
    $shortcut.WorkingDirectory = $repoRoot
    $shortcut.Description = "Launch Iron Charter"
    $iconPath = Join-Path $repoRoot "assets\icon.ico"
    if (Test-Path $iconPath) { $shortcut.IconLocation = $iconPath }
    $shortcut.Save()
    Write-Ok "Desktop shortcut created: $shortcutPath"
} else {
    Write-Warn "Desktop folder not found; skipped shortcut creation."
}

Write-Step "Install complete"
Write-Host "Next steps:" -ForegroundColor White
Write-Host "  1. Launch game:               .\launch.cmd (or desktop shortcut)"
Write-Host "  2. Update later:              .\update.cmd"
if ($pythonReady) {
    Write-Host "  3. Activate dev environment:  .\.venv\Scripts\Activate.ps1"
    Write-Host "  4. Run quality gate:          python tools\ci.py"
} else {
    Write-Host "  3. Optional dev tools:        install Python 3.13+, then run .\install.cmd again"
}
exit 0
