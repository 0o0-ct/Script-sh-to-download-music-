@echo off
REM ================================================================
REM  OtterRip v8.0 - Windows Launcher
REM  Run OtterRip-Windows.ps1 with the required execution policy
REM ================================================================

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%OtterRip-Windows.ps1"

REM Verificar que existe el script PowerShell
if not exist "%PS_SCRIPT%" (
    echo Error: No se encuentra OtterRip-Windows.ps1 en %SCRIPT_DIR%
    pause
    exit /b 1
)

REM Run PowerShell with execution-policy bypass and STA mode
REM -NoProfile: skips loading user profiles
REM -ExecutionPolicy Bypass: permite ejecutar scripts sin firmar
REM -STA: necesario para el selector de carpetas de Windows Forms
REM -File: ejecuta el archivo .ps1 especificado
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%PS_SCRIPT%"

set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
    echo.
    echo PowerShell exited with code %RC%.
)
echo.
echo Press any key to close this window...
pause >nul
exit /b %RC%
