# Iron Charter - Windows update script
# Updates to the latest published release tag (v*) instead of the latest git commit.
# No Python or verification suite is run.

[CmdletBinding()]
param(
    [switch]$Force,
    # Accepted for backward compatibility with older shortcuts/scripts.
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

$repoRoot = $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    $repoRoot = (Get-Location).Path
}
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    Fail "Could not locate the Iron Charter repo root. Run this script from your install folder, or reinstall with IronCharter-Setup.exe."
}
Set-Location $repoRoot

Write-Step "Updating Iron Charter"

if (-not (Test-Path (Join-Path $repoRoot ".git"))) {
    Fail "This folder is not a git checkout, so it cannot be updated in place. Reinstall with IronCharter-Setup.exe from https://andrewherubin.github.io/iron-charter/ (or clone the repository with git)."
}

$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) {
    Fail "git was not found on PATH. Install Git for Windows, or reinstall with IronCharter-Setup.exe."
}

# Ignore untracked files: Godot's first-run import generates .uid files and .godot/.
$dirty = & git status --porcelain --untracked-files=no 2>$null
if ($LASTEXITCODE -ne 0) { Fail "git status failed. The checkout may be damaged; reinstall with IronCharter-Setup.exe." }
if ($dirty -and -not $Force) {
    Write-Host "[error] Working tree has local changes. Commit/stash them first, or use -Force." -ForegroundColor Red
    $dirty | ForEach-Object { Write-Host "  $_" }
    exit 1
}

$before = (& git rev-parse --short HEAD).Trim()
$localFull = (& git rev-parse HEAD).Trim()
& git fetch --prune --tags origin
if ($LASTEXITCODE -ne 0) {
    Fail "git fetch failed. Check your network connection and try again, or reinstall with IronCharter-Setup.exe."
}

$releaseTag = (& git tag -l "v*" --sort=-version:refname | Select-Object -First 1)
if ($releaseTag) { $releaseTag = $releaseTag.Trim() }
if (-not $releaseTag) {
    Fail "No release tags (v*) were found on origin. Ask the maintainer to publish a release tag, or reinstall with IronCharter-Setup.exe."
}

$releaseFull = (& git rev-parse "$releaseTag^{commit}" 2>$null).Trim()
$releaseSha = (& git rev-parse --short "$releaseTag^{commit}" 2>$null).Trim()
if ($LASTEXITCODE -ne 0 -or -not $releaseFull) {
    Fail "Could not resolve release tag $releaseTag. Reinstall with IronCharter-Setup.exe."
}

if ($localFull -eq $releaseFull) {
    Write-Ok "Already up to date ($releaseTag, $before)."
} else {
    & git merge-base --is-ancestor HEAD "$releaseTag^{commit}" 2>$null
    $isAncestor = $LASTEXITCODE -eq 0
    if (-not $isAncestor -and -not $Force) {
        Fail "Local checkout ($before) is not behind release $releaseTag ($releaseSha). Re-run with -Force to replace it with the latest release, or reinstall with IronCharter-Setup.exe."
    }
    & git -c advice.detachedHead=false checkout --detach $releaseTag
    if ($LASTEXITCODE -ne 0) { Fail "git checkout $releaseTag failed. Resolve local changes and try again, or reinstall with IronCharter-Setup.exe." }
    $after = (& git rev-parse --short HEAD).Trim()
    Write-Ok "Updated to release ${releaseTag}: $before -> $after"
}

$classCache = Join-Path $repoRoot ".godot\global_script_class_cache.cfg"
$needsImport = -not (Test-Path $classCache)
if (-not $needsImport -and $localFull -ne $releaseFull) {
    $classDiff = & git diff -U0 $localFull $releaseFull -- "*.gd"
    foreach ($line in $classDiff) {
        if ($line -match '^[+-]class_name\s+') {
            $needsImport = $true
            break
        }
    }
}

Write-Step "Checking Godot 4.8 stable"
$godot = Resolve-Godot
if (-not $godot) {
    Write-Host "Godot was not found; running install.ps1 to download it..."
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "install.ps1")
    if ($LASTEXITCODE -ne 0) {
        Write-Warn "install.ps1 exited with code $LASTEXITCODE."
    }
    $godot = Resolve-Godot
}
if ($godot) {
    Write-Ok "Godot ready: $godot"
} else {
    Write-Warn "Godot 4.8 is still not available. Reinstall with IronCharter-Setup.exe or set GODOT_BIN."
}

if ($godot -and $needsImport) {
    Write-Step "Refreshing game project cache"
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $output = & $godot --headless --path $repoRoot --import 2>&1
    $importExit = $LASTEXITCODE
    $ErrorActionPreference = $previousErrorAction
    if ($importExit -eq 0) {
        Write-Ok "Project cache refreshed"
    } else {
        Write-Warn "Godot project import failed (exit code $importExit)."
        $output | ForEach-Object { Write-Host "  $_" }
    }
}

if ($SkipVerify) {
    Write-Host "[warn] -SkipVerify is no longer needed; updates do not run the test suite." -ForegroundColor Yellow
}

Write-Step "Update complete"
Write-Host "Launch the game with .\launch.cmd or the desktop shortcut."
exit 0
