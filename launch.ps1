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
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    Fail "Could not locate the Iron Charter project root (project.godot not found)."
}

$godot = Resolve-Godot
if (-not $godot) {
    Fail "Godot 4.8 was not found. Install Godot 4.8 stable and set GODOT_BIN, or add it to PATH."
}

$launchArgs = @("--path", $repoRoot) + $GodotArgs
Write-Host "Launching Iron Charter..." -ForegroundColor Cyan
Write-Host "Godot: $godot"
& $godot @launchArgs
exit $LASTEXITCODE
