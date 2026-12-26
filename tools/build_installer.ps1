# Rebuilds the Windows setup bootstrap exe from tools/installer/Installer.cs with the game icon.
# Requires the .NET Framework C# compiler (ships with Windows).
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$cscCandidates = @(
    "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
)
$csc = $null
foreach ($candidate in $cscCandidates) {
    if (Test-Path $candidate) { $csc = $candidate; break }
}
if (-not $csc) {
    $found = Get-Command csc.exe -ErrorAction SilentlyContinue
    if ($found) { $csc = $found.Source }
}
if (-not $csc) {
    Write-Host "[error] csc.exe not found. Install .NET Framework 4.x or build on Windows." -ForegroundColor Red
    exit 1
}
$icon = Join-Path $repoRoot "assets\icon.ico"
$source = Join-Path $repoRoot "tools\installer\Installer.cs"
$output = Join-Path $repoRoot "site\IronCharter-Setup.exe"
if (-not (Test-Path $icon)) {
    Write-Host "[error] Missing $icon. Generate assets/icon.ico first." -ForegroundColor Red
    exit 1
}
& $csc /nologo /target:exe /optimize+ "/win32icon:$icon" "/out:$output" /reference:System.IO.Compression.FileSystem.dll $source
if ($LASTEXITCODE -ne 0) {
    Write-Host "[error] Installer build failed with exit code $LASTEXITCODE" -ForegroundColor Red
    exit $LASTEXITCODE
}
Write-Host "[ok] Built $output" -ForegroundColor Green
exit 0
