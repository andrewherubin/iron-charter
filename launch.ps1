# Iron Charter - Windows launcher
# Launches the Iron Charter Godot project.

[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$GodotArgs
)

$ErrorActionPreference = "Stop"

function Fail([string]$Message) {
    Write-Host "[error] $Message" -ForegroundColor Red
    exit 1
}

$repoRoot = $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    Fail "Could not locate the Iron Charter project root (project.godot not found)."
}

function Resolve-GuiGodot {
    $localGui = Join-Path $repoRoot ".tools\godot\Godot_v4.8-stable_win64.exe"
    if (Test-Path $localGui) { return $localGui }
    $configured = $env:GODOT_BIN
    if ($configured) {
        $configuredPath = $configured
        if (-not (Test-Path $configuredPath)) {
            $found = Get-Command $configured -ErrorAction SilentlyContinue
            if ($found) { $configuredPath = $found.Source }
        }
        if (Test-Path $configuredPath) {
            if ($configuredPath -match "(?i)console\.exe$") {
                $guiSibling = $configuredPath -replace "(?i)console\.exe$", ".exe"
                if (Test-Path $guiSibling) { return $guiSibling }
            } elseif ($configuredPath -match "(?i)\.exe$") {
                return $configuredPath
            }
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

if ($GodotArgs.Count -eq 0) {
    $guiGodot = Resolve-GuiGodot
    if ($guiGodot) {
        Start-Process -FilePath $guiGodot -ArgumentList @("--path", $repoRoot) -WorkingDirectory $repoRoot | Out-Null
        exit 0
    }
}

$godot = Resolve-Godot
if (-not $godot) {
    Fail "Godot 4.8 was not found. Run install.cmd/install.ps1 to download it, or install Godot 4.8 stable and set GODOT_BIN."
}

$launchArgs = @("--path", $repoRoot) + $GodotArgs
Write-Host "Launching Iron Charter..." -ForegroundColor Cyan
Write-Host "Godot: $godot"
& $godot @launchArgs
exit $LASTEXITCODE
