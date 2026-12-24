# Iron Charter - Windows install script
# Creates/refreshes the local Python environment and runs verification.

[CmdletBinding()]
param(
    [switch]$SkipVerify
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
        return $null
    }
    foreach ($name in @("godot", "godot4")) {
        $found = Get-Command $name -ErrorAction SilentlyContinue
        if ($found) { return $found.Source }
    }
    return $null
}

$repoRoot = $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    $repoRoot = (Get-Location).Path
}
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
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

$python = Resolve-Python
if (-not $python) {
    Fail "Python 3.13+ was not found. Install Python 3.13 (or newer) from https://www.python.org/downloads/ and make sure the 'py' launcher or 'python' is on PATH."
}
$pyDisplay = if ($python.Args.Count -gt 0) { "$($python.Cmd) $($python.Args -join ' ')" } else { $python.Cmd }
Write-Ok "Python found: $pyDisplay (version $($python.Version))"

$godot = Resolve-Godot
if ($godot) {
    Write-Ok "Godot found: $godot"
} else {
    Write-Warn "Godot 4.8 was not found. Install Godot 4.8 stable and set GODOT_BIN, or add it to PATH."
    Write-Warn "The full quality gate (python tools/ci.py) requires Godot 4.8."
}

$venvDir = Join-Path $repoRoot ".venv"
$venvPython = Join-Path $venvDir "Scripts\python.exe"

Write-Step "Setting up virtual environment"
if (-not (Test-Path $venvPython)) {
    Write-Host "Creating .venv ..."
    & $python.Cmd @($python.Args) -m venv $venvDir
    if ($LASTEXITCODE -ne 0) { Fail "Failed to create virtual environment." }
    Write-Ok "Created .venv"
} else {
    Write-Ok "Existing .venv found"
}

Write-Step "Installing dependencies"
& $venvPython -m pip install --upgrade pip --disable-pip-version-check
if ($LASTEXITCODE -ne 0) { Fail "Failed to upgrade pip." }
& $venvPython -m pip install -r (Join-Path $repoRoot "tools\requirements-dev.txt")
if ($LASTEXITCODE -ne 0) { Fail "Failed to install Python dependencies." }
Write-Ok "Dependencies installed"

if (-not $SkipVerify) {
    if ($godot) {
        Write-Step "Verifying installation"
        & $venvPython (Join-Path $repoRoot "tools\dev.py") verify
        if ($LASTEXITCODE -ne 0) { Fail "Verification failed. See output above." }
        Write-Ok "Verification passed"
    } else {
        Write-Warn "Skipping full verification because Godot 4.8 was not found."
        Write-Warn "After installing Godot, run: python tools\dev.py verify"
    }
} else {
    Write-Warn "Skipped verification (-SkipVerify)"
}

Write-Step "Creating desktop shortcut"
$desktop = [Environment]::GetFolderPath("Desktop")
if ($desktop -and (Test-Path $desktop)) {
    $shortcutPath = Join-Path $desktop "Iron Charter.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = Join-Path $repoRoot "launch.cmd"
    $shortcut.WorkingDirectory = $repoRoot
    $shortcut.Description = "Launch Iron Charter"
    $shortcut.Save()
    Write-Ok "Desktop shortcut created: $shortcutPath"
} else {
    Write-Warn "Desktop folder not found; skipped shortcut creation."
}

Write-Step "Install complete"
Write-Host "Next steps:" -ForegroundColor White
Write-Host "  1. Activate the environment:  .\.venv\Scripts\Activate.ps1"
Write-Host "  2. Ensure Godot 4.8 is set:   `$env:GODOT_BIN = 'C:\path\to\Godot_v4.8-stable_win64_console.exe'"
Write-Host "  3. Run quality gate:          python tools\dev.py verify"
Write-Host "  4. Launch game:               .\launch.cmd (or desktop shortcut)"
Write-Host "  5. Update later:              .\update.cmd"
exit 0


