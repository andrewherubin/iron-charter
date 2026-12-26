# Iron Charter - Windows install script
# Ensures Godot 4.8 stable is available (downloads it into .tools\godot if
# missing), checks that it responds to --version, and creates a desktop shortcut.
# No Python or development tooling is required to play.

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

function Expand-ZipArchive([string]$ZipPath, [string]$DestinationPath) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($ZipPath, $DestinationPath)
}

function Resolve-GuiGodot([string]$ResolvedGodot) {
    $localGui = Join-Path $repoRoot ".tools\godot\Godot_v4.8-stable_win64.exe"
    if (Test-Path $localGui) { return $localGui }
    if ($ResolvedGodot -and $ResolvedGodot -match "(?i)console\.exe$") {
        $guiSibling = $ResolvedGodot -replace "(?i)console\.exe$", ".exe"
        if (Test-Path $guiSibling) { return $guiSibling }
    }
    if ($ResolvedGodot -and $ResolvedGodot -match "(?i)\.exe$") { return $ResolvedGodot }
    return $null
}

function Install-Godot {
    $destination = Join-Path $repoRoot ".tools\godot"
    $archiveUrl = "https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_win64.exe.zip"
    $archive = Join-Path $env:TEMP "Godot_v4.8-stable_win64.exe.zip"
    $staging = Join-Path $env:TEMP ("godot-extract-" + [Guid]::NewGuid().ToString("N"))
    if (Test-Path $staging) { Remove-Item -Recurse -Force $staging }
    Write-Host "Downloading Godot 4.8 stable from the official Godot release..."
    $previousProgress = $ProgressPreference
    $ProgressPreference = "SilentlyContinue"
    try {
        Invoke-WebRequest -Uri $archiveUrl -OutFile $archive -UseBasicParsing
    } finally {
        $ProgressPreference = $previousProgress
    }
    try {
        Expand-ZipArchive $archive $staging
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

function Test-GodotVersion([string]$GodotPath) {
    try {
        $output = & $GodotPath --version 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $output) { return $null }
        return ([string]($output | Select-Object -First 1)).Trim()
    } catch {
        return $null
    }
}

function Initialize-GodotProject([string]$GodotPath) {
    $cache = Join-Path $repoRoot ".godot\global_script_class_cache.cfg"
    if (Test-Path $cache) { return $true }
    Write-Host "Preparing the game project for first launch..."
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $output = & $GodotPath --headless --path $repoRoot --import 2>&1
    $importExit = $LASTEXITCODE
    $ErrorActionPreference = $previousErrorAction
    if ($importExit -ne 0) {
        Write-Warn "Initial Godot project import failed (exit code $importExit)."
        $output | ForEach-Object { Write-Host "  $_" }
        return $false
    }
    return $true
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

Write-Step "Setting up Godot 4.8 stable"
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
    Write-Warn "Install Godot 4.8 stable and set GODOT_BIN, or add it to PATH, then run install.cmd again."
}

if ($godot -and -not $SkipVerify) {
    Write-Step "Checking Godot"
    $version = Test-GodotVersion $godot
    if ($version -and $version.StartsWith("4.8")) {
        Write-Ok "Godot responds: $version"
    } elseif ($version) {
        Write-Warn "Godot reports version $version; Iron Charter targets Godot 4.8 stable."
    } else {
        Write-Warn "Could not read Godot's version. Launch the game to check it works."
    }
} elseif ($SkipVerify) {
    Write-Warn "Skipped Godot startup check (-SkipVerify)"
}

if ($godot) {
    Write-Step "Preparing game project"
    if (Initialize-GodotProject $godot) {
        Write-Ok "Game project ready"
    }
}

Write-Step "Creating desktop shortcut"
$desktop = [Environment]::GetFolderPath("Desktop")
if ($SkipShortcut) {
    Write-Warn "Skipped desktop shortcut (-SkipShortcut)"
} elseif ($desktop -and (Test-Path $desktop)) {
    $shortcutPath = Join-Path $desktop "Iron Charter.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcutGui = Resolve-GuiGodot $godot
    if ($shortcutGui) {
        $shortcut.TargetPath = $shortcutGui
        $shortcut.Arguments = "--path `"$repoRoot`""
    } else {
        $shortcut.TargetPath = Join-Path $repoRoot "launch.cmd"
    }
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
Write-Host "  1. Launch game:   .\launch.cmd (or the desktop shortcut)"
Write-Host "  2. Update later:  .\update.cmd (or run the installer again)"
Write-Host "  3. Developers:    Python 3.13+ and git are only needed for tools\ci.py (see TESTING.md)"
exit 0
