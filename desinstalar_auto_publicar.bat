@echo off
REM ===========================================================================
REM  desinstalar_auto_publicar.bat  -  Sprint 9.32.500
REM  Desliga a publicacao automatica. O commit_rapido.bat continua normal.
REM ===========================================================================
setlocal
cd /d "%~dp0"
title Desligar publicacao automatica - B^&N Logistica

schtasks /Delete /TN "BN Auto Publicar" /F >nul 2>&1
REM encerra o vigia que estiver rodando agora
powershell.exe -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | Where-Object { $_.CommandLine -like '*auto_publicar.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }" >nul 2>&1
if exist "publicar.pedido" del "publicar.pedido" >nul 2>&1

echo.
echo  [OK] Publicacao automatica desligada.
echo       Para publicar, use o commit_rapido.bat como antes.
echo.
timeout /t 6 >nul
exit /b 0
