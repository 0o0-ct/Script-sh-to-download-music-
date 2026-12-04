@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul
title OtterSplash v8.0.0

REM ================================================================
REM  OtterSplash v8.0.0 - Lanzador de Windows para OtterRip
REM  Llama a OtterSplash.ps1 con politica de ejecucion Bypass.
REM  La ventana nunca se cierra sin que el usuario lo decida.
REM ================================================================

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%OtterSplash.ps1"
set "OTTERRIP_SCRIPT_DIR=%SCRIPT_DIR%"

REM Modo diagnostico
if /I "%~1"=="--diagnostico" goto :diagnostico

REM Verificar que existe el script PowerShell
if not exist "%PS_SCRIPT%" (
    echo Error: No se encuentra OtterSplash.ps1 en %SCRIPT_DIR%
    echo.
    pause
    exit /b 1
)

REM Verificar que existe otter.conf
if not exist "%SCRIPT_DIR%otter.conf" (
    echo Error: No se encuentra otter.conf en %SCRIPT_DIR%
    echo.
    pause
    exit /b 1
)

REM Ejecutar PowerShell con bypass de politica y modo STA
set "OTTERRIP_SCRIPT_DIR=%SCRIPT_DIR%"
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%PS_SCRIPT%" %*
set "RC=%ERRORLEVEL%"

echo.
if not "%RC%"=="0" (
    echo OtterSplash termino con codigo de salida %RC%.
    echo.
    echo  Para diagnosticar el problema, ejecute:
    echo     OtterSplash.bat --diagnostico
    echo.
) else (
    echo OtterSplash termino correctamente.
)
echo Presiona una tecla para cerrar esta ventana...
pause >nul
exit /b %RC%

:diagnostico
echo.
echo ========================================
echo  OtterSplash v8.0.0 - Diagnostico
echo ========================================
echo.

echo [1/7] Version de PowerShell:
powershell -NoProfile -Command "$PSVersionTable.PSVersion.ToString()" 2>&1
echo.

echo [2/7] Politica de ejecucion:
powershell -NoProfile -Command "Get-ExecutionPolicy -List | Format-Table -AutoSize" 2>&1
echo.

echo [3/7] Version de Windows:
powershell -NoProfile -Command "[System.Environment]::OSVersion.VersionString" 2>&1
echo.

echo [4/7] Conexion a internet:
powershell -NoProfile -Command "try { $r = Invoke-WebRequest -Uri 'https://www.google.com' -TimeoutSec 8 -UseBasicParsing -ErrorAction Stop; if ($r.StatusCode -eq 200) { 'OK' } else { 'FALLO (HTTP ' + $r.StatusCode + ')' } } catch { 'FALLO: ' + $_.Exception.Message }" 2>&1
echo.

echo [5/7] yt-dlp:
powershell -NoProfile -Command "try { & yt-dlp --version 2>$null | Out-String -Stream | Select-Object -First 1 } catch { 'No encontrado en PATH' }" 2>&1
echo.

echo [6/7] ffmpeg:
powershell -NoProfile -Command "try { & ffmpeg -version 2>$null | Select-Object -First 1 } catch { 'No encontrado en PATH' }" 2>&1
echo.

echo [7/7] Permisos de escritura en %LOCALAPPDATA%\OtterSplash:
powershell -NoProfile -Command "try { $p = '%LOCALAPPDATA%\OtterSplash\diag_test'; New-Item -ItemType Directory -Path $p -Force | Out-Null; Remove-Item -Path $p -Recurse -Force | Out-Null; 'OK - se puede escribir' } catch { 'FALLO: ' + $_.Exception.Message }" 2>&1
echo.

echo Ruta actual:
cd
echo.

pause
exit /b 0
