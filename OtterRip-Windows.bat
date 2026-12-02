@echo off
REM ================================================================
REM  OtterRip v8.0 - Windows Launcher
REM  Ejecuta OtterRip-Windows.ps1 con la política de ejecución adecuada
REM ================================================================

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%OtterRip-Windows.ps1"

REM Verificar que existe el script PowerShell
if not exist "%PS_SCRIPT%" (
    echo Error: No se encuentra OtterRip-Windows.ps1 en %SCRIPT_DIR%
    pause
    exit /b 1
)

REM Ejecutar PowerShell con bypass de política de ejecución y modo STA
REM -NoProfile: no carga perfiles de usuario (más rápido)
REM -ExecutionPolicy Bypass: permite ejecutar scripts sin firmar
REM -STA: necesario para el selector de carpetas de Windows Forms
REM -File: ejecuta el archivo .ps1 especificado
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%PS_SCRIPT%"

set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
    echo.
    echo El script terminó con código de salida %RC%.
    pause
)
exit /b %RC%