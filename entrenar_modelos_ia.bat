@echo off
setlocal enabledelayedexpansion

echo ============================================================
echo   Entrenador Evolutivo IA - NeuroGenetica 3D (Godot 4)
echo ============================================================

set "GODOT_CMD="

for /f "delims=" %%i in ('dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\*godot*console*.exe" 2^>nul') do (
    set "GODOT_CMD=%%i"
    goto :FOUND
)

where godot >nul 2>nul
if !ERRORLEVEL! EQU 0 (
    set "GODOT_CMD=godot"
    goto :FOUND
)

echo [ERROR] No se encontro Godot Engine 4 en el sistema.
pause
exit /b 1

:FOUND
echo Usando: !GODOT_CMD!
"!GODOT_CMD!" --headless --path "%~dp0godot_project" --script tools/train_teams.gd
echo.
pause
