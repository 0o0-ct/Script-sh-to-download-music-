@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul
title OtterSplash v8.0.0

REM ================================================================
REM  OtterSplash v8.0.0 - Lanzador de Windows para OtterRip
REM  Llama a OtterSplash.ps1 con politica de ejecucion Bypass.
REM  Prefiere PowerShell 7 (pwsh) si esta instalado.
REM  La ventana nunca se cierra sin que el usuario lo decida.
REM ================================================================

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%OtterSplash.ps1"
set "OTTERRIP_SCRIPT_DIR=%SCRIPT_DIR%"

REM Elegir motor: pwsh (PowerShell 7+) si existe, si no Windows PowerShell.
set "PS_EXE=powershell.exe"
where pwsh.exe >nul 2>nul && set "PS_EXE=pwsh.exe"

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
echo Motor: %PS_EXE%
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -STA -File "%PS_SCRIPT%" %*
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

echo [1/9] PowerShell disponible:
if /I "%PS_EXE%"=="pwsh.exe" (
    pwsh -NoProfile -Command "$PSVersionTable.PSVersion.ToString()" 2>&1
) else (
    powershell -NoProfile -Command "$PSVersionTable.PSVersion.ToString()" 2>&1
)
echo.

echo [2/9] Politica de ejecucion:
"%PS_EXE%" -NoProfile -Command "Get-ExecutionPolicy -List | Format-Table -AutoSize" 2>&1
echo.

echo [3/9] Version de Windows:
"%PS_EXE%" -NoProfile -Command "[System.Environment]::OSVersion.VersionString" 2>&1
echo.

echo [4/9] Conexion a internet:
"%PS_EXE%" -NoProfile -Command "try { $r = Invoke-WebRequest -Uri 'https://www.google.com' -TimeoutSec 8 -UseBasicParsing -ErrorAction Stop; if ($r.StatusCode -eq 200) { 'OK' } else { 'FALLO (HTTP ' + $r.StatusCode + ')' } } catch { 'FALLO: ' + $_.Exception.Message }" 2>&1
echo.

echo [5/9] yt-dlp:
"%PS_EXE%" -NoProfile -Command "try { & yt-dlp --version 2>$null | Out-String -Stream | Select-Object -First 1 } catch { 'No encontrado en PATH' }" 2>&1
echo.

echo [6/9] ffmpeg:
"%PS_EXE%" -NoProfile -Command "try { & ffmpeg -version 2>$null | Select-Object -First 1 } catch { 'No encontrado en PATH' }" 2>&1
echo.

echo [7/9] Python:
"%PS_EXE%" -NoProfile -Command "try { & py -3 --version 2>$null } catch { try { & python --version 2>$null } catch { 'No encontrado' } }" 2>&1
echo.

echo [8/9] Archivos del proyecto:
if exist "%SCRIPT_DIR%lib\otterrip_core\__main__.py" (echo   lib\otterrip_core: OK) else (echo   lib\otterrip_core: FALTA)
if exist "%SCRIPT_DIR%lib\OtterProgress.ps1" (echo   lib\OtterProgress.ps1: OK) else (echo   lib\OtterProgress.ps1: FALTA)
if exist "%SCRIPT_DIR%otter.conf" (echo   otter.conf: OK) else (echo   otter.conf: FALTA)
if exist "%SCRIPT_DIR%requirements.txt" (echo   requirements.txt: OK) else (echo   requirements.txt: FALTA)
echo.

echo [9/9] Permisos de escritura en %LOCALAPPDATA%\OtterSplash:
"%PS_EXE%" -NoProfile -Command "try { $p = '%LOCALAPPDATA%\OtterSplash\diag_test'; New-Item -ItemType Directory -Path $p -Force | Out-Null; Remove-Item -Path $p -Recurse -Force | Out-Null; 'OK - se puede escribir' } catch { 'FALLO: ' + $_.Exception.Message }" 2>&1
echo.

echo Ruta actual:
cd
echo.

pause
exit /b 0
