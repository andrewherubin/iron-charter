@echo off
setlocal
cd /d "%~dp0"
if not "%~1"=="" goto cli
if exist "%~dp0.tools\godot\Godot_v4.8-stable_win64.exe" (
  start "" "%~dp0.tools\godot\Godot_v4.8-stable_win64.exe" --path "%~dp0."
  exit /b 0
)
if defined GODOT_BIN if exist "%GODOT_BIN%" (
  start "" "%GODOT_BIN%" --path "%~dp0."
  exit /b 0
)
:cli
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0launch.ps1" %*
set EXIT_CODE=%ERRORLEVEL%
if not "%EXIT_CODE%"=="0" (
  echo.
  echo Launch failed with exit code %EXIT_CODE%.
  pause
)
exit /b %EXIT_CODE%
